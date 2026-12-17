//+------------------------------------------------------------------+
//| AIMoleTradingBot.mq5                                             |
//| 10 strategies, clickable chart dashboard, AI Mole + Telegram,    |
//| localhost feed. Telegram/AI are used ONLY by the AI Mole mode.   |
//| Test on a DEMO account first. No strategy is guaranteed to win.  |
//+------------------------------------------------------------------+
#property copyright "Sidwell"
#property version   "5.00"
#property description "AI Mole Trading Bot - multi strategy EA with dashboard"

#include <Trade\Trade.mqh>
CTrade trade;

#define PFX "MOLE_"

enum ENUM_STRAT
{
   ST_SCALPER  = 1,  // 1 Scalper (M1)
   ST_BREAKOUT = 2,  // 2 Momentum Breakout (M1)
   ST_PULLBACK = 3,  // 3 Trend Pullback (M1)
   ST_TREND15  = 4,  // 4 15 Minute Trend (M15)
   ST_SWEEP    = 5,  // 5 Liquidity Sweep
   ST_AI       = 6,  // 6 AI Mole (AI + Telegram)
   ST_BBREV    = 7,  // 7 Bollinger Reversion (M5)
   ST_ENGULF   = 8,  // 8 Engulfing Reversal (M5)
   ST_INSIDE   = 9,  // 9 Inside Bar Breakout (M5)
   ST_ORB      = 10, // 10 Opening Range Breakout (M5)
   ST_MACD     = 11, // 11 MACD Trend Cross (M5)
   ST_STOCH    = 12, // 12 Stochastic Reversal (M5)
   ST_CHANNEL  = 13, // 13 Channel Breakout with ATR stop (M15)
   ST_PDAY     = 14  // 14 Previous Day High/Low Break (M15)
};
#define STRAT_COUNT 14

enum ENUM_AI_MODE { AI_APPROVAL = 0, AI_AUTO = 1 };

string StratName(ENUM_STRAT s)
{
   switch(s)
   {
      case ST_SCALPER:  return "Scalper";
      case ST_BREAKOUT: return "Breakout";
      case ST_PULLBACK: return "Pullback";
      case ST_TREND15:  return "15m Trend";
      case ST_SWEEP:    return "Liq Sweep";
      case ST_AI:       return "AI Mole";
      case ST_BBREV:    return "BB Reversion";
      case ST_ENGULF:   return "Engulfing";
      case ST_INSIDE:   return "Inside Bar";
      case ST_ORB:      return "Open Range";
      case ST_MACD:     return "MACD Cross";
      case ST_STOCH:    return "Stoch Reversal";
      case ST_CHANNEL:  return "Channel Break";
      case ST_PDAY:     return "Prev Day Break";
   }
   return "";
}

//--- general
input group "General"
input ENUM_STRAT StartStrategy   = ST_SCALPER; // Strategy selected at start (dashboard can change it)
input bool   ShowDashboard       = true;       // Show the clickable dashboard on the chart
input bool   AutoStart           = false;      // Start trading immediately (always on if dashboard is hidden)
input long   MagicNumber         = 777001;     // Magic number
input double StartLot            = 0.01;       // Lot used when Risk % is 0
input double RiskPercent         = 1.0;        // Risk per trade, % of balance (0 = use fixed lot)
input int    MaxTradesDefault    = 3;          // Max open trades
input double TargetBalance       = 2000.0;     // Keep trading until balance reaches this (0 = no target)
input double DailyLossLimit      = 20.0;       // Stop for the day if the loss reaches this (account currency)
input double MaxLotCap           = 0.50;       // Lot never goes above this
input int    StopLossPoints      = 150;        // Hard stop loss in points
input int    MaxSpreadPoints     = 30;         // Skip trading if spread is wider (0 = off)
input double LotStepUp           = 0.01;       // Lot added after each win (fixed-lot mode only)
input bool   ScaleAfterWins      = true;       // Grow lot after wins, reset after a loss (fixed-lot mode only)

input group "Trading hours (dead session filter)"
input bool   UseSessionFilter    = false;      // Only trade between these server hours
input int    SessionStartHour    = 7;          // Start hour (server time)
input int    SessionEndHour      = 21;         // End hour (server time)

input group "Scaling profit target and exit timers (Scalper and Pullback only)"
input bool   UsePointsTarget     = true;       // Target by price distance so profit grows with lot size
input int    TargetPoints        = 60;         // Target distance in points
input int    ProfitExitSeconds   = 45;         // Close a trade in profit after this many seconds (0 = off)
input double MinProfitPerLot     = 50.0;       // ...if profit is at least this much per 1.0 lot
input int    LossExitSeconds     = 180;        // Close a trade still in loss after this many seconds (0 = off)

input group "Break-even and trailing stop (all strategies)"
input bool   UseBreakEven        = true;       // Move the stop to entry once the trade is in profit
input int    BE_TriggerPoints    = 80;         // Profit in points that triggers break-even
input int    BE_LockPoints       = 5;          // Stop is placed this far beyond entry
input bool   UseTrailing         = true;       // Trail the stop behind price
input int    Trail_StartPoints   = 120;        // Profit in points before trailing starts
input int    Trail_DistancePoints= 70;         // Distance of the trailing stop

input group "Strategy settings"
input double S1_ProfitTarget     = 1.0;        // Scalper: money target when UsePointsTarget is off
input int    S1_MAPeriod         = 20;
input int    S2_RangeBars        = 20;
input double S2_BodyMultiplier   = 1.5;
input int    S2_TrailPoints      = 80;
input int    S3_FastMA           = 20;
input int    S3_SlowMA           = 100;
input int    S3_RSIPeriod        = 7;
input double S3_ProfitTarget     = 1.5;        // Pullback: money target when UsePointsTarget is off
input int    S4_FastMA           = 20;
input int    S4_SlowMA           = 50;
input int    S4_FilterMA         = 200;
input double S4_RewardRisk       = 2.0;
input ENUM_TIMEFRAMES S5_Timeframe = PERIOD_M5;
input int    S5_LookbackBars     = 20;
input int    S5_MinSweepPoints   = 5;
input int    S5_StopBufferPoints = 10;
input double S5_RewardRisk       = 1.5;
input int    S7_BBPeriod         = 20;         // Bollinger period
input double S7_BBDeviation      = 2.0;        // Bollinger deviation
input int    S8_SwingBars        = 10;         // Engulfing: bars that define a swing low/high
input double S8_RewardRisk       = 1.5;
input double S9_RewardRisk       = 1.5;        // Inside bar reward:risk
input int    S10_StartHour       = 8;          // Opening range start hour (server time)
input int    S10_RangeMinutes    = 30;         // Opening range length in minutes
input double S10_RewardRisk      = 1.5;
input int    BufferPoints        = 10;         // Extra room beyond swing stops (strategies 8, 9, 10)
input int    S11_TrendMA         = 100;        // MACD strategy: trend filter EMA
input double S11_RewardRisk      = 1.5;
input int    S12_Oversold        = 20;         // Stochastic oversold level
input int    S12_Overbought      = 80;         // Stochastic overbought level
input double S12_RewardRisk      = 1.2;
input int    S13_Lookback        = 20;         // Channel breakout lookback bars (M15)
input double S13_ATRStopMult     = 1.5;        // Stop = this many ATR
input double S13_ATRTargetMult   = 3.0;        // Target = this many ATR
input double S14_RewardRisk      = 2.0;        // Previous day break reward:risk

