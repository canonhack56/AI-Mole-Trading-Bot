# server.py - bridge between the AI Mole robot(s) and the React page
# Run:  python server.py     then open  http://localhost:5000
import os, json, base64, re, time
from pathlib import Path
from flask import Flask, jsonify, request, send_from_directory
import requests

# MetaTrader's shared "Common\Files" folder. On Windows it is normally:
#   C:\Users\<you>\AppData\Roaming\MetaQuotes\Terminal\Common\Files
COMMON_FILES = Path(os.environ.get(
    "MT5_COMMON",
    str(Path.home() / "AppData" / "Roaming" / "MetaQuotes" / "Terminal" / "Common" / "Files")))

AI_KEY   = os.environ.get("AI_API_KEY", "")      # set in the terminal, never in the page
AI_URL   = os.environ.get("AI_URL", "https://openrouter.ai/api/v1/chat/completions")
AI_MODEL = os.environ.get("AI_MODEL", "anthropic/claude-sonnet-4.5")
SCAN_WEB = os.environ.get("SCAN_WEB", "1") == "1"  # OpenRouter web search; SCAN_WEB=0 switches it off

HERE = Path(__file__).parent
app = Flask(__name__, static_folder=str(HERE / "web" / "dist"), static_url_path="")


def read_text(path):
    return path.read_text(encoding="utf-8", errors="ignore")


# ---- live status: one file per chart the robot runs on ---------------------
@app.get("/api/status")
def status():
    instances = []
    for f in sorted(COMMON_FILES.glob("mole_status_*.json")):
        try:
            d = json.loads(read_text(f))
            d["ageSec"] = int(time.time() - f.stat().st_mtime)
            instances.append(d)
        except Exception:
            continue  # file was being written, skip this tick
    if not instances:
        return jsonify({"error": "No robot data yet. Is the robot running with WriteFeed on, and is MT5_COMMON correct?"}), 200
    return jsonify({"instances": instances})


@app.get("/api/signals")
def signals():
    f = COMMON_FILES / "mole_signals.log"
    if not f.exists():
        return jsonify([])
    lines = read_text(f).splitlines()
    return jsonify([l for l in lines[-80:] if l.strip()][::-1])  # newest first


# ---- trade journal and per-strategy results --------------------------------
def read_journal():
    f = COMMON_FILES / "mole_journal.csv"
    rows = []
    if not f.exists():
        return rows
    for i, line in enumerate(read_text(f).splitlines()):
        if i == 0 or not line.strip():
            continue
        p = [x.strip() for x in line.split(",")]
        if len(p) < 6:
            continue
        try:
            rows.append({"time": p[0], "symbol": p[1], "strategy": p[2], "side": p[3],
                         "lots": float(p[4]), "profit": float(p[5])})
        except ValueError:
            continue
    return rows


@app.get("/api/journal")
def journal():
    rows = read_journal()
    stats = {}
    for r in rows:
        s = stats.setdefault(r["strategy"], {"strategy": r["strategy"], "trades": 0, "wins": 0,
                                             "net": 0.0, "grossWin": 0.0, "grossLoss": 0.0})
        s["trades"] += 1
        s["net"] += r["profit"]
        if r["profit"] > 0:
            s["wins"] += 1
            s["grossWin"] += r["profit"]
        else:
            s["grossLoss"] += -r["profit"]
    out = []
    for s in stats.values():
        losses = s["trades"] - s["wins"]
        out.append({
            "strategy": s["strategy"],
            "trades": s["trades"],
            "winRate": round(100.0 * s["wins"] / s["trades"], 1),
            "net": round(s["net"], 2),
            "avgWin": round(s["grossWin"] / s["wins"], 2) if s["wins"] else 0.0,
            "avgLoss": round(-s["grossLoss"] / losses, 2) if losses else 0.0,
            "profitFactor": round(s["grossWin"] / s["grossLoss"], 2) if s["grossLoss"] > 0 else None,
        })
    out.sort(key=lambda x: x["net"], reverse=True)
    total = 0.0
    curve = []
    for r in rows:
        total += r["profit"]
        curve.append(round(total, 2))
    return jsonify({"stats": out, "recent": rows[-20:][::-1], "curve": curve[-300:], "count": len(rows)})


