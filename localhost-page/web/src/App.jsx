import { useEffect, useRef, useState } from "react";

// names must match what the robot writes in its status files
const STRATEGIES = [
  "Scalper", "Breakout", "Pullback", "15m Trend", "Liq Sweep",
  "AI Mole", "BB Reversion", "Engulfing", "Inside Bar", "Open Range",
  "MACD Cross", "Stoch Reversal", "Channel Break", "Prev Day Break",
];

const AI_LIBRARY = [
  "Trend following", "Breakout", "Pullback to MA", "Liquidity sweep", "Range reversal",
  "Momentum", "Support/resistance bounce", "Opening range breakout", "Mean reversion",
  "Higher timeframe alignment", "Engulfing reversal", "Inside bar breakout", "RSI divergence",
  "MA crossover", "Squeeze breakout", "Fair value gap retest", "Break and retest",
  "Double top/bottom", "Trendline bounce", "Session high/low sweep",
];

const money = (n) => (n >= 0 ? "+" : "-") + "$" + Math.abs(n).toFixed(2);

function LineChart({ points, empty = "Waiting for data..." }) {
  const w = 560, h = 160;
  if (points.length < 2) return <div className="sub">{empty}</div>;
  const min = Math.min(...points), max = Math.max(...points);
  const span = max - min || 1;
  const path = points
    .map((p, i) => `${i ? "L" : "M"}${(i / (points.length - 1)) * w},${h - ((p - min) / span) * (h - 14) - 7}`)
    .join(" ");
  return (
    <svg viewBox={`0 0 ${w} ${h}`} width="100%" height="160">
      <defs>
        <linearGradient id="eq" x1="0" x2="1">
          <stop offset="0%" stopColor="#3aa0ff" />
          <stop offset="100%" stopColor="#ff5fa8" />
        </linearGradient>
        <linearGradient id="fill" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#3aa0ff" stopOpacity="0.35" />
          <stop offset="100%" stopColor="#3aa0ff" stopOpacity="0" />
        </linearGradient>
      </defs>
      <path d={`${path} L${w},${h} L0,${h} Z`} fill="url(#fill)" />
      <path d={path} fill="none" stroke="url(#eq)" strokeWidth="3" strokeLinecap="round" />
    </svg>
  );
}