input group "AI Mole (only used by the AI Mole strategy)"
input string AI_ApiKey           = "";         // AI provider API key
input string AI_Url              = "https://openrouter.ai/api/v1/chat/completions";
input string AI_Model            = "anthropic/claude-sonnet-4.5";
input int    AI_IntervalMinutes  = 5;          // How often the AI re-checks the market
input int    AI_TimeoutMs        = 8000;       // Web request timeout (ms)
input ENUM_AI_MODE AI_Mode       = AI_APPROVAL;// Approval = you tap Approve, Auto = it trades itself
input string TG_BotToken         = "";         // Telegram bot token
input string TG_ChatId           = "";         // Telegram group / channel chat id
input bool   TG_RemoteControl    = false;      // Accept /status /start /stop /kill from Telegram (turn on for ONE chart only)
input string TG_AdminUserId      = "";         // Your Telegram user id: only this person can send commands

input group "Localhost page and chart look"
input bool   WriteFeed           = true;       // Write status files for the localhost page
input bool   ReadOrders          = true;       // Let the localhost page send trades (scanner Take Trade)
input bool   WriteJournal        = true;       // Save every closed trade to mole_journal.csv for the page
input bool   ApplyChartColors    = true;       // White chart, blue buy candles, pink sell candles

//--- runtime state
ENUM_STRAT g_strategy;
bool   g_running      = false;
bool   g_stopPending  = false;
double g_lot;
int    g_maxTrades;
double g_riskPct;

int    hMA1, hMA3f, hMA3s, hRSI3, hMA4f, hMA4s, hMA4t, hBB, hMACD, hEMA11, hStoch, hATR;
datetime lastBarTime = 0;
double dayStartBalance;
int    dayOfYearStored = -1;
ulong  lastCheckedDealTicket = 0;
double fixedLotNow;
int    orbTradedDay = -1;
int    pdayTradedDay = -1;
long   g_lastCtl = 0;        // last remote-control command number applied
long   tgOffset = 0;         // Telegram update offset
datetime tgLastPoll = 0;

// AI plan
bool     ai_planReady   = false;
bool     ai_waitApprove = false;
int      ai_dir         = 0;
double   ai_sl          = 0;
double   ai_tp          = 0;
string   ai_name        = "";
string   ai_reason      = "";
datetime ai_lastAsk     = 0;
datetime ai_planTime    = 0;

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
void SetChartLook()
{
   if(!ApplyChartColors) return;
   long c = ChartID();
   ChartSetInteger(c, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(c, CHART_COLOR_BACKGROUND, clrWhite);
   ChartSetInteger(c, CHART_COLOR_FOREGROUND, clrBlack);
   ChartSetInteger(c, CHART_COLOR_GRID, C'235,235,235');
   ChartSetInteger(c, CHART_COLOR_CHART_UP, clrDodgerBlue);
   ChartSetInteger(c, CHART_COLOR_CHART_DOWN, clrHotPink);
   ChartSetInteger(c, CHART_COLOR_CANDLE_BULL, clrDodgerBlue);
   ChartSetInteger(c, CHART_COLOR_CANDLE_BEAR, clrHotPink);
   ChartSetInteger(c, CHART_COLOR_CHART_LINE, clrBlack);
   ChartSetInteger(c, CHART_SHOW_GRID, false);
}

void ResetDay()
{
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   dayOfYearStored = t.day_of_year;
   dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
}

bool DailyLimitHit()
{
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(t.day_of_year != dayOfYearStored) ResetDay();
   return((dayStartBalance - AccountInfoDouble(ACCOUNT_EQUITY)) >= DailyLossLimit);
}

bool TargetReached()
{
   if(TargetBalance <= 0) return false;
   return(AccountInfoDouble(ACCOUNT_BALANCE) >= TargetBalance);
}

bool InSession()
{
   if(!UseSessionFilter) return true;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(SessionStartHour <= SessionEndHour)
      return(t.hour >= SessionStartHour && t.hour < SessionEndHour);
   return(t.hour >= SessionStartHour || t.hour < SessionEndHour);
}

bool SpreadOK()
{
   if(MaxSpreadPoints <= 0) return true;
   return(SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) <= MaxSpreadPoints);
}

// every gate a new trade must pass
bool CanTrade()
{
   if(!g_running) return false;
   if(TargetReached()) { g_running = false; return false; }
   if(DailyLimitHit()) return false;
   if(!InSession()) return false;
   if(!SpreadOK()) return false;
   return true;
}

int CountOpen()
{
   int n = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == MagicNumber) n++;
   }
   return n;
}

// positions are tagged "MOLE|<strategy number>" so each strategy manages only its own
bool IsTagged(string cmt, int tag)
{
   return(StringFind(cmt, "MOLE|" + IntegerToString(tag) + "|") == 0);
}

double NormalizeLot(double lot)
{
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0) step = 0.01;
   lot = MathMin(MathMin(maxL, MaxLotCap), lot);
   lot = MathFloor(lot / step) * step;
   lot = MathMax(minL, lot);
   return NormalizeDouble(lot, 2);
}

// lot from risk % and stop distance. Returns 0 if even the smallest lot risks over 2x the wanted risk.
double LotFromRisk(double slPoints)
{
   if(g_riskPct <= 0 || slPoints <= 0) return NormalizeLot(fixedLotNow);
   double riskMoney = AccountInfoDouble(ACCOUNT_BALANCE) * g_riskPct / 100.0;
   double tickVal   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double pt        = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(tickVal <= 0 || tickSize <= 0) return NormalizeLot(fixedLotNow);
   double valuePerPointPerLot = tickVal * (pt / tickSize);
   double raw  = riskMoney / (slPoints * valuePerPointPerLot);
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(raw < minL && minL * slPoints * valuePerPointPerLot > riskMoney * 2.0) return 0.0;
   return NormalizeLot(raw);
}

double SafeStopPoints(double wanted)
{
   long lvl = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long frz = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return MathMax(wanted, (double)MathMax(lvl, frz) + 5.0);
}

void UpdateLotFromHistory()
{
   if(!ScaleAfterWins) { fixedLotNow = g_lot; return; }
   if(!HistorySelect(TimeCurrent() - 86400*2, TimeCurrent())) return;
   for(int i = HistoryDealsTotal()-1; i >= 0; i--)
   {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0) continue;
      if(HistoryDealGetInteger(tk, DEAL_MAGIC) != MagicNumber) continue;
      if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      if(HistoryDealGetInteger(tk, DEAL_ENTRY) != DEAL_ENTRY_OUT) continue;
      if(tk == lastCheckedDealTicket) return;
      lastCheckedDealTicket = tk;
      double p = HistoryDealGetDouble(tk, DEAL_PROFIT) + HistoryDealGetDouble(tk, DEAL_SWAP) + HistoryDealGetDouble(tk, DEAL_COMMISSION);
      if(p > 0) fixedLotNow = MathMin(MaxLotCap, fixedLotNow + LotStepUp);
      else      fixedLotNow = g_lot;
      return;
   }
}

// append a line to the signal feed the localhost page shows
void FeedSignal(string text)
{
   if(!WriteFeed) return;
   int h = FileOpen("mole_signals.log", FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h == INVALID_HANDLE) return;
   FileSeek(h, 0, SEEK_END);
   FileWriteString(h, TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS) + " | " + text + "\r\n");
   FileClose(h);
}

