//+------------------------------------------------------------------+
//|                                     SMC_Reversal_CHoCH_EA.mq5    |
//|  Strategie reversal: Order Block (M30/M15) + Volume/Heatmap      |
//|  -> CHoCH cu inchidere de BODY pe M5 -> intrare limit Fib 0.5-0.618|
//|  Risc: 0.4% / 0.4% / 0.2%  (max 1% pe zi, max 3 trade-uri)       |
//|  TP: partial 50% la 1:2, restul la 1:3, SL la BE dupa partial    |
//+------------------------------------------------------------------+
#property copyright "Vlad Andrei Lucian"
#property version   "1.00"
#property description "OB + Volume Profile (heatmap proxy) + CHoCH body close + Fib 0.5-0.618 entry"

#include <Trade/Trade.mqh>
CTrade trade;

//==================================================================
// INPUTURI
//==================================================================
input group "=== Timeframe-uri ==="
input ENUM_TIMEFRAMES InpZoneTF1      = PERIOD_M30;  // TF zone #1 (OB + heatmap)
input ENUM_TIMEFRAMES InpZoneTF2      = PERIOD_M15;  // TF zone #2 (OB)
input ENUM_TIMEFRAMES InpEntryTF      = PERIOD_M5;   // TF executie (CHoCH + Fib)

input group "=== Management risc ==="
input double InpRisk1          = 0.4;   // Risc trade #1 (% cont)
input double InpRisk2          = 0.4;   // Risc trade #2 (% cont)
input double InpRisk3          = 0.2;   // Risc trade #3 (% cont)
input double InpMaxDailyRisk   = 1.0;   // Risc maxim pe zi (% cont)
input int    InpMaxTradesDay   = 3;     // Numar maxim trade-uri / zi
input double InpTP_RR          = 3.0;   // TP final (R multiplu)
input bool   InpUsePartial     = true;  // Inchidere partiala
input double InpPartialRR      = 2.0;   // Partial la R
input double InpPartialPct     = 50.0;  // % volum inchis la partial
input bool   InpMoveBE         = true;  // Muta SL la BE dupa partial

input group "=== Order Blocks (TF mare) ==="
input int    InpOBLookback     = 150;   // Bare scanate pentru OB
input double InpDispATRMult    = 1.2;   // Body lumanare de displacement >= ATR * x
input double InpOBVolMult      = 1.3;   // Volum displacement >= medie * x
input int    InpVolAvgPeriod   = 20;    // Perioada medie volum
input int    InpATRPeriod      = 14;    // Perioada ATR
input int    InpMaxZones       = 40;    // Numar maxim zone active
input double InpZoneTolATR     = 0.3;   // Toleranta atingere zona (ATR M5)

input group "=== Heatmap (Volume Profile proxy) ==="
input bool   InpUseHeatmap     = true;  // Cere confluenta OB cu nod de volum mare (HVN)
input int    InpVPBars         = 300;   // Bare pe TF zone #1 pentru profil
input int    InpVPBuckets      = 60;    // Numar niveluri de pret
input double InpHVNPercentile  = 0.80;  // Prag HVN (0.80 = top 20% niveluri)

input group "=== Structura / CHoCH (TF executie) ==="
input int    InpSwingLen       = 3;     // Puternicie pivot (bare stanga/dreapta)
input int    InpStructLookback = 60;    // Bare pentru structura
input int    InpZoneTouchBars  = 30;    // Extremul (sweep-ul) in ultimele X bare
input double InpMinBodyRatio   = 0.60;  // Body/range minim lumanare CHoCH
input double InpChochCloseBuf  = 0.05;  // Inchidere peste/sub swing cu min. ATR * x
input double InpChochVolMult   = 1.2;   // Volum CHoCH >= medie * x

input group "=== Intrare Fibonacci ==="
input double InpFibMin         = 0.50;  // Limita zona Fib
input double InpFibMax         = 0.618; // Limita zona Fib
input double InpFibEntry       = 0.618; // Nivel pentru ordinul limit
input bool   InpRequireFVG     = true;  // Cere FVG (gap) in zona 0.5-0.618
input double InpSLBufferATR    = 0.20;  // Buffer SL dincolo de extrem (ATR M5)
input int    InpPendingExpiry  = 12;    // Expirare limit (bare TF executie)

