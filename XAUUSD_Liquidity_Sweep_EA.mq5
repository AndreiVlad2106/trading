//+------------------------------------------------------------------+
//|                                  XAUUSD_Liquidity_Sweep_EA.mq5   |
//|  Reversal dupa sweep-ul maximului/minimului zilei anterioare     |
//|  Risc fix pe trade, SL dincolo de sweep, TP la R:R fix           |
//+------------------------------------------------------------------+
#property copyright "Vlad Andrei Lucian"
#property version   "1.10"
#include <Trade\Trade.mqh>

// --- PARAMETRI ---
input double BufferUSD = 0.50;          // Buffer SL dincolo de sweep (USD)
input double RiskPct = 0.25;            // Risc pe trade (% din balanta)
input double RR_Ratio = 2.0;            // Raport risc/recompensa
input int CooldownMinutes = 60;         // Pauza dupa un trade pierzator (minute)

// Setari Debug si Filtre Optionale
input bool Use_Volume_Filter = false;   // Pune 'false' pentru a ocoli problema volumului lipsa din 2006
input bool Enable_FTMO_Limits = false;  // Pune 'false' pentru teste masive de +10 ani
input int VolPeriod = 20;               // Perioada medie volum
input ulong MagicNumber = 88888;        // Magic number

input double MaxDailyDD_Pct = 4.5;      // Drawdown zilnic maxim (%)
input double MaxTotalDD_Pct = 9.5;      // Drawdown total maxim (%)

// --- VARIABILE GLOBALE ---
CTrade trade;
double peakEquity = 0;
double startOfDayEquity = 0;
int currentDay = -1;
bool accountBlown = false;
datetime cooldownUntil = 0;
double lastBalance = 0;

int OnInit() {
    trade.SetExpertMagicNumber(MagicNumber);
    return(INIT_SUCCEEDED);
}