function Scanner({ symbols, runningSymbols }) {
  const [file, setFile] = useState(null);
  const [preview, setPreview] = useState("");
  const [busy, setBusy] = useState(false);
  const [res, setRes] = useState(null);
  const [tp, setTp] = useState("tp1");
  const [sym, setSym] = useState("");
  const [msg, setMsg] = useState("");
  const [over, setOver] = useState(false);
  const input = useRef();

  const symbol = sym || symbols[0] || "";
  const canSend = runningSymbols.includes(symbol);

  const pick = (f) => {
    if (!f) return;
    setFile(f); setRes(null); setMsg("");
    setPreview(URL.createObjectURL(f));
  };

  // paste a screenshot straight from the clipboard
  useEffect(() => {
    const onPaste = (e) => {
      const item = [...(e.clipboardData?.items || [])].find((i) => i.type.startsWith("image/"));
      if (item) pick(item.getAsFile());
    };
    window.addEventListener("paste", onPaste);
    return () => window.removeEventListener("paste", onPaste);
  }, []);

  const scan = async () => {
    setBusy(true); setRes(null); setMsg("");
    const fd = new FormData();
    fd.append("image", file);
    try {
      const r = await fetch("/api/scan", { method: "POST", body: fd });
      setRes(await r.json());
    } catch (e) { setRes({ error: String(e) }); }
    setBusy(false);
  };

  const take = async () => {
    const r = await fetch("/api/order", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ symbol, direction: res.direction, stop_loss: res["stop_loss"], tp: res[tp], entry: res.entry }),
    });
    const j = await r.json();
    setMsg(j.ok ? "Order sent to the robot on " + symbol + "." : j.error);
  };

  const tradable = res && !res.error && (res.direction === "buy" || res.direction === "sell");

  return (
    <>
      <div
        className={"drop " + (over ? "over" : "")}
        onClick={() => input.current.click()}
        onDragOver={(e) => { e.preventDefault(); setOver(true); }}
        onDragLeave={() => setOver(false)}
        onDrop={(e) => { e.preventDefault(); setOver(false); pick(e.dataTransfer.files[0]); }}
      >
        {preview ? <img src={preview} alt="chart" /> : "Drop a chart screenshot here, click to browse, or paste it with Ctrl+V"}
        <input ref={input} type="file" accept="image/*" hidden onChange={(e) => pick(e.target.files[0])} />
      </div>
      <div style={{ marginTop: 14 }}>
        <button className="btn" disabled={!file || busy} onClick={scan}>{busy ? "Scanning..." : "Scan chart"}</button>
      </div>

      {res && (
        <div className="scan-result">
          {res.error ? (
            <div className="down">{res.error}</div>
          ) : (
            <>
              <div style={{ fontWeight: 800, fontSize: 18 }}>
                {res.strategy} <span className={"tag " + res.direction}>{String(res.direction).toUpperCase()}</span>
              </div>
              <div className="sub">
                Confidence: {res.confidence} | From: {res.source === "outside" ? "outside the library (web)" : "the 20-strategy library"}
              </div>
              {res.rules && <div className="sub" style={{ marginTop: 8 }}>Rules: {res.rules}</div>}
              <div className="tps">
                <span>Entry {res.entry}</span>
                <span className="down">SL {res["stop_loss"]}</span>
                <span className="up">TP1 {res.tp1}</span>
                <span className="up">TP2 {res.tp2}</span>
                <span className="up">TP3 {res.tp3}</span>
              </div>
              <div className="sub">{res.reason}</div>
              {tradable && (
                <div style={{ marginTop: 14 }}>
                  <div className="sub" style={{ marginBottom: 8 }}>Do you want to take this trade? Pick the market and the target:</div>
                  <select className="sel" value={symbol} onChange={(e) => setSym(e.target.value)}>
                    {symbols.map((s) => <option key={s} value={s}>{s}</option>)}
                  </select>
                  {["tp1", "tp2", "tp3"].map((k) => (
                    <label key={k} style={{ marginRight: 14 }}>
                      <input type="radio" checked={tp === k} onChange={() => setTp(k)} /> {k.toUpperCase()}
                    </label>
                  ))}
                  <div style={{ marginTop: 12 }}>
                    <button className="btn go" disabled={!canSend} onClick={take}>Take trade</button>
                    {!canSend && <span className="warn"> Press Start on the robot for {symbol || "that market"} first.</span>}
                  </div>
                </div>
              )}
              {msg && <div className="sub" style={{ marginTop: 10 }}>{msg}</div>}
              <div className="warn">The AI can misread a chart. Check the prices against your own chart before taking the trade. If price moves too far before the robot picks it up, the robot refuses the order.</div>
            </>
          )}
        </div>
      )}
    </>
  );
}