# ---- start / stop / kill every chart ---------------------------------------
@app.post("/api/control")
def control():
    cmd = str(request.get_json(force=True).get("cmd", "")).upper()
    if cmd not in ("START", "STOP", "KILL"):
        return jsonify({"error": "cmd must be START, STOP or KILL"}), 400
    f = COMMON_FILES / "mole_control.txt"
    n = 0
    if f.exists():
        try:
            n = int(read_text(f).split(",")[1])
        except Exception:
            n = 0
    f.write_text(f"{cmd},{n + 1}", encoding="utf-8")
    return jsonify({"ok": True, "cmd": cmd})


# ---- screenshot scanner ----------------------------------------------------
SCAN_PROMPT = (
    "You are a trading chart analyst. Look at this chart screenshot. First check whether it fits one of these 20 "
    "strategies: trend following, breakout, pullback to MA, liquidity sweep, range reversal, momentum, "
    "support/resistance bounce, opening range breakout, mean reversion, higher timeframe alignment, engulfing reversal, "
    "inside bar breakout, RSI divergence, MA crossover, squeeze breakout, fair value gap retest, break and retest, "
    "double top/bottom, trendline bounce, session high/low sweep. "
    "If none of them fits well, think outside the box: name the best strategy you know or find on the web for this "
    "kind of chart, even if it is not in the list. Reply ONLY with JSON: "
    '{"strategy":"name","source":"library or outside","rules":"entry, stop and exit rules in plain words, 3 short sentences",'
    '"direction":"buy or sell or none","entry":price,"stop_loss":price,"tp1":price,"tp2":price,"tp3":price,'
    '"confidence":"low or medium or high","reason":"two short sentences"}. '
    "Read prices from the chart's price axis. If you cannot read them reliably, set direction to none."
)


@app.post("/api/scan")
def scan():
    if not AI_KEY:
        return jsonify({"error": "AI_API_KEY is not set. Close this window and start again with START_PAGE.bat."}), 400
    img = request.files.get("image")
    if img is None:
        return jsonify({"error": "No image uploaded."}), 400
    b64 = base64.b64encode(img.read()).decode()
    mime = img.mimetype or "image/png"
    body = {
        "model": AI_MODEL,
        "messages": [{"role": "user", "content": [
            {"type": "text", "text": SCAN_PROMPT},
            {"type": "image_url", "image_url": {"url": f"data:{mime};base64,{b64}"}},
        ]}],
    }
    if SCAN_WEB:
        body["plugins"] = [{"id": "web", "max_results": 5}]
    try:
        r = requests.post(AI_URL, json=body, timeout=90,
                          headers={"Authorization": f"Bearer {AI_KEY}"})
        r.raise_for_status()
        text = r.json()["choices"][0]["message"]["content"]
        m = re.search(r"\{.*\}", text, re.S)
        return jsonify(json.loads(m.group(0)) if m else {"error": "The AI did not return JSON.", "raw": text})
    except Exception as e:
        return jsonify({"error": str(e)}), 502


# ---- Take Trade: hand an order to the robot on the chosen symbol -----------
@app.post("/api/order")
def order():
    d = request.get_json(force=True)
    symbol = str(d.get("symbol", "")).strip()
    side = str(d.get("direction", "")).upper()
    if not re.fullmatch(r"[A-Za-z0-9._#+\-]+", symbol):
        return jsonify({"error": "Pick a symbol."}), 400
    try:
        sl = float(d["stop_loss"])
        tp = float(d.get("tp", 0) or 0)
        entry = float(d.get("entry", 0) or 0)
    except Exception:
        return jsonify({"error": "stop_loss, tp and entry must be numbers"}), 400
    if side not in ("BUY", "SELL") or sl <= 0:
        return jsonify({"error": "Need BUY or SELL and a stop loss."}), 400
    (COMMON_FILES / "mole_order.txt").write_text(f"{symbol},{side},{sl},{tp},{entry}", encoding="utf-8")
    return jsonify({"ok": True})


@app.get("/")
def index():
    dist = HERE / "web" / "dist" / "index.html"
    if not dist.exists():
        return "The page is not built yet. Run BUILD_PAGE.bat once, then start this server again.", 200
    return send_from_directory(app.static_folder, "index.html")


if __name__ == "__main__":
    # 127.0.0.1 = this computer only. Do not change to 0.0.0.0.
    app.run(host="127.0.0.1", port=5000)