input group "=== Filtre ==="
input bool   InpUseSession     = true;  // Filtru sesiune (ora server)
input int    InpStartHour      = 8;     // Ora start
input int    InpEndHour        = 20;    // Ora stop
input int    InpMaxSpreadPts   = 30;    // Spread maxim (puncte, 0 = off)

input group "=== Diverse ==="
input long   InpMagic          = 260527; // Magic number
input bool   InpDrawZones      = true;   // Deseneaza zonele pe grafic

//==================================================================
// STRUCTURI / GLOBALE
//==================================================================
struct SZone
  {
   double            top;
   double            bottom;
   bool              bullish;
   datetime          time;
   ENUM_TIMEFRAMES   tf;
   bool              hvn;
  };

SZone    g_zones[];
double   g_hvnLow[];
double   g_hvnHigh[];
datetime g_usedZones[];
int      hAtrZ1 = INVALID_HANDLE, hAtrZ2 = INVALID_HANDLE, hAtrE = INVALID_HANDLE;
datetime g_lastBar = 0;
double   g_dayStartBalance = 0;
string   PFX = "SMCR_";

//==================================================================
// INIT / DEINIT
//==================================================================
int OnInit()
  {
   if(InpZoneTouchBars >= InpStructLookback)
     {
      Print("Eroare: InpZoneTouchBars trebuie sa fie < InpStructLookback");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpFibMin >= InpFibMax || InpFibEntry < InpFibMin || InpFibEntry > InpFibMax)
     {
      Print("Eroare: verifica nivelurile Fibonacci");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(PeriodSeconds(InpZoneTF1) <= PeriodSeconds(InpEntryTF) || PeriodSeconds(InpZoneTF2) <= PeriodSeconds(InpEntryTF))
      Print("Atentie: TF-urile de zona ar trebui sa fie mai mari decat TF-ul de executie");

   hAtrZ1 = iATR(_Symbol, InpZoneTF1, InpATRPeriod);
   hAtrZ2 = iATR(_Symbol, InpZoneTF2, InpATRPeriod);
   hAtrE  = iATR(_Symbol, InpEntryTF, InpATRPeriod);
   if(hAtrZ1 == INVALID_HANDLE || hAtrZ2 == INVALID_HANDLE || hAtrE == INVALID_HANDLE)
     {
      Print("Eroare creare ATR");
      return(INIT_FAILED);
     }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(10);
   trade.SetTypeFillingBySymbol(_Symbol);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   if(hAtrZ1 != INVALID_HANDLE) IndicatorRelease(hAtrZ1);
   if(hAtrZ2 != INVALID_HANDLE) IndicatorRelease(hAtrZ2);
   if(hAtrE  != INVALID_HANDLE) IndicatorRelease(hAtrE);
   ObjectsDeleteAll(0, PFX);
   Comment("");
  }

//==================================================================
// ON TICK
//==================================================================
void OnTick()
  {
   ManagePositions();
   ManagePendings();

   datetime t = iTime(_Symbol, InpEntryTF, 0);
   if(t == 0 || t == g_lastBar)
      return;
   g_lastBar = t;

   UpdateZones();
   g_dayStartBalance = DayStartBalance();
   ShowInfo();

   if(!CanTrade())
      return;

   CheckSignal(true);
   if(!HasExposure())
      CheckSignal(false);
  }

//==================================================================
// UTILITARE
//==================================================================
double NP(double p)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts <= 0) ts = _Point;
   return NormalizeDouble(MathRound(p / ts) * ts, _Digits);
  }

datetime DayStart()
  {
   MqlDateTime s;
   TimeToStruct(TimeCurrent(), s);
   s.hour = 0; s.min = 0; s.sec = 0;
   return StructToTime(s);
  }

// Balanta la inceputul zilei = balanta curenta - P/L inchis azi (tot contul)
double DayStartBalance()
  {
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double pl = 0;
   if(HistorySelect(DayStart(), TimeCurrent() + 60))
     {
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
        {
         ulong d = HistoryDealGetTicket(i);
         long type = HistoryDealGetInteger(d, DEAL_TYPE);
         if(type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL) continue;
         pl += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP)
               + HistoryDealGetDouble(d, DEAL_COMMISSION) + HistoryDealGetDouble(d, DEAL_FEE);
        }
     }
   return bal - pl;
  }