void OnTick() {
    if(accountBlown && Enable_FTMO_Limits) return;

    datetime timeArray[];
    if(CopyTime(_Symbol, PERIOD_CURRENT, 0, 1, timeArray) <= 0) return;
    datetime currentBarTime = timeArray[0];

    static datetime lastBar = 0;
    if(currentBarTime == lastBar) return;
    lastBar = currentBarTime;

    double eq = AccountInfoDouble(ACCOUNT_EQUITY);
    double bal = AccountInfoDouble(ACCOUNT_BALANCE);

    if(peakEquity == 0) { peakEquity = bal; lastBalance = bal; }

    if(bal < lastBalance) cooldownUntil = TimeCurrent() + (CooldownMinutes * 60);
    lastBalance = bal;
    if(eq > peakEquity) peakEquity = eq;

    MqlDateTime dt;
    TimeCurrent(dt);
    if(currentDay != dt.day) {
        currentDay = dt.day;
        startOfDayEquity = bal;
    }

    if(Enable_FTMO_Limits) {
        double currentDailyDD = (startOfDayEquity - eq) / startOfDayEquity * 100.0;
        double currentTotalDD = (peakEquity - eq) / peakEquity * 100.0;

        if(currentTotalDD >= MaxTotalDD_Pct) {
            accountBlown = true;
            Print("Contul ar fi fost BLOW. Oprire conform FTMO Rules.");
            return;
        }
        if(currentDailyDD >= MaxDailyDD_Pct) return;
    }

    if(TimeCurrent() < cooldownUntil) return;

    int openOrders = 0;
    for(int i = PositionsTotal() - 1; i >= 0; i--) {
        if(PositionGetSymbol(i) == _Symbol && PositionGetInteger(POSITION_MAGIC) == MagicNumber) openOrders++;
    }
    if(openOrders > 0) return;

    // --- SETUP-URI ---
    double d_high[], d_low[];
    if(CopyHigh(_Symbol, PERIOD_D1, 1, 1, d_high) <= 0) return;
    if(CopyLow(_Symbol, PERIOD_D1, 1, 1, d_low) <= 0) return;
    double pdh = d_high[0];
    double pdl = d_low[0];

    double c_high[], c_low[], c_close[], c_open[];
    long c_vol[];
    if(CopyHigh(_Symbol, PERIOD_CURRENT, 1, 1, c_high) <= 0) return;
    if(CopyLow(_Symbol, PERIOD_CURRENT, 1, 1, c_low) <= 0) return;
    if(CopyClose(_Symbol, PERIOD_CURRENT, 1, 1, c_close) <= 0) return;
    if(CopyOpen(_Symbol, PERIOD_CURRENT, 1, 1, c_open) <= 0) return;

    bool valid_vol = true;
    if(Use_Volume_Filter) {
        if(CopyTickVolume(_Symbol, PERIOD_CURRENT, 1, 1, c_vol) > 0) {
            long vol_array[];
            if(CopyTickVolume(_Symbol, PERIOD_CURRENT, 1, VolPeriod, vol_array) >= VolPeriod) {
                double vol_sum = 0;
                for(int i = 0; i < VolPeriod; i++) vol_sum += (double)vol_array[i];
                double vol_sma = vol_sum / VolPeriod;
                valid_vol = ((double)c_vol[0] > vol_sma);
            }
        }
    }

    double range = c_high[0] - c_low[0];
    double body_long = c_close[0] - c_open[0];
    double body_short = c_open[0] - c_close[0];

    bool valid_long_candle = (body_long > 0) && (range > 0) && ((body_long / range) >= 0.3);
    bool valid_short_candle = (body_short > 0) && (range > 0) && ((body_short / range) >= 0.3);

    bool setup_long = (c_low[0] < pdl && c_close[0] > pdl && valid_long_candle && valid_vol);
    bool setup_short = (c_high[0] > pdh && c_close[0] < pdh && valid_short_candle && valid_vol);

    if(setup_long) {
        // Riscul si TP-ul se calculeaza din pretul real de intrare (ASK), nu din close
        double entry = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
        double sl = NormalizeDouble(c_low[0] - BufferUSD, _Digits);
        if(entry - sl <= 0) return;
        double tp = NormalizeDouble(entry + (entry - sl) * RR_Ratio, _Digits);
        double lots = CalculateLots(entry, sl);
        if(lots <= 0) {
            Print("Lot sub minimul permis pentru riscul setat - semnal LONG ignorat");
            return;
        }

        if(!trade.Buy(lots, _Symbol, entry, sl, tp, "Sweep Long")) {
            Print("Eroare deschidere LONG. Cod: ", GetLastError(), " | Volum/Lotaj incercat: ", lots);
        }
    }
    else if(setup_short) {
        // Riscul si TP-ul se calculeaza din pretul real de intrare (BID), nu din close
        double entry = SymbolInfoDouble(_Symbol, SYMBOL_BID);
        double sl = NormalizeDouble(c_high[0] + BufferUSD, _Digits);
        if(sl - entry <= 0) return;
        double tp = NormalizeDouble(entry - (sl - entry) * RR_Ratio, _Digits);
        double lots = CalculateLots(entry, sl);
        if(lots <= 0) {
            Print("Lot sub minimul permis pentru riscul setat - semnal SHORT ignorat");
            return;
        }

        if(!trade.Sell(lots, _Symbol, entry, sl, tp, "Sweep Short")) {
            Print("Eroare deschidere SHORT. Cod: ", GetLastError(), " | Volum/Lotaj incercat: ", lots);
        }
    }
}

// Lotul pentru riscul setat. Rotunjeste in jos, ca riscul sa nu depaseasca RiskPct.
// Returneaza 0 (trade ignorat) daca lotul iese sub minimul brokerului.
double CalculateLots(double entry_price, double sl_price) {
    double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
    double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
    if(tickValue <= 0 || tickSize <= 0) return 0;

    double riskAmount = AccountInfoDouble(ACCOUNT_BALANCE) * (RiskPct / 100.0);
    double sl_ticks = MathAbs(entry_price - sl_price) / tickSize;
    if(sl_ticks <= 0) return 0;

    double lots = riskAmount / (sl_ticks * tickValue);

    double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
    double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
    double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
    if(stepLot <= 0) return 0;

    lots = MathFloor(lots / stepLot) * stepLot;   // rotunjire in jos -> nu depasim riscul
    if(lots < minLot) return 0;                   // nu marim riscul ca sa ajungem la lotul minim
    if(lots > maxLot) lots = maxLot;

    int lotDigits = (int)MathMax(0, MathCeil(-MathLog10(stepLot)));
    return NormalizeDouble(lots, lotDigits);
}