bool OpenTrade(bool isBuy, double slPoints, double tpPoints = 0, int tag = -1)
{
   if(CountOpen() >= g_maxTrades) return false;
   if(tag < 0) tag = (int)g_strategy;
   double pt  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   slPoints = SafeStopPoints(slPoints);
   if(tpPoints > 0) tpPoints = SafeStopPoints(tpPoints);
   double lot = LotFromRisk(slPoints);
   if(lot <= 0.0)
   {
      FeedSignal("Skipped: the smallest lot would risk more than twice your Risk %. Raise Risk % or use a bigger account.");
      return false;
   }
   string cmt = "MOLE|" + IntegerToString(tag) + "|";
   bool ok;
   if(isBuy)
   {
      double sl = NormalizeDouble(ask - slPoints*pt, digits);
      double tp = (tpPoints > 0) ? NormalizeDouble(ask + tpPoints*pt, digits) : 0;
      ok = trade.Buy(lot, _Symbol, ask, sl, tp, cmt);
   }
   else
   {
      double sl = NormalizeDouble(bid + slPoints*pt, digits);
      double tp = (tpPoints > 0) ? NormalizeDouble(bid - tpPoints*pt, digits) : 0;
      ok = trade.Sell(lot, _Symbol, bid, sl, tp, cmt);
   }
   if(ok) FeedSignal(StringFormat("%s %s %s lot %.2f", StratName((ENUM_STRAT)tag), isBuy ? "BUY" : "SELL", _Symbol, lot));
   else   PrintFormat("Order failed: %d %s", trade.ResultRetcode(), trade.ResultRetcodeDescription());
   return ok;
}

void CloseInProfit(double target, int tag)
{
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      if(!IsTagged(PositionGetString(POSITION_COMMENT), tag)) continue;
      if(PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP) >= target) trade.PositionClose(tk);
   }
}

// close positions that moved TargetPoints in our favour; dollars scale with lot size
void CloseByPoints(int tag)
{
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      if(!IsTagged(PositionGetString(POSITION_COMMENT), tag)) continue;
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double cur  = PositionGetDouble(POSITION_PRICE_CURRENT);
      double moved = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? (cur - open) : (open - cur);
      if(moved / pt >= TargetPoints) trade.PositionClose(tk);
   }
}

// timed exits for the two fast scalping strategies only
void TimedExits()
{
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      string cmt = PositionGetString(POSITION_COMMENT);
      if(!IsTagged(cmt, (int)ST_SCALPER) && !IsTagged(cmt, (int)ST_PULLBACK)) continue;
      long age = (long)(TimeCurrent() - (datetime)PositionGetInteger(POSITION_TIME));
      double p = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double minP = MinProfitPerLot * PositionGetDouble(POSITION_VOLUME);
      if(ProfitExitSeconds > 0 && age >= ProfitExitSeconds && p >= minP) trade.PositionClose(tk);
      else if(LossExitSeconds > 0 && age >= LossExitSeconds && p < 0) trade.PositionClose(tk);
   }
}

void TrailStops(int trailPoints)
{
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double dist = SafeStopPoints(trailPoints);
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      if(!IsTagged(PositionGetString(POSITION_COMMENT), (int)ST_BREAKOUT)) continue;
      long type = PositionGetInteger(POSITION_TYPE);
      double sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      if(type == POSITION_TYPE_BUY)
      {
         double n = NormalizeDouble(SymbolInfoDouble(_Symbol, SYMBOL_BID) - dist*pt, digits);
         if(n > sl) trade.PositionModify(tk, n, tp);
      }
      else
      {
         double n = NormalizeDouble(SymbolInfoDouble(_Symbol, SYMBOL_ASK) + dist*pt, digits);
         if(sl == 0 || n < sl) trade.PositionModify(tk, n, tp);
      }
   }
}

// break-even and trailing stop for every position this robot owns on this symbol
void ManageStops()
{
   if(!UseBreakEven && !UseTrailing) return;
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double minDist = SafeStopPoints(0) * pt;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      long type = PositionGetInteger(POSITION_TYPE);
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      double newSL = sl;
      if(type == POSITION_TYPE_BUY)
      {
         double moved = (bid - open) / pt;
         if(UseBreakEven && moved >= BE_TriggerPoints) newSL = MathMax(newSL, open + BE_LockPoints * pt);
         if(UseTrailing && moved >= Trail_StartPoints) newSL = MathMax(newSL, bid - Trail_DistancePoints * pt);
         newSL = NormalizeDouble(newSL, digits);
         if(newSL > sl + pt && newSL < bid - minDist) trade.PositionModify(tk, newSL, tp);
      }
      else
      {
         double moved = (open - ask) / pt;
         if(UseBreakEven && moved >= BE_TriggerPoints)
         {
            double b = open - BE_LockPoints * pt;
            newSL = (newSL == 0) ? b : MathMin(newSL, b);
         }
         if(UseTrailing && moved >= Trail_StartPoints)
         {
            double t = ask + Trail_DistancePoints * pt;
            newSL = (newSL == 0) ? t : MathMin(newSL, t);
         }
         newSL = NormalizeDouble(newSL, digits);
         if(newSL != 0 && (sl == 0 || newSL < sl - pt) && newSL > ask + minDist) trade.PositionModify(tk, newSL, tp);
      }
   }
}

// kill switch: close everything this robot owns and stop trading
void KillAll()
{
   g_running = false;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) == MagicNumber) trade.PositionClose(tk);
   }
}

bool NewBar(ENUM_TIMEFRAMES tf)
{
   datetime t = iTime(_Symbol, tf, 0);
   if(t != lastBarTime) { lastBarTime = t; return true; }
   return false;
}

double BufN(int handle, int buffer, int shift)
{
   double b[];
   ArraySetAsSeries(b, true);
   if(CopyBuffer(handle, buffer, shift, 1, b) < 1) return 0;
   return b[0];
}

double Buf(int handle, int shift) { return BufN(handle, 0, shift); }