// P/L inchis azi doar pentru acest EA (magic)
double TodayPL()
  {
   double pl = 0;
   if(HistorySelect(DayStart(), TimeCurrent() + 60))
     {
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
        {
         ulong d = HistoryDealGetTicket(i);
         if(HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
         pl += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP)
               + HistoryDealGetDouble(d, DEAL_COMMISSION) + HistoryDealGetDouble(d, DEAL_FEE);
        }
     }
   return pl;
  }

// Trade-uri azi = pozitii deschise azi (unice) + ordine pending active (magic, toate simbolurile)
int TradesToday()
  {
   long ids[];
   int m = 0;
   if(HistorySelect(DayStart(), TimeCurrent() + 60))
     {
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
        {
         ulong d = HistoryDealGetTicket(i);
         if(HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
         if(HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN) continue;
         long pid = HistoryDealGetInteger(d, DEAL_POSITION_ID);
         bool found = false;
         for(int j = 0; j < m; j++) if(ids[j] == pid) { found = true; break; }
         if(!found) { ArrayResize(ids, m + 1); ids[m++] = pid; }
        }
     }
   int cnt = m;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong o = OrderGetTicket(i);
      if(o == 0) continue;
      if(OrderGetInteger(ORDER_MAGIC) == InpMagic) cnt++;
     }
   return cnt;
  }

// Riscul pentru urmatorul trade conform programului 0.4 / 0.4 / 0.2, plafonat la 1%/zi
double NextRiskPct()
  {
   int cnt = TradesToday();
   if(cnt >= InpMaxTradesDay) return 0;
   double sched[3];
   sched[0] = InpRisk1; sched[1] = InpRisk2; sched[2] = InpRisk3;
   double used = 0;
   for(int i = 0; i < cnt && i < 3; i++) used += sched[i];
   double next = (cnt < 3) ? sched[cnt] : 0;
   if(used + next > InpMaxDailyRisk + 1e-9) next = InpMaxDailyRisk - used;
   return (next > 0) ? next : 0;
  }

bool HasExposure()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) == InpMagic && PositionGetString(POSITION_SYMBOL) == _Symbol) return true;
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong o = OrderGetTicket(i);
      if(o == 0) continue;
      if(OrderGetInteger(ORDER_MAGIC) == InpMagic && OrderGetString(ORDER_SYMBOL) == _Symbol) return true;
     }
   return false;
  }

bool CanTrade()
  {
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;

   if(InpUseSession)
     {
      MqlDateTime s;
      TimeToStruct(TimeCurrent(), s);
      if(s.hour < InpStartHour || s.hour >= InpEndHour) return false;
     }
   if(InpMaxSpreadPts > 0 && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpreadPts) return false;
   if(HasExposure()) return false;

   // Stop zilnic: daca pierderea inchisa azi atinge 1% -> gata pe azi
   if(TodayPL() <= -g_dayStartBalance * InpMaxDailyRisk / 100.0) return false;

   return (NextRiskPct() > 0);
  }

double CalcLots(bool bull, double entry, double sl, double riskMoney)
  {
   double pl = 0;
   if(!OrderCalcProfit(bull ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, 1.0, entry, sl, pl) || pl >= 0)
     {
      double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      if(ts <= 0 || tv <= 0) return 0;
      pl = -MathAbs(entry - sl) / ts * tv;
     }
   double lossPerLot = MathAbs(pl);
   if(lossPerLot <= 0) return 0;

   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lots = riskMoney / lossPerLot;
   lots = MathFloor(lots / step) * step;          // rotunjire in jos -> nu depasim riscul
   if(lots < mn) return 0;                         // nu marim riscul ca sa ajungem la lotul minim
   lots = MathMin(lots, mx);
   int vd = (int)MathMax(0, MathCeil(-MathLog10(step)));
   return NormalizeDouble(lots, vd);
  }

bool ZoneUsed(datetime t)
  {
   for(int i = 0; i < ArraySize(g_usedZones); i++) if(g_usedZones[i] == t) return true;
   return false;
  }

