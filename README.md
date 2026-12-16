# AI Mole Trading Bot

## What this is

A trading robot for MetaTrader 5 (an Expert Advisor) with an optional live page on your own computer.

1. **The robot** (`MT5/Experts/AIMoleTradingBot.mq5`) runs inside MetaTrader 5 on any broker (XM, HFM, Deriv MT5, Space Markets and others). It turns your chart white with blue buy candles and pink sell candles, and shows a clickable dashboard on the chart. You tap a strategy, set lot size, risk percent and max trades, then press Start.
2. **The localhost page** (`localhost-page/`) is optional. It is a small animated React website on your computer. It shows every chart's robot, live trades, signals, equity, per-strategy results from your trade journal, Start / Stop / Kill buttons, and a scanner where you drop a chart screenshot and the AI suggests a trade.

The robot works fully without the page. Close the page and nothing changes.

## The 14 strategies

| # | Name | Timeframe | Idea |
|---|------|-----------|------|
| 1 | Scalper | M1 | Fast in and out. Target by price distance so profit grows with lot size. Quick-exit timers. |
| 2 | Breakout | M1 | Strong candle breaks the recent range, trailing stop rides it. |
| 3 | Pullback | M1 | Buys dips in an uptrend, sells bounces in a downtrend. Same timers as the scalper. |
| 4 | 15m Trend | M15 | Moving average cross with a trend filter, fixed reward to risk. |
| 5 | Liq Sweep | M5 | Price grabs a swing high or low, next candle closes back inside, enter. |
| 6 | AI Mole | M1 to M15 | AI scores 20 strategies, picks one, sends the idea to Telegram. You approve on the dashboard (or switch to Auto). The only mode that uses AI for trading ideas. |
| 7 | BB Reversion | M5 | Close outside the Bollinger band then back inside, trade back to the middle band. |
| 8 | Engulfing | M5 | Engulfing candle at a recent swing low or high. |
| 9 | Inside Bar | M5 | Inside bar then a close beyond the mother bar. |
| 10 | Open Range | M5 | First break of the opening range each day. |
| 11 | MACD Cross | M5 | MACD crosses its signal line, only in the direction of a 100 EMA trend. |
| 12 | Stoch Reversal | M5 | Stochastic leaves the oversold or overbought zone, fade the extreme. |
| 13 | Channel Break | M15 | Close beyond the 20 bar channel, stop and target sized by ATR. |
| 14 | Prev Day Break | M15 | First close beyond yesterday's high or low, once per day. |

## Safety built in

Every trade has a hard stop loss. Lot size comes from your Risk % and the stop distance, and a trade is skipped if even the smallest lot would risk more than twice what you asked. There is a max open trades cap, a daily loss limit shared across all charts, a spread filter, an optional dead-session filter, a Kill All button, and a Target Balance after which the robot stops opening trades. **Break-even and trailing stop** (on by default) move the stop to entry once a trade is 80 points in profit, and trail it behind price after 120 points. These reduce risk. They do not make any strategy profitable.

## Install the robot (MetaTrader 5)

1. In MetaTrader 5 choose **File, Open Data Folder**, then open `MQL5`, then `Experts`.
2. Copy `AIMoleTradingBot.mq5` into that folder.
3. Press **F4** to open MetaEditor, open the file, and press **F7** to compile. Read the Errors tab at the bottom. Warnings are fine. If you get errors, send me the first few lines with line numbers.
4. In MetaTrader, right-click **Expert Advisors** in the Navigator, press Refresh, and drag the robot onto a chart on a **demo account**.
5. Make sure **Algo Trading** is switched on in the toolbar.
6. On the chart, tap a strategy, set lot, risk and max trades, then press **START**. STOP asks you to press twice. KILL ALL closes everything.

To hide the dashboard, set `ShowDashboard` to false. The robot then starts trading straight away with the strategy and settings you chose.

## Several markets at once

MetaTrader runs one robot per chart. To trade several markets, open a chart for each (for example XAUUSD, EURUSD, US30) and attach the robot to each, with the **same magic number**. Each chart can run a different strategy. The page shows all of them together, the daily loss limit counts the whole account, and Start all / Stop all / Kill all from the page or Telegram reach every chart.

## Trade journal

Every closed trade is saved to `mole_journal.csv` (in the MetaTrader Common Files folder) with its strategy. The page turns that into a results table per strategy: trades, win rate, net profit, average win and loss, and profit factor. Do not judge a strategy on a handful of trades. Wait for a few hundred.

## Telegram: signals and remote control

In MetaTrader choose **Tools, Options, Expert Advisors**, tick **Allow WebRequest**, and add `https://api.telegram.org` and your AI address (default `https://openrouter.ai`). Fill in `AI_ApiKey`, `TG_BotToken` and `TG_ChatId`. These are used only by the AI Mole strategy for trading ideas.

Remote control lets you run your robots from your phone. On **one chart only**, set `TG_RemoteControl` to true and put your own Telegram user id in `TG_AdminUserId` (message the bot @userinfobot on Telegram to get it). Then send your bot `/status`, `/start`, `/stop` or `/kill`. Only your user id is obeyed, anyone else in the group is ignored. Keep your bot token private, because anyone who has it can control the bot.

## Install the localhost page (optional)

1. Install Python 3 and Node.js.
2. Double-click `localhost-page/BUILD_PAGE.bat` once. It installs everything and builds the page.
3. Double-click `localhost-page/START_PAGE.bat`, paste your AI key if you want the scanner, then open http://localhost:5000.
4. The robot must be running with `WriteFeed` on. If the page says there is no robot data, set the environment variable `MT5_COMMON` to your MetaTrader Common Files folder.

The scanner tries the 20 library strategies first, then can search the web for another strategy if none fits. Its prices come from an AI reading a picture, so they can be wrong. Check them before pressing Take trade. If price moves too far from the scanned entry before the robot picks the order up, the robot refuses it.

## Optimising a strategy (MetaTrader's Strategy Tester)

The tester does the optimising, using your own broker's data.

1. In MetaTrader press **Ctrl+R** to open the Strategy Tester.
2. Pick **AIMoleTradingBot**, your symbol, a period of at least 6 months, and **Every tick based on real ticks** if your broker offers it.
3. Set `ShowDashboard` to false and `AutoStart` to true, and choose the strategy in `StartStrategy`.
4. Tick **Optimization** and choose **Fast genetic based algorithm**. Tick the box next to the settings to try (for example `StopLossPoints`, `TargetPoints`, `BE_TriggerPoints`, `Trail_DistancePoints`) and give each a start, step and stop.
5. Optimise on the first 70 percent of your history, then test the best few results on the remaining 30 percent that the optimiser never saw. If a setting only wins on the data it was tuned on, it is overfitted, so do not trust it.
6. Judge by profit factor and maximum drawdown together, not by profit alone.

## Honest status

None of this has been compiled in MetaEditor or run against a broker. The Python server was tested here against sample files, and the React page was syntax-checked, but the robot was checked only by reading and by structural checks. Expect to fix a few small errors on the first compile, and test every strategy in the Strategy Tester and then on a demo account for a few weeks before real money. The dashboard buttons, the AI part and Telegram do not work in the Strategy Tester, so test those on a demo chart. No strategy here is guaranteed to make money, and a fast scalper can lose steadily when the spread is large compared with its target.