export default function App() {
  const [st, setSt] = useState(null);
  const [log, setLog] = useState([]);
  const [eq, setEq] = useState([]);
  const [jr, setJr] = useState(null);
  const [note, setNote] = useState("");

  useEffect(() => {
    const tick = async () => {
      try {
        const s = await (await fetch("/api/status")).json();
        setSt(s);
        const first = s.instances && s.instances[0];
        if (first && first.equity) setEq((p) => [...p.slice(-119), first.equity]);
        setLog(await (await fetch("/api/signals")).json());
        setJr(await (await fetch("/api/journal")).json());
      } catch (e) { /* server not up yet */ }
    };
    tick();
    const id = setInterval(tick, 1000);
    return () => clearInterval(id);
  }, []);

  const send = async (cmd) => {
    if (cmd === "KILL" && !window.confirm("Close EVERY open trade and stop all robots?")) return;
    const r = await fetch("/api/control", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ cmd }),
    });
    const j = await r.json();
    setNote(j.ok ? cmd + " sent to every chart." : j.error);
  };

  const instances = st && st.instances ? st.instances : [];
  const fresh = instances.filter((i) => i.ageSec < 15);
  const live = fresh.length > 0;
  const acct = fresh[0];
  const anyRunning = fresh.some((i) => i.running);
  const positions = fresh.flatMap((i) => i.positions.map((p) => ({ ...p, symbol: p.symbol || i.symbol })));
  const floating = positions.reduce((a, p) => a + p.profit, 0);
  const today = acct ? acct.equity - acct.dayStart : 0;
  const toGoal = acct && acct.target > 0 ? Math.min(100, (acct.balance / acct.target) * 100) : 0;
  const symbols = fresh.map((i) => i.symbol);
  const runningSymbols = fresh.filter((i) => i.running).map((i) => i.symbol);

  return (
    <>
      <div className="bg-blobs"><i className="blob b1" /><i className="blob b2" /><i className="blob b3" /></div>
      <div className="app">
        <div className="topbar">
          <div className="brand">AI MOLE TRADING BOT</div>
          <div className={"pill " + (live && anyRunning ? "on" : "off")}>
            {live ? (anyRunning ? "TRADING" : "STOPPED") : "NO ROBOT DATA"}
          </div>
        </div>

        {!live && (
          <div className="card full"><div className="sub">{st?.error || "Waiting for a robot. Last data is more than 15 seconds old."} Attach the robot to a chart with WriteFeed set to true, and check that server.py can find the MetaTrader Common Files folder.</div></div>
        )}

        {live && (
          <div className="grid">
            <div className="card">
              <h3>Balance</h3>
              <div className="big">${acct.balance.toFixed(2)}</div>
              <div className={"sub " + (today >= 0 ? "up" : "down")}>Today {money(today)}</div>
              {acct.target > 0 && (<><div className="bar"><i style={{ width: toGoal + "%" }} /></div><div className="sub">{toGoal.toFixed(1)}% of ${acct.target} goal</div></>)}
            </div>

            <div className="card">
              <h3>Charts running</h3>
              {fresh.map((i) => (
                <div key={i.symbol} className="inst">
                  <b>{i.symbol}</b> <span className="sub">{i.strategy}</span>
                  <span className={"tag " + (i.running ? "buy" : "sell")} style={{ marginLeft: 8 }}>{i.running ? "LIVE" : "STOPPED"}</span>
                  <span className="sub"> {i.positions.length}/{i.maxTrades} open</span>
                </div>
              ))}
            </div>

            <div className="card">
              <h3>Floating profit</h3>
              <div className={"big " + (floating >= 0 ? "up" : "down")}>{money(floating)}</div>
              <div className="sub">Equity ${acct.equity.toFixed(2)}</div>
            </div>

            <div className="card wide">
              <h3>Equity curve</h3>
              <LineChart points={eq} />
            </div>

            <div className="card">
              <h3>Controls (every chart)</h3>
              <div className="row-btns">
                <button className="btn go" onClick={() => send("START")}>Start all</button>
                <button className="btn" onClick={() => send("STOP")}>Stop all</button>
                <button className="btn kill" onClick={() => send("KILL")}>Kill all</button>
              </div>
              <div className="sub" style={{ marginTop: 10 }}>{note || "Stop only blocks new trades. Kill all closes every open trade."}</div>
              {acct.aiPlan && (<div className="sub" style={{ marginTop: 10 }}>AI plan: <b>{acct.aiPlan}</b>. {acct.aiReason}</div>)}
            </div>

            <div className="card full">
              <h3>Strategies</h3>
              <div className="strategies">
                {STRATEGIES.map((n, i) => {
                  const on = fresh.filter((x) => x.strategy === n && x.running).map((x) => x.symbol);
                  const sel = fresh.filter((x) => x.strategy === n && !x.running).map((x) => x.symbol);
                  return (
                    <div key={n} className={"strat " + (on.length ? "live" : "")} style={{ animationDelay: i * 0.05 + "s" }}>
                      <div className="name">{n}</div>
                      <div className="state">{on.length ? "LIVE on " + on.join(", ") : sel.length ? "selected, stopped" : "idle"}</div>
                    </div>
                  );
                })}
              </div>
            </div>

            <div className="card wide">
              <h3>Strategy results (from the trade journal)</h3>
              {!jr || jr.stats.length === 0 ? <div className="sub">No closed trades yet. Results appear here as trades close.</div> : (
                <table>
                  <thead><tr><th>Strategy</th><th>Trades</th><th>Win %</th><th>Net</th><th>Avg win</th><th>Avg loss</th><th>Profit factor</th></tr></thead>
                  <tbody>
                    {jr.stats.map((s) => (
                      <tr key={s.strategy}>
                        <td>{s.strategy}</td><td>{s.trades}</td><td>{s.winRate}%</td>
                        <td className={s.net >= 0 ? "up" : "down"}>{money(s.net)}</td>
                        <td>{money(s.avgWin)}</td><td>{money(s.avgLoss)}</td>
                        <td>{s.profitFactor === null ? "-" : s.profitFactor}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
              <div className="sub" style={{ marginTop: 10 }}>A strategy needs a few hundred trades before these numbers mean much. Profit factor above 1 means it made more than it lost.</div>
            </div>

            <div className="card">
              <h3>Journal profit curve</h3>
              <LineChart points={jr ? jr.curve : []} empty="No closed trades yet." />
            </div>

            <div className="card wide">
              <h3>Open trades</h3>
              {positions.length === 0 ? <div className="sub">No open trades.</div> : (
                <table>
                  <thead><tr><th>Ticket</th><th>Market</th><th>Side</th><th>Lots</th><th>Open</th><th>Profit</th></tr></thead>
                  <tbody>
                    {positions.map((p) => (
                      <tr key={p.ticket}>
                        <td>{p.ticket}</td><td>{p.symbol}</td>
                        <td><span className={"tag " + p.type.toLowerCase()}>{p.type}</span></td>
                        <td>{p.lots}</td><td>{p.open}</td>
                        <td className={p.profit >= 0 ? "up" : "down"}>{money(p.profit)}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>

            <div className="card">
              <h3>Signal feed</h3>
              <div className="feed">
                {log.length === 0 && <div className="sub">No signals yet.</div>}
                {log.map((l, i) => (
                  <div key={l + i} className={"row " + (/sell/i.test(l) ? "sell" : /buy/i.test(l) ? "buy" : "")}>{l}</div>
                ))}
              </div>
            </div>

            <div className="card full">
              <h3>Recent closed trades</h3>
              {!jr || jr.recent.length === 0 ? <div className="sub">Nothing closed yet.</div> : (
                <table>
                  <thead><tr><th>Time</th><th>Market</th><th>Strategy</th><th>Side</th><th>Lots</th><th>Result</th></tr></thead>
                  <tbody>
                    {jr.recent.map((r, i) => (
                      <tr key={r.time + i}>
                        <td>{r.time}</td><td>{r.symbol}</td><td>{r.strategy}</td>
                        <td><span className={"tag " + r.side.toLowerCase()}>{r.side}</span></td>
                        <td>{r.lots}</td>
                        <td className={r.profit >= 0 ? "up" : "down"}>{money(r.profit)}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>
          </div>
        )}

        <div className="grid" style={{ marginTop: 18 }}>
          <div className="card wide">
            <h3>Chart scanner</h3>
            <Scanner symbols={symbols} runningSymbols={runningSymbols} />
          </div>
          <div className="card">
            <h3>AI strategy library (20)</h3>
            <div className="sub" style={{ lineHeight: 1.9 }}>{AI_LIBRARY.join(" · ")}</div>
          </div>
        </div>
      </div>
    </>
  );
}