void MarkZoneUsed(datetime t)
  {
   int n = ArraySize(g_usedZones);
   ArrayResize(g_usedZones, n + 1);
   g_usedZones[n] = t;
  }

//==================================================================
// ZONE: ORDER BLOCKS + HEATMAP (VOLUME PROFILE)
//==================================================================
void AddZone(double top, double bot, bool bull, datetime t, ENUM_TIMEFRAMES tf)
  {
   int n = ArraySize(g_zones);
   if(n >= InpMaxZones) return;
   ArrayResize(g_zones, n + 1);
   g_zones[n].top = top;
   g_zones[n].bottom = bot;
   g_zones[n].bullish = bull;
   g_zones[n].time = t;
   g_zones[n].tf = tf;
   g_zones[n].hvn = false;
  }

bool IsBroken(const MqlRates &r[], int from, double level, bool bull)
  {
   for(int k = from; k >= 1; k--)
     {
      if(bull && r[k].close < level) return true;   // inchidere sub OB bullish = invalidat
      if(!bull && r[k].close > level) return true;  // inchidere peste OB bearish = invalidat
     }
   return false;
  }

void ScanOB(ENUM_TIMEFRAMES tf, int hAtr)
  {
   int need = InpOBLookback + InpVolAvgPeriod + 5;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, tf, 0, need, r);
   if(n < need) return;
   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(hAtr, 0, 0, need, atr) < need) return;

   for(int d = 1; d <= InpOBLookback; d++)
     {
      int ob = d + 1;
      if(d + InpVolAvgPeriod >= n) break;

      double avgVol = 0;
      for(int k = d + 1; k <= d + InpVolAvgPeriod; k++) avgVol += (double)r[k].tick_volume;
      avgVol /= InpVolAvgPeriod;

      double body = MathAbs(r[d].close - r[d].open);
      if(body < atr[d] * InpDispATRMult) continue;                  // displacement real
      if((double)r[d].tick_volume < avgVol * InpOBVolMult) continue; // volum institutional

      // OB bullish: ultima lumanare bearish inainte de impuls bullish care inchide peste ea
      if(r[d].close > r[d].open && r[ob].close < r[ob].open && r[d].close > r[ob].high)
        {
         if(!IsBroken(r, d - 1, r[ob].low, true))
            AddZone(r[ob].high, r[ob].low, true, r[ob].time, tf);
        }
      // OB bearish: ultima lumanare bullish inainte de impuls bearish care inchide sub ea
      else if(r[d].close < r[d].open && r[ob].close > r[ob].open && r[d].close < r[ob].low)
        {
         if(!IsBroken(r, d - 1, r[ob].high, false))
            AddZone(r[ob].high, r[ob].low, false, r[ob].time, tf);
        }
     }
  }

// "Heatmap" aproximat prin Volume Profile pe tick volume -> noduri de volum mare (HVN)
void BuildHeatmap()
  {
   ArrayResize(g_hvnLow, 0);
   ArrayResize(g_hvnHigh, 0);
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, InpZoneTF1, 1, InpVPBars, r);
   if(n < 50) return;

   double hi = r[0].high, lo = r[0].low;
   for(int i = 1; i < n; i++) { hi = MathMax(hi, r[i].high); lo = MathMin(lo, r[i].low); }
   if(hi <= lo) return;

   double step = (hi - lo) / InpVPBuckets;
   double vol[];
   ArrayResize(vol, InpVPBuckets);
   ArrayInitialize(vol, 0);

   for(int i = 0; i < n; i++)
     {
      int b1 = (int)MathFloor((r[i].low - lo) / step);
      int b2 = (int)MathFloor((r[i].high - lo) / step);
      b1 = MathMax(0, MathMin(InpVPBuckets - 1, b1));
      b2 = MathMax(0, MathMin(InpVPBuckets - 1, b2));
      double share = (double)r[i].tick_volume / (b2 - b1 + 1);
      for(int b = b1; b <= b2; b++) vol[b] += share;
     }

   double sorted[];
   ArrayCopy(sorted, vol);
   ArraySort(sorted);
   int idx = (int)MathFloor(InpHVNPercentile * (InpVPBuckets - 1));
   double thr = sorted[idx];

   for(int b = 0; b < InpVPBuckets; b++)
     {
      if(vol[b] < thr) continue;
      int k = ArraySize(g_hvnLow);
      ArrayResize(g_hvnLow, k + 1);
      ArrayResize(g_hvnHigh, k + 1);
      g_hvnLow[k]  = lo + b * step;
      g_hvnHigh[k] = lo + (b + 1) * step;
     }
  }