//+------------------------------------------------------------------+
//| Strategies 1-5                                                   |
//+------------------------------------------------------------------+
void RunScalper()
{
   if(UsePointsTarget) CloseByPoints((int)ST_SCALPER); else CloseInProfit(S1_ProfitTarget, (int)ST_SCALPER);
   if(!NewBar(PERIOD_M1)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   double ma = Buf(hMA1, 1);
   double close = iClose(_Symbol, PERIOD_M1, 1);
   if(ma == 0) return;
   if(close > ma) OpenTrade(true,  StopLossPoints);
   else           OpenTrade(false, StopLossPoints);
}

void RunBreakout()
{
   TrailStops(S2_TrailPoints);
   if(!NewBar(PERIOD_M1)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   double hi = -DBL_MAX, lo = DBL_MAX, sumBody = 0;
   for(int i = 2; i < 2 + S2_RangeBars; i++)
   {
      hi = MathMax(hi, iHigh(_Symbol, PERIOD_M1, i));
      lo = MathMin(lo, iLow(_Symbol, PERIOD_M1, i));
      sumBody += MathAbs(iClose(_Symbol, PERIOD_M1, i) - iOpen(_Symbol, PERIOD_M1, i));
   }
   double avgBody = sumBody / S2_RangeBars;
   double c1 = iClose(_Symbol, PERIOD_M1, 1), o1 = iOpen(_Symbol, PERIOD_M1, 1);
   if(MathAbs(c1 - o1) < avgBody * S2_BodyMultiplier) return;
   if(c1 > hi)      OpenTrade(true,  StopLossPoints);
   else if(c1 < lo) OpenTrade(false, StopLossPoints);
}

void RunPullback()
{
   if(UsePointsTarget) CloseByPoints((int)ST_PULLBACK); else CloseInProfit(S3_ProfitTarget, (int)ST_PULLBACK);
   if(!NewBar(PERIOD_M1)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   double fast = Buf(hMA3f, 1), slow = Buf(hMA3s, 1), rsi = Buf(hRSI3, 1);
   if(fast == 0 || slow == 0 || rsi == 0) return;
   if(fast > slow && rsi < 35)      OpenTrade(true,  StopLossPoints);
   else if(fast < slow && rsi > 65) OpenTrade(false, StopLossPoints);
}

void RunTrend15()
{
   if(!NewBar(PERIOD_M15)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   double f1 = Buf(hMA4f, 1), f2 = Buf(hMA4f, 2);
   double s1 = Buf(hMA4s, 1), s2 = Buf(hMA4s, 2);
   double t  = Buf(hMA4t, 1);
   double c  = iClose(_Symbol, PERIOD_M15, 1);
   if(f1 == 0 || s1 == 0 || t == 0) return;
   double tpPoints = StopLossPoints * S4_RewardRisk;
   if(f2 <= s2 && f1 > s1 && c > t)      OpenTrade(true,  StopLossPoints, tpPoints);
   else if(f2 >= s2 && f1 < s1 && c < t) OpenTrade(false, StopLossPoints, tpPoints);
}

// bar 2 sweeps a swing level, bar 1 closes back inside: enter as the second candle closes
void RunSweep()
{
   if(!NewBar(S5_Timeframe)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double swingHigh = -DBL_MAX, swingLow = DBL_MAX;
   for(int i = 3; i < 3 + S5_LookbackBars; i++)
   {
      swingHigh = MathMax(swingHigh, iHigh(_Symbol, S5_Timeframe, i));
      swingLow  = MathMin(swingLow,  iLow(_Symbol,  S5_Timeframe, i));
   }
   double h2 = iHigh(_Symbol, S5_Timeframe, 2), l2 = iLow(_Symbol, S5_Timeframe, 2);
   double c1 = iClose(_Symbol, S5_Timeframe, 1), o1 = iOpen(_Symbol, S5_Timeframe, 1);
   double minSweep = S5_MinSweepPoints * pt;
   if(h2 > swingHigh + minSweep && c1 < swingHigh && c1 < o1)
   {
      double slPts = MathMax((h2 - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / pt + S5_StopBufferPoints, 1);
      OpenTrade(false, slPts, slPts * S5_RewardRisk);
   }
   else if(l2 < swingLow - minSweep && c1 > swingLow && c1 > o1)
   {
      double slPts = MathMax((SymbolInfoDouble(_Symbol, SYMBOL_ASK) - l2) / pt + S5_StopBufferPoints, 1);
      OpenTrade(true, slPts, slPts * S5_RewardRisk);
   }
}

//+------------------------------------------------------------------+
//| Strategies 7-10 (new)                                            |
//+------------------------------------------------------------------+
// 7: price closes outside the Bollinger band, then back inside: trade back to the middle band
void RunBBReversion()
{
   if(!NewBar(PERIOD_M5)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double up1 = BufN(hBB, 1, 1), lo1 = BufN(hBB, 2, 1), mid1 = BufN(hBB, 0, 1);
   double up2 = BufN(hBB, 1, 2), lo2 = BufN(hBB, 2, 2);
   if(up1 == 0 || lo1 == 0 || up2 == 0 || lo2 == 0) return;
   double c1 = iClose(_Symbol, PERIOD_M5, 1), c2 = iClose(_Symbol, PERIOD_M5, 2);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(c2 < lo2 && c1 > lo1)
   {
      double tpPts = (mid1 - ask) / pt;
      if(tpPts > 0) OpenTrade(true, StopLossPoints, tpPts);
   }
   else if(c2 > up2 && c1 < up1)
   {
      double tpPts = (bid - mid1) / pt;
      if(tpPts > 0) OpenTrade(false, StopLossPoints, tpPts);
   }
}

// 8: bullish/bearish engulfing candle at a recent swing low/high
void RunEngulfing()
{
   if(!NewBar(PERIOD_M5)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double o1 = iOpen(_Symbol, PERIOD_M5, 1), c1 = iClose(_Symbol, PERIOD_M5, 1);
   double o2 = iOpen(_Symbol, PERIOD_M5, 2), c2 = iClose(_Symbol, PERIOD_M5, 2);
   double l1 = iLow(_Symbol, PERIOD_M5, 1),  l2 = iLow(_Symbol, PERIOD_M5, 2);
   double h1 = iHigh(_Symbol, PERIOD_M5, 1), h2 = iHigh(_Symbol, PERIOD_M5, 2);
   double swingLow = DBL_MAX, swingHigh = -DBL_MAX;
   for(int i = 3; i < 3 + S8_SwingBars; i++)
   {
      swingLow  = MathMin(swingLow,  iLow(_Symbol,  PERIOD_M5, i));
      swingHigh = MathMax(swingHigh, iHigh(_Symbol, PERIOD_M5, i));
   }
   bool bullEng = (c2 < o2 && c1 > o1 && c1 > o2 && o1 < c2);
   bool bearEng = (c2 > o2 && c1 < o1 && c1 < o2 && o1 > c2);
   if(bullEng && l2 <= swingLow)
   {
      double slPts = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - MathMin(l1, l2)) / pt + BufferPoints;
      OpenTrade(true, slPts, slPts * S8_RewardRisk);
   }
   else if(bearEng && h2 >= swingHigh)
   {
      double slPts = (MathMax(h1, h2) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / pt + BufferPoints;
      OpenTrade(false, slPts, slPts * S8_RewardRisk);
   }
}

// 9: an inside bar forms inside a mother bar, then price closes beyond the mother bar
void RunInsideBar()
{
   if(!NewBar(PERIOD_M5)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double h3 = iHigh(_Symbol, PERIOD_M5, 3), l3 = iLow(_Symbol, PERIOD_M5, 3);
   double h2 = iHigh(_Symbol, PERIOD_M5, 2), l2 = iLow(_Symbol, PERIOD_M5, 2);
   double c1 = iClose(_Symbol, PERIOD_M5, 1);
   if(!(h2 < h3 && l2 > l3)) return;
   if(c1 > h3)
   {
      double slPts = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - l3) / pt + BufferPoints;
      OpenTrade(true, slPts, slPts * S9_RewardRisk);
   }
   else if(c1 < l3)
   {
      double slPts = (h3 - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / pt + BufferPoints;
      OpenTrade(false, slPts, slPts * S9_RewardRisk);
   }
}

// 10: trade the first break of the opening range, once per day
void RunORB()
{
   if(!NewBar(PERIOD_M5)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(orbTradedDay == t.day_of_year) return;
   t.hour = S10_StartHour; t.min = 0; t.sec = 0;
   datetime st = StructToTime(t);
   datetime en = st + S10_RangeMinutes * 60;
   if(TimeCurrent() < en) return;                 // range not finished yet
   double hi = -DBL_MAX, lo = DBL_MAX;
   for(int i = 1; i < 300; i++)
   {
      datetime bt = iTime(_Symbol, PERIOD_M5, i);
      if(bt == 0 || bt < st) break;
      if(bt < en) { hi = MathMax(hi, iHigh(_Symbol, PERIOD_M5, i)); lo = MathMin(lo, iLow(_Symbol, PERIOD_M5, i)); }
   }
   if(hi <= lo) return;
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double c1 = iClose(_Symbol, PERIOD_M5, 1);
   if(c1 > hi)
   {
      double slPts = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - lo) / pt + BufferPoints;
      if(OpenTrade(true, slPts, slPts * S10_RewardRisk)) orbTradedDay = t.day_of_year;
   }
   else if(c1 < lo)
   {
      double slPts = (hi - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / pt + BufferPoints;
      if(OpenTrade(false, slPts, slPts * S10_RewardRisk)) orbTradedDay = t.day_of_year;
   }
}

//+------------------------------------------------------------------+
//| Strategies 11-14 (new)                                           |
//+------------------------------------------------------------------+
// 11: MACD line crosses its signal line, only in the direction of a 100 EMA trend filter
void RunMACD()
{
   if(!NewBar(PERIOD_M5)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   double m1 = BufN(hMACD, 0, 1), s1 = BufN(hMACD, 1, 1);
   double m2 = BufN(hMACD, 0, 2), s2 = BufN(hMACD, 1, 2);
   double ema = Buf(hEMA11, 1);
   double c = iClose(_Symbol, PERIOD_M5, 1);
   if(ema == 0) return;
   double tpPts = StopLossPoints * S11_RewardRisk;
   if(m2 <= s2 && m1 > s1 && c > ema)      OpenTrade(true,  StopLossPoints, tpPts);
   else if(m2 >= s2 && m1 < s1 && c < ema) OpenTrade(false, StopLossPoints, tpPts);
}

// 12: Stochastic leaves the oversold / overbought zone: fade the extreme
void RunStochReversal()
{
   if(!NewBar(PERIOD_M5)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   double k1 = BufN(hStoch, 0, 1), k2 = BufN(hStoch, 0, 2);
   if(k1 == 0 && k2 == 0) return;
   double tpPts = StopLossPoints * S12_RewardRisk;
   if(k2 < S12_Oversold && k1 > S12_Oversold)          OpenTrade(true,  StopLossPoints, tpPts);
   else if(k2 > S12_Overbought && k1 < S12_Overbought) OpenTrade(false, StopLossPoints, tpPts);
}

// 13: close beyond the 20 bar channel on M15, stop and target sized by ATR
void RunChannelBreak()
{
   if(!NewBar(PERIOD_M15)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   double atr = Buf(hATR, 1);
   if(atr <= 0) return;
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double hi = -DBL_MAX, lo = DBL_MAX;
   for(int i = 2; i < 2 + S13_Lookback; i++)
   {
      hi = MathMax(hi, iHigh(_Symbol, PERIOD_M15, i));
      lo = MathMin(lo, iLow(_Symbol, PERIOD_M15, i));
   }
   double c1 = iClose(_Symbol, PERIOD_M15, 1);
   double slPts = atr * S13_ATRStopMult / pt;
   double tpPts = atr * S13_ATRTargetMult / pt;
   if(c1 > hi)      OpenTrade(true,  slPts, tpPts);
   else if(c1 < lo) OpenTrade(false, slPts, tpPts);
}

// 14: first M15 close beyond yesterday's high or low, once per day
void RunPrevDayBreak()
{
   if(!NewBar(PERIOD_M15)) return;
   if(!CanTrade()) return;
   UpdateLotFromHistory();
   if(CountOpen() > 0) return;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(pdayTradedDay == t.day_of_year) return;
   double ph = iHigh(_Symbol, PERIOD_D1, 1), pl = iLow(_Symbol, PERIOD_D1, 1);
   if(ph <= 0 || pl <= 0) return;
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double c1 = iClose(_Symbol, PERIOD_M15, 1);
   if(c1 > ph)
   {
      double slPts = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - ph) / pt + StopLossPoints;
      if(OpenTrade(true, slPts, slPts * S14_RewardRisk)) pdayTradedDay = t.day_of_year;
   }
   else if(c1 < pl)
   {
      double slPts = (pl - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / pt + StopLossPoints;
      if(OpenTrade(false, slPts, slPts * S14_RewardRisk)) pdayTradedDay = t.day_of_year;
   }
}

//+------------------------------------------------------------------+
//| Telegram + AI Mole (strategy 6 only)                             |
//+------------------------------------------------------------------+
string UrlEnc(string s)
{
   uchar b[];
   int n = StringToCharArray(s, b, 0, WHOLE_ARRAY, CP_UTF8) - 1;
   string o = "";
   for(int i = 0; i < n; i++)
   {
      uchar c = b[i];
      if((c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '-' || c == '_' || c == '.' || c == '~')
         o += CharToString(c);
      else
         o += StringFormat("%%%02X", c);
   }
   return o;
}

string JsonEsc(string s)
{
   StringReplace(s, "\\", "\\\\");
   StringReplace(s, "\"", "\\\"");
   StringReplace(s, "\r", " ");
   StringReplace(s, "\n", "\\n");
   return s;
}

bool TG_Send(string text)
{
   if(StringLen(TG_BotToken) < 10 || StringLen(TG_ChatId) < 3) return false;
   string url = "https://api.telegram.org/bot" + TG_BotToken + "/sendMessage";
   string body = "chat_id=" + UrlEnc(TG_ChatId) + "&text=" + UrlEnc(text);
   char post[], result[];
   string headers = "Content-Type: application/x-www-form-urlencoded\r\n";
   StringToCharArray(body, post, 0, StringLen(body), CP_UTF8);
   string rh;
   int res = WebRequest("POST", url, headers, 3000, post, result, rh);
   return(res == 200);
}

// tiny JSON reader, enough for the plan the AI returns
string JsonStr(string json, string key)
{
   string k = "\"" + key + "\"";
   int p = StringFind(json, k);
   if(p < 0) return "";
   p = StringFind(json, ":", p);
   if(p < 0) return "";
   p++;
   while(p < StringLen(json) && StringGetCharacter(json, p) == ' ') p++;
   if(StringGetCharacter(json, p) == '"')
   {
      int q = StringFind(json, "\"", p + 1);
      if(q < 0) return "";
      return StringSubstr(json, p + 1, q - p - 1);
   }
   int e = p;
   while(e < StringLen(json) && StringFind(",}\n ", StringSubstr(json, e, 1)) < 0) e++;
   return StringSubstr(json, p, e - p);
}

//+------------------------------------------------------------------+
//| Remote control (Telegram commands and the localhost page)        |
//+------------------------------------------------------------------+
// control file holds "COMMAND,number". Whoever writes it adds 1 to the number,
// every chart's robot applies each new number once.
long ReadControl(string &cmd)
{
   cmd = "";
   if(!FileIsExist("mole_control.txt", FILE_COMMON)) return 0;
   int h = FileOpen("mole_control.txt", FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h == INVALID_HANDLE) return 0;
   string line = FileReadString(h);
   FileClose(h);
   string p[];
   if(StringSplit(line, ',', p) < 2) return 0;
   cmd = p[0];
   StringTrimLeft(cmd); StringTrimRight(cmd);
   return StringToInteger(p[1]);
}

void WriteControl(string cmd)
{
   string old;
   long n = ReadControl(old);
   int w = FileOpen("mole_control.txt", FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(w == INVALID_HANDLE) return;
   FileWriteString(w, cmd + "," + IntegerToString(n + 1));
   FileClose(w);
}

void CheckControlFile()
{
   string cmd;
   long n = ReadControl(cmd);
   if(n <= g_lastCtl) return;
   g_lastCtl = n;
   if(cmd == "STOP")       { g_running = false; g_stopPending = false; FeedSignal("Remote: stopped, no new trades"); }
   else if(cmd == "START") { g_running = true;  g_stopPending = false; FeedSignal("Remote: started"); }
   else if(cmd == "KILL")  { KillAll(); FeedSignal("Remote: KILL ALL, every trade closed and robot stopped"); }
}

long ReadNumAfter(string s, string key)
{
   int p = StringFind(s, key);
   if(p < 0) return 0;
   p += StringLen(key);
   string d = "";
   while(p < StringLen(s))
   {
      ushort c = StringGetCharacter(s, p);
      if((c >= '0' && c <= '9') || (c == '-' && d == "")) d += ShortToString(c);
      else break;
      p++;
   }
   return StringToInteger(d);
}

string StatusText()
{
   return StringFormat("%s on %s: %s\nBalance %.2f | Equity %.2f | Open %d of %d\nToday %.2f",
                       StratName(g_strategy), _Symbol, g_running ? "RUNNING" : "STOPPED",
                       AccountInfoDouble(ACCOUNT_BALANCE), AccountInfoDouble(ACCOUNT_EQUITY),
                       CountOpen(), g_maxTrades, AccountInfoDouble(ACCOUNT_EQUITY) - dayStartBalance);
}

// poll Telegram for commands from the admin. Only ONE chart should have TG_RemoteControl on.
void TG_Poll()
{
   if(!TG_RemoteControl || StringLen(TG_BotToken) < 10 || StringLen(TG_AdminUserId) < 3) return;
   if(TimeCurrent() - tgLastPoll < 5) return;
   tgLastPoll = TimeCurrent();
   string url = "https://api.telegram.org/bot" + TG_BotToken + "/getUpdates?timeout=0&offset=" + IntegerToString(tgOffset);
   char post[], result[];
   string rh;
   int res = WebRequest("GET", url, "", 2000, post, result, rh);
   if(res != 200) return;
   string txt = CharArrayToString(result, 0, -1, CP_UTF8);
   int pos = 0;
   while(true)
   {
      int u = StringFind(txt, "\"update_id\":", pos);
      if(u < 0) break;
      pos = u + 12;
      int nextU = StringFind(txt, "\"update_id\":", pos);
      string seg = (nextU < 0) ? StringSubstr(txt, u) : StringSubstr(txt, u, nextU - u);
      long uid = ReadNumAfter(seg, "\"update_id\":");
      if(uid >= tgOffset) tgOffset = uid + 1;
      long fromId = ReadNumAfter(seg, "\"from\":{\"id\":");
      if(IntegerToString(fromId) != TG_AdminUserId) continue;      // ignore everyone except you
      string cmd = JsonStr(seg, "text");
      StringToLower(cmd);
      StringTrimLeft(cmd); StringTrimRight(cmd);
      int at = StringFind(cmd, "@");
      if(at > 0) cmd = StringSubstr(cmd, 0, at);
      if(cmd == "/stop")        { WriteControl("STOP");  TG_Send("Stop sent to every chart. No new trades will open."); }
      else if(cmd == "/start")  { WriteControl("START"); TG_Send("Start sent to every chart."); }
      else if(cmd == "/kill")   { WriteControl("KILL");  TG_Send("KILL ALL sent. Closing every trade and stopping."); }
      else if(cmd == "/status") { TG_Send(StatusText()); }
      else if(cmd == "/help")   { TG_Send("Commands: /status /start /stop /kill"); }
   }
}

string Snapshot()
{
   string s = "Symbol " + _Symbol + ". ";
   ENUM_TIMEFRAMES tfs[3] = {PERIOD_M1, PERIOD_M5, PERIOD_M15};
   string names[3] = {"M1", "M5", "M15"};
   for(int t = 0; t < 3; t++)
   {
      s += names[t] + " last 12 closes: ";
      for(int i = 12; i >= 1; i--) s += DoubleToString(iClose(_Symbol, tfs[t], i), _Digits) + " ";
      s += "| 20-bar high " + DoubleToString(iHigh(_Symbol, tfs[t], iHighest(_Symbol, tfs[t], MODE_HIGH, 20, 1)), _Digits);
      s += " low " + DoubleToString(iLow(_Symbol, tfs[t], iLowest(_Symbol, tfs[t], MODE_LOW, 20, 1)), _Digits) + ". ";
   }
   s += "Spread points " + IntegerToString((int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD)) + ".";
   return s;
}

void AI_Ask()
{
   if(StringLen(AI_ApiKey) < 10) { Print("AI Mole: no API key set"); return; }
   string prompt =
      "You are a trading strategy selector. Library of 20 strategies: 1 trend following, 2 breakout, 3 pullback to moving average, "
      "4 liquidity sweep, 5 range reversal, 6 momentum, 7 support and resistance bounce, 8 opening range breakout, 9 mean reversion, "
      "10 higher timeframe trend alignment, 11 engulfing candle reversal, 12 inside bar breakout, 13 RSI divergence, 14 moving average crossover, "
      "15 volatility squeeze breakout, 16 fair value gap retest, 17 break and retest, 18 double top or bottom, 19 trendline bounce, 20 session high or low sweep. "
      "Score each for the market data given, pick the single best, and reply ONLY with JSON: "
      "{\"strategy\":\"name\",\"direction\":\"buy or sell or none\",\"stop_loss\":price,\"take_profit\":price,\"reason\":\"one short sentence\"}. "
      "Data: " + Snapshot();

   string body = "{\"model\":\"" + AI_Model + "\",\"messages\":[{\"role\":\"user\",\"content\":\"" + JsonEsc(prompt) + "\"}]}";
   char post[], result[];
   StringToCharArray(body, post, 0, StringLen(body), CP_UTF8);
   string headers = "Content-Type: application/json\r\nAuthorization: Bearer " + AI_ApiKey + "\r\n";
   string rh;
   int res = WebRequest("POST", AI_Url, headers, AI_TimeoutMs, post, result, rh);
   if(res != 200) { PrintFormat("AI Mole: request failed (%d). Is the AI address allowed in Tools > Options > Expert Advisors?", res); return; }

   string reply = CharArrayToString(result, 0, -1, CP_UTF8);
   StringReplace(reply, "\\\"", "\"");
   string dir = JsonStr(reply, "direction");
   StringToLower(dir);
   if(dir != "buy" && dir != "sell") { ai_planReady = false; return; }

   ai_dir    = (dir == "buy") ? 1 : -1;
   ai_sl     = StringToDouble(JsonStr(reply, "stop_loss"));
   ai_tp     = StringToDouble(JsonStr(reply, "take_profit"));
   ai_name   = JsonStr(reply, "strategy");
   ai_reason = JsonStr(reply, "reason");

   // sanity check so a bad reply can never place a nonsense trade
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   bool sane = (ai_dir == 1) ? (ai_sl > 0 && ai_sl < bid && (ai_tp == 0 || ai_tp > ask))
                             : (ai_sl > 0 && ai_sl > ask && (ai_tp == 0 || ai_tp < bid));
   if(!sane) { ai_planReady = false; return; }

   ai_planReady   = true;
   ai_planTime    = TimeCurrent();
   ai_waitApprove = (AI_Mode == AI_APPROVAL);
   string msg = "AI Mole signal on " + _Symbol + ": " + (ai_dir == 1 ? "BUY" : "SELL") +
                "\nStrategy: " + ai_name + "\nSL: " + DoubleToString(ai_sl, _Digits) +
                "\nTP: " + DoubleToString(ai_tp, _Digits) + "\nWhy: " + ai_reason +
                (ai_waitApprove ? "\nWaiting for your approval on the dashboard." : "\nAuto mode: taking the trade.");
   TG_Send(msg);
   FeedSignal("AI plan: " + (ai_dir == 1 ? "BUY " : "SELL ") + ai_name);
}

// the slow AI call is infrequent; the entry itself is instant
void RunAI()
{
   if(ai_planReady && TimeCurrent() - ai_planTime > AI_IntervalMinutes * 120)
   { ai_planReady = false; ai_waitApprove = false; }      // plan went stale
   if(TimeCurrent() - ai_lastAsk >= AI_IntervalMinutes * 60 && CountOpen() < g_maxTrades && !ai_planReady)
   {
      ai_lastAsk = TimeCurrent();
      AI_Ask();
   }
   if(!ai_planReady || ai_waitApprove) return;
   if(!CanTrade()) return;

   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double slPts, tpPts = 0;
   if(ai_dir == 1) { slPts = (ask - ai_sl) / pt; if(ai_tp > 0) tpPts = (ai_tp - ask) / pt; }
   else            { slPts = (ai_sl - bid) / pt; if(ai_tp > 0) tpPts = (bid - ai_tp) / pt; }
   if(slPts <= 0) { ai_planReady = false; return; }
   if(OpenTrade(ai_dir == 1, slPts, tpPts))
      TG_Send("AI Mole entered " + (ai_dir == 1 ? "BUY " : "SELL ") + _Symbol);
   ai_planReady = false;
}

//+------------------------------------------------------------------+
//| Localhost feed                                                   |
//+------------------------------------------------------------------+
void WriteStatusFeed()
{
   if(!WriteFeed) return;
   int h = FileOpen("mole_status_" + _Symbol + ".json", FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ);
   if(h == INVALID_HANDLE) return;
   string s = "{";
   s += "\"time\":\"" + TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS) + "\",";
   s += "\"symbol\":\"" + _Symbol + "\",";
   s += "\"strategy\":\"" + StratName(g_strategy) + "\",";
   s += "\"running\":" + (g_running ? "true" : "false") + ",";
   s += "\"balance\":" + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + ",";
   s += "\"equity\":" + DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2) + ",";
   s += "\"target\":" + DoubleToString(TargetBalance, 2) + ",";
   s += "\"dayStart\":" + DoubleToString(dayStartBalance, 2) + ",";
   s += "\"lot\":" + DoubleToString(g_lot, 2) + ",";
   s += "\"maxTrades\":" + IntegerToString(g_maxTrades) + ",";
   s += "\"aiPlan\":\"" + JsonEsc(ai_planReady ? ai_name : "") + "\",";
   s += "\"aiReason\":\"" + JsonEsc(ai_planReady ? ai_reason : "") + "\",";
   s += "\"positions\":[";
   bool first = true;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      if(!first) s += ",";
      first = false;
      s += "{\"ticket\":" + (string)tk + ",\"symbol\":\"" + PositionGetString(POSITION_SYMBOL) + "\",";
      s += "\"type\":\"" + (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? "BUY" : "SELL") + "\",";
      s += "\"lots\":" + DoubleToString(PositionGetDouble(POSITION_VOLUME), 2) + ",";
      s += "\"open\":" + DoubleToString(PositionGetDouble(POSITION_PRICE_OPEN), _Digits) + ",";
      s += "\"profit\":" + DoubleToString(PositionGetDouble(POSITION_PROFIT), 2) + "}";
   }
   s += "]}";
   FileWriteString(h, s);
   FileClose(h);
}

// an order the localhost page dropped for us: SYMBOL,BUY|SELL,slPrice,tpPrice,entryPrice
void CheckOrderFile()
{
   if(!ReadOrders || !g_running) return;
   if(!FileIsExist("mole_order.txt", FILE_COMMON)) return;
   int h = FileOpen("mole_order.txt", FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h == INVALID_HANDLE) return;
   string line = FileReadString(h);
   FileClose(h);
   string parts[];
   if(StringSplit(line, ',', parts) < 5) { FileDelete("mole_order.txt", FILE_COMMON); return; }
   if(parts[0] != _Symbol) return;              // meant for another chart's robot
   FileDelete("mole_order.txt", FILE_COMMON);
   bool isBuy = (parts[1] == "BUY");
   double sl = StringToDouble(parts[2]), tp = StringToDouble(parts[3]), entry = StringToDouble(parts[4]);
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double price = isBuy ? ask : bid;
   double slPts = isBuy ? (ask - sl) / pt : (sl - bid) / pt;
   double tpPts = (tp > 0) ? (isBuy ? (tp - ask) / pt : (bid - tp) / pt) : 0;
   if(slPts <= 0) { FeedSignal("Page order rejected: stop loss is on the wrong side of the price"); return; }
   // stale guard: if price moved more than half the stop distance since the scan, do not trade
   if(entry > 0 && MathAbs(price - entry) > 0.5 * MathAbs(entry - sl))
   { FeedSignal("Page order rejected: price moved too far since the scan, scan again"); return; }
   if(tpPts < 0) tpPts = 0;
   OpenTrade(isBuy, slPts, tpPts, 0);
}

//+------------------------------------------------------------------+
//| Dashboard                                                        |
//+------------------------------------------------------------------+
void MakeRect(string name, int x, int y, int w, int h, color bg)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrSilver);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

void MakeLabel(string name, string text, int x, int y, color c, int size = 9)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_COLOR, c);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

void MakeButton(string name, string text, int x, int y, int w, int h, color bg, color fg = clrWhite)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
}

// edit boxes only get their text when created, so redraws never overwrite what you are typing
void MakeEdit(string name, string text, int x, int y, int w, int h)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_EDIT, 0, 0, 0);
      ObjectSetString(0, name, OBJPROP_TEXT, text);
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrBlack);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrSilver);
}

void DrawDashboard()
{
   if(!ShowDashboard) return;
   int X = 10, Y = 25, W = 250;
   bool ai = (g_strategy == ST_AI);
   MakeRect(PFX + "bg", X, Y, W, ai ? 494 : 439, C'248,248,252');
   MakeLabel(PFX + "title", "AI MOLE TRADING BOT", X + 10, Y + 8, clrDodgerBlue, 11);

   for(int i = 1; i <= STRAT_COUNT; i++)
   {
      int col = (i - 1) % 2, row = (i - 1) / 2;
      color bg = (g_strategy == (ENUM_STRAT)i) ? clrDodgerBlue : clrGray;
      MakeButton(PFX + "s" + IntegerToString(i), StratName((ENUM_STRAT)i), X + 10 + col * 120, Y + 35 + row * 30, 112, 26, bg);
   }

   int by = Y + 252;
   MakeLabel(PFX + "l_lot",  "Lot (if risk is 0)", X + 10, by,      clrBlack);
   MakeEdit (PFX + "e_lot",  DoubleToString(g_lot, 2), X + 130, by - 4, 100, 22);
   MakeLabel(PFX + "l_risk", "Risk % per trade",   X + 10, by + 30, clrBlack);
   MakeEdit (PFX + "e_risk", DoubleToString(g_riskPct, 1), X + 130, by + 26, 100, 22);
   MakeLabel(PFX + "l_max",  "Max trades",         X + 10, by + 60, clrBlack);
   MakeEdit (PFX + "e_max",  IntegerToString(g_maxTrades), X + 130, by + 56, 100, 22);

   MakeButton(PFX + "start", g_running ? "RUNNING" : "START", X + 10, by + 92, 112, 30, g_running ? clrSeaGreen : clrDodgerBlue);
   MakeButton(PFX + "stop",  g_stopPending ? "CONFIRM STOP" : "STOP", X + 128, by + 92, 112, 30, g_stopPending ? clrRed : clrHotPink);
   MakeButton(PFX + "kill",  "KILL ALL (close everything)", X + 10, by + 128, 230, 24, clrCrimson);

   int statusY = by + 160;
   if(ai)
   {
      MakeButton(PFX + "appr", ai_waitApprove ? "APPROVE AI TRADE" : "No AI trade waiting", X + 10, by + 160, 230, 26, ai_waitApprove ? clrSeaGreen : clrSilver);
      MakeButton(PFX + "rej", "Reject", X + 10, by + 190, 230, 20, clrGray);
      statusY = by + 216;
   }
   else
   {
      ObjectDelete(0, PFX + "appr");
      ObjectDelete(0, PFX + "rej");
   }

   string st = StratName(g_strategy) + " | open " + IntegerToString(CountOpen()) + "/" + IntegerToString(g_maxTrades) +
               " | bal " + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) +
               (TargetBalance > 0 ? " / goal " + DoubleToString(TargetBalance, 0) : "");
   MakeLabel(PFX + "status", st, X + 10, statusY, clrDimGray, 8);
   ChartRedraw();
}

void ReadEdits()
{
   double lot  = StringToDouble(ObjectGetString(0, PFX + "e_lot",  OBJPROP_TEXT));
   double risk = StringToDouble(ObjectGetString(0, PFX + "e_risk", OBJPROP_TEXT));
   int    mx   = (int)StringToInteger(ObjectGetString(0, PFX + "e_max", OBJPROP_TEXT));
   if(lot  > 0)  { g_lot = lot; fixedLotNow = lot; }
   if(risk >= 0) g_riskPct = risk;
   if(mx   > 0)  g_maxTrades = mx;
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(!ShowDashboard) return;
   if(id == CHARTEVENT_OBJECT_ENDEDIT) { ReadEdits(); DrawDashboard(); return; }
   if(id != CHARTEVENT_OBJECT_CLICK) return;

   for(int i = 1; i <= STRAT_COUNT; i++)
      if(sparam == PFX + "s" + IntegerToString(i))
      {
         g_strategy = (ENUM_STRAT)i;
         ai_planReady = false; ai_waitApprove = false;
         lastBarTime = 0;
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
         DrawDashboard();
         return;
      }

   if(sparam == PFX + "start")
   {
      ReadEdits();
      g_running = true; g_stopPending = false;
      FeedSignal("Started: " + StratName(g_strategy));
   }
   else if(sparam == PFX + "stop")
   {
      if(g_stopPending) { g_running = false; g_stopPending = false; FeedSignal("Stopped: no new trades"); }
      else g_stopPending = true;
   }
   else if(sparam == PFX + "appr" && ai_waitApprove)
   {
      ai_waitApprove = false;       // RunAI places the trade on the next tick
   }
   else if(sparam == PFX + "rej")
   {
      ai_planReady = false; ai_waitApprove = false;
   }
   else if(sparam == PFX + "kill")
   {
      KillAll();
      FeedSignal("KILL ALL pressed: every trade closed, robot stopped");
   }
   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   DrawDashboard();
}

//+------------------------------------------------------------------+
//| Events                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   g_strategy  = StartStrategy;
   g_lot       = StartLot; fixedLotNow = StartLot;
   g_maxTrades = MaxTradesDefault;
   g_riskPct   = RiskPercent;
   g_running   = (AutoStart || !ShowDashboard);

   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(30);
   trade.SetTypeFillingBySymbol(_Symbol);

   hMA1  = iMA(_Symbol, PERIOD_M1,  S1_MAPeriod, 0, MODE_EMA, PRICE_CLOSE);
   hMA3f = iMA(_Symbol, PERIOD_M1,  S3_FastMA,   0, MODE_EMA, PRICE_CLOSE);
   hMA3s = iMA(_Symbol, PERIOD_M1,  S3_SlowMA,   0, MODE_EMA, PRICE_CLOSE);
   hRSI3 = iRSI(_Symbol, PERIOD_M1, S3_RSIPeriod, PRICE_CLOSE);
   hMA4f = iMA(_Symbol, PERIOD_M15, S4_FastMA,   0, MODE_EMA, PRICE_CLOSE);
   hMA4s = iMA(_Symbol, PERIOD_M15, S4_SlowMA,   0, MODE_EMA, PRICE_CLOSE);
   hMA4t = iMA(_Symbol, PERIOD_M15, S4_FilterMA, 0, MODE_EMA, PRICE_CLOSE);
   hBB   = iBands(_Symbol, PERIOD_M5, S7_BBPeriod, 0, S7_BBDeviation, PRICE_CLOSE);
   hMACD  = iMACD(_Symbol, PERIOD_M5, 12, 26, 9, PRICE_CLOSE);
   hEMA11 = iMA(_Symbol, PERIOD_M5, S11_TrendMA, 0, MODE_EMA, PRICE_CLOSE);
   hStoch = iStochastic(_Symbol, PERIOD_M5, 5, 3, 3, MODE_SMA, STO_LOWHIGH);
   hATR   = iATR(_Symbol, PERIOD_M15, 14);
   if(hMA1 == INVALID_HANDLE || hMA3f == INVALID_HANDLE || hMA3s == INVALID_HANDLE || hRSI3 == INVALID_HANDLE ||
      hMA4f == INVALID_HANDLE || hMA4s == INVALID_HANDLE || hMA4t == INVALID_HANDLE || hBB == INVALID_HANDLE ||
      hMACD == INVALID_HANDLE || hEMA11 == INVALID_HANDLE || hStoch == INVALID_HANDLE || hATR == INVALID_HANDLE)
      return(INIT_FAILED);

   ResetDay();
   string c0;
   g_lastCtl = ReadControl(c0);           // ignore any old remote command already in the file
   SetChartLook();
   DrawDashboard();
   EventSetTimer(1);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
}

void OnTimer()
{
   TimedExits();          // runs every second even if the market is quiet
   ManageStops();
   CheckControlFile();
   TG_Poll();
   CheckOrderFile();
   WriteStatusFeed();
   DrawDashboard();
}

void OnTick()
{
   TimedExits();
   ManageStops();
   if(!g_running) return;
   switch(g_strategy)
   {
      case ST_SCALPER:  RunScalper();     break;
      case ST_BREAKOUT: RunBreakout();    break;
      case ST_PULLBACK: RunPullback();    break;
      case ST_TREND15:  RunTrend15();     break;
      case ST_SWEEP:    RunSweep();       break;
      case ST_AI:       RunAI();          break;
      case ST_BBREV:    RunBBReversion(); break;
      case ST_ENGULF:   RunEngulfing();   break;
      case ST_INSIDE:   RunInsideBar();   break;
      case ST_ORB:      RunORB();         break;
      case ST_MACD:     RunMACD();        break;
      case ST_STOCH:    RunStochReversal(); break;
      case ST_CHANNEL:  RunChannelBreak(); break;
      case ST_PDAY:     RunPrevDayBreak(); break;
   }
}
// trade journal: one CSV row for every closed trade, read by the localhost page
void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
{
   if(!WriteJournal) return;
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   ulong deal = trans.deal;
   if(!HistoryDealSelect(deal)) return;
   if(HistoryDealGetInteger(deal, DEAL_MAGIC) != MagicNumber) return;
   if(HistoryDealGetInteger(deal, DEAL_ENTRY) != DEAL_ENTRY_OUT) return;
   string sym    = HistoryDealGetString(deal, DEAL_SYMBOL);
   long   dtype  = HistoryDealGetInteger(deal, DEAL_TYPE);
   double vol    = HistoryDealGetDouble(deal, DEAL_VOLUME);
   double profit = HistoryDealGetDouble(deal, DEAL_PROFIT) + HistoryDealGetDouble(deal, DEAL_SWAP) + HistoryDealGetDouble(deal, DEAL_COMMISSION);
   datetime tm   = (datetime)HistoryDealGetInteger(deal, DEAL_TIME);
   long   posId  = HistoryDealGetInteger(deal, DEAL_POSITION_ID);

   string cmt = "";
   if(HistorySelectByPosition(posId))
   {
      for(int i = 0; i < HistoryDealsTotal(); i++)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d != 0 && HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN) { cmt = HistoryDealGetString(d, DEAL_COMMENT); break; }
      }
   }
   string strat = "Other";
   if(IsTagged(cmt, 0)) strat = "Page order";
   for(int k = 1; k <= STRAT_COUNT; k++)
      if(IsTagged(cmt, k)) strat = StratName((ENUM_STRAT)k);
   string side = (dtype == DEAL_TYPE_SELL) ? "BUY" : "SELL";   // the closing deal is the opposite side

   int h = FileOpen("mole_journal.csv", FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) == 0) FileWriteString(h, "time,symbol,strategy,side,lots,profit\r\n");
   FileSeek(h, 0, SEEK_END);
   FileWriteString(h, StringFormat("%s,%s,%s,%s,%.2f,%.2f\r\n", TimeToString(tm, TIME_DATE|TIME_SECONDS), sym, strat, side, vol, profit));
   FileClose(h);
}
//+------------------------------------------------------------------+