bool ZoneHasHVN(const SZone &z)
  {
   for(int i = 0; i < ArraySize(g_hvnLow); i++)
      if(g_hvnLow[i] <= z.top && g_hvnHigh[i] >= z.bottom) return true;
   return false;
  }

void UpdateZones()
  {
   ArrayResize(g_zones, 0);
   if(InpUseHeatmap) BuildHeatmap();
   ScanOB(InpZoneTF1, hAtrZ1);
   ScanOB(InpZoneTF2, hAtrZ2);
   for(int i = 0; i < ArraySize(g_zones); i++)
      g_zones[i].hvn = InpUseHeatmap ? ZoneHasHVN(g_zones[i]) : true;
   if(InpDrawZones) DrawZones();
  }

int FindZone(double price, bool bull, double tol)
  {
   for(int i = 0; i < ArraySize(g_zones); i++)
     {
      if(g_zones[i].bullish != bull) continue;
      if(InpUseHeatmap && !g_zones[i].hvn) continue;
      if(price <= g_zones[i].top + tol && price >= g_zones[i].bottom - tol) return i;
     }
   return -1;
  }

//==================================================================
// SEMNAL: SWEEP IN ZONA -> CHoCH (BODY CLOSE) -> LIMIT FIB 0.5-0.618
//==================================================================
bool IsPivotHigh(const MqlRates &r[], int j, int L)
  {
   for(int k = 1; k <= L; k++)
      if(!(r[j].high > r[j - k].high && r[j].high >= r[j + k].high)) return false;
   return true;
  }

bool IsPivotLow(const MqlRates &r[], int j, int L)
  {
   for(int k = 1; k <= L; k++)
      if(!(r[j].low < r[j - k].low && r[j].low <= r[j + k].low)) return false;
   return true;
  }

// Fair Value Gap in impuls care se suprapune cu zona Fib [zLo, zHi]
bool FVGInZone(const MqlRates &r[], int ext, bool bull, double zLo, double zHi)
  {
   for(int k = 2; k < ext; k++)
     {
      double gLo, gHi;
      if(bull)
        {
         if(!(r[k + 1].high < r[k - 1].low)) continue;
         gLo = r[k + 1].high; gHi = r[k - 1].low;
        }
      else
        {
         if(!(r[k + 1].low > r[k - 1].high)) continue;
         gLo = r[k - 1].high; gHi = r[k + 1].low;
        }
      if(gLo <= zHi && gHi >= zLo) return true;
     }
   return false;
  }

void CheckSignal(bool bull)
  {
   int L = InpSwingLen;
   int need = MathMax(InpStructLookback, InpVolAvgPeriod) + L + 5;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, InpEntryTF, 0, need, r);
   if(n < need) return;
   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(hAtrE, 0, 0, 5, atr) < 5) return;
   double a = atr[1];
   if(a <= 0) return;

   //--- 1) Extremul (sweep-ul / punctul de reversal) in ultimele X bare, inainte de bara CHoCH
   int ext = -1;
   double extP = bull ? DBL_MAX : -DBL_MAX;
   for(int i = 2; i <= InpZoneTouchBars; i++)
     {
      if(bull && r[i].low < extP)   { extP = r[i].low;  ext = i; }
      if(!bull && r[i].high > extP) { extP = r[i].high; ext = i; }
     }
   if(ext < 0) return;
   if(bull && r[1].low < extP) return;
   if(!bull && r[1].high > extP) return;

   //--- 2) Extremul trebuie sa fie intr-un OB (cu confluenta heatmap)
   int z = FindZone(extP, bull, a * InpZoneTolATR);
   if(z < 0) return;
   if(ZoneUsed(g_zones[z].time)) return;

   //--- 3) Ultimul swing (lower high pentru buy / higher low pentru sell) dinaintea extremului
   double swing = 0;
   int swIdx = -1;
   for(int j = ext + 1; j <= InpStructLookback; j++)
     {
      if(j + L >= n) break;
      if(j - L < 1) continue;
      if(bull && IsPivotHigh(r, j, L))  { swing = r[j].high; swIdx = j; break; }
      if(!bull && IsPivotLow(r, j, L))  { swing = r[j].low;  swIdx = j; break; }
     }
   if(swIdx < 0) return;

   //--- 4) CHoCH pe bara 1: INCHIDERE de body dincolo de swing (nu wick), prima rupere
   double body = MathAbs(r[1].close - r[1].open);
   double rng  = r[1].high - r[1].low;
   if(rng <= 0) return;
   if(bull)
     {
      if(!(r[1].close > r[1].open)) return;
      if(r[1].close - swing < a * InpChochCloseBuf) return;
      for(int k = 2; k < ext; k++) if(r[k].close > swing) return; // a fost deja rupt
     }
   else
     {
      if(!(r[1].close < r[1].open)) return;
      if(swing - r[1].close < a * InpChochCloseBuf) return;
      for(int k = 2; k < ext; k++) if(r[k].close < swing) return;
     }
   if(body / rng < InpMinBodyRatio) return; // lumanare cu body clar, fara wick-uri dominante

   double av = 0;
   for(int k = 2; k <= InpVolAvgPeriod + 1; k++) av += (double)r[k].tick_volume;
   av /= InpVolAvgPeriod;
   if((double)r[1].tick_volume < av * InpChochVolMult) return; // CHoCH confirmat de volum

   //--- 5) Impulsul si zona Fibonacci 0.5 - 0.618
   double H, Lw;
   if(bull)
     {
      Lw = extP; H = -DBL_MAX;
      for(int k = 1; k < ext; k++) H = MathMax(H, r[k].high);
     }
   else
     {
      H = extP; Lw = DBL_MAX;
      for(int k = 1; k < ext; k++) Lw = MathMin(Lw, r[k].low);
     }
   double R = H - Lw;
   if(R <= 0) return;

   double fLo, fHi, entry;
   if(bull)
     {
      fLo = H - InpFibMax * R;
      fHi = H - InpFibMin * R;
      entry = H - InpFibEntry * R;
     }
   else
     {
      fLo = Lw + InpFibMin * R;
      fHi = Lw + InpFibMax * R;
      entry = Lw + InpFibEntry * R;
     }

   if(InpRequireFVG && !FVGInZone(r, ext, bull, fLo, fHi)) return;

   //--- 6) SL / TP
   double sl   = bull ? Lw - a * InpSLBufferATR : H + a * InpSLBufferATR;
   entry = NP(entry);
   sl    = NP(sl);
   double dist = MathAbs(entry - sl);
   if(dist <= 0) return;
   double tp = NP(bull ? entry + dist * InpTP_RR : entry - dist * InpTP_RR);

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double stopLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(bull && entry >= ask - stopLvl) return;   // pretul e deja in/sub zona -> fara chase
   if(!bull && entry <= bid + stopLvl) return;
   if(dist <= stopLvl) return;

   //--- 7) Sizing
   double riskPct = NextRiskPct();
   if(riskPct <= 0) return;
   double riskMoney = g_dayStartBalance * riskPct / 100.0;
   double lots = CalcLots(bull, entry, sl, riskMoney);
   if(lots <= 0)
     {
      PrintFormat("Lot prea mic pentru riscul %.2f%% (SL %.1f puncte) - semnal ignorat", riskPct, dist / _Point);
      return;
     }

   bool ok;
   if(bull) ok = trade.BuyLimit(lots, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "SMC CHoCH BUY");
   else     ok = trade.SellLimit(lots, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "SMC CHoCH SELL");

   if(ok)
     {
      MarkZoneUsed(g_zones[z].time);
      PrintFormat("%s LIMIT %.2f lots @ %s | SL %s | TP %s | risc %.2f%% | OB %s %s",
                  bull ? "BUY" : "SELL", lots, DoubleToString(entry, _Digits), DoubleToString(sl, _Digits),
                  DoubleToString(tp, _Digits), riskPct, EnumToString(g_zones[z].tf),
                  TimeToString(g_zones[z].time));
     }
   else
      PrintFormat("Eroare plasare ordin: %d %s", trade.ResultRetcode(), trade.ResultRetcodeDescription());
  }

//==================================================================
// MANAGEMENT POZITII / ORDINE
//==================================================================
void ManagePositions()
  {
   if(!InpUsePartial && !InpMoveBE) return;
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   int vd = (int)MathMax(0, MathCeil(-MathLog10(step)));

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;

      string gv = PFX + "P" + (string)PositionGetInteger(POSITION_IDENTIFIER);
      if(GlobalVariableCheck(gv)) continue;

      bool   buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double tp  = PositionGetDouble(POSITION_TP);
      double vol = PositionGetDouble(POSITION_VOLUME);
      if(tp == 0) continue;

      double dist = MathAbs(tp - op) / InpTP_RR;      // 1R reconstruit din TP
      double trig = buy ? op + dist * InpPartialRR : op - dist * InpPartialRR;
      double px   = buy ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      bool hit = buy ? (px >= trig) : (px <= trig);
      if(!hit) continue;

      if(InpUsePartial)
        {
         double cv = MathFloor(vol * InpPartialPct / 100.0 / step) * step;
         cv = NormalizeDouble(cv, vd);
         if(cv >= mn && vol - cv >= mn - 1e-9)
            trade.PositionClosePartial(tk, cv);
        }
      if(InpMoveBE && PositionSelectByTicket(tk))
         trade.PositionModify(tk, NP(op), tp);

      GlobalVariableSet(gv, 1);
     }
  }

void ManagePendings()
  {
   int life = InpPendingExpiry * PeriodSeconds(InpEntryTF);
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong o = OrderGetTicket(i);
      if(o == 0) continue;
      if(OrderGetInteger(ORDER_MAGIC) != InpMagic || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;

      long   type  = OrderGetInteger(ORDER_TYPE);
      double tp    = OrderGetDouble(ORDER_TP);
      datetime setup = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
      bool kill = (TimeCurrent() - setup > life);

      // Pretul a ajuns la TP fara sa umple ordinul -> setup consumat
      if(type == ORDER_TYPE_BUY_LIMIT  && SymbolInfoDouble(_Symbol, SYMBOL_BID) >= tp) kill = true;
      if(type == ORDER_TYPE_SELL_LIMIT && SymbolInfoDouble(_Symbol, SYMBOL_ASK) <= tp) kill = true;

      if(kill) trade.OrderDelete(o);
     }
  }

//==================================================================
// VIZUAL
//==================================================================
void DrawZones()
  {
   ObjectsDeleteAll(0, PFX + "Z");
   datetime t2 = TimeCurrent() + PeriodSeconds(InpZoneTF1) * 10;
   for(int i = 0; i < ArraySize(g_zones); i++)
     {
      string name = PFX + "Z" + (string)i;
      if(!ObjectCreate(0, name, OBJ_RECTANGLE, 0, g_zones[i].time, g_zones[i].top, t2, g_zones[i].bottom)) continue;
      color c;
      if(g_zones[i].bullish) c = g_zones[i].hvn ? clrSeaGreen : clrDarkSlateGray;
      else                   c = g_zones[i].hvn ? clrFireBrick : clrDimGray;
      ObjectSetInteger(0, name, OBJPROP_COLOR, c);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetString(0, name, OBJPROP_TOOLTIP,
                      (g_zones[i].bullish ? "Bull OB " : "Bear OB ") + EnumToString(g_zones[i].tf) +
                      (g_zones[i].hvn ? " + HVN" : ""));
     }
  }

void ShowInfo()
  {
   int cnt = TradesToday();
   Comment(StringFormat("SMC Reversal EA\nBalanta start zi: %.2f\nTrade-uri azi: %d / %d\nUrmatorul risc: %.2f%%\nP/L inchis azi (EA): %.2f\nZone active: %d",
                        g_dayStartBalance, cnt, InpMaxTradesDay, NextRiskPct(), TodayPL(), ArraySize(g_zones)));
  }
//+------------------------------------------------------------------+
