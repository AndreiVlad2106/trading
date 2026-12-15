# XAUUSD Liquidity Sweep Expert Advisor (MQL5)

An automated gold (XAUUSD) trading algorithm for MetaTrader 5. It trades reversals after price sweeps the previous day's high or low and closes back inside the range. The idea is that the sweep takes out resting stop orders and then fails.

## How it works

Checked once per new bar on the chart's timeframe:

1. **Previous day's levels.** The EA reads the previous day's high (PDH) and low (PDL).
2. **Long setup.** The last closed candle trades below PDL, closes back above it, and is bullish. Its body must be at least 30% of its range.
3. **Short setup.** The mirror case: the candle trades above PDH, closes back below it, and is bearish with the same body filter.
4. **Optional volume filter.** When enabled, the candle's tick volume must be above its 20-bar average. It is off by default because older gold data often has no usable volume.
5. **Entry and exits.** The EA enters at market. The stop loss goes $0.50 beyond the sweep's extreme, and the take-profit sits at 2R from the actual entry price.

## Risk management

| Rule | Default |
| --- | --- |
| Risk per trade | 0.25% of balance |
| Reward-to-risk | 1:2 |
| Position sizing | lots rounded down, so risk is never exceeded; trade skipped if below the minimum lot |
| Open positions | one at a time per symbol |
| Cooldown after a losing trade | 60 minutes |
| Prop-firm limits (optional) | stop for the day at 4.5% daily drawdown, stop completely at 9.5% total drawdown |

The prop-firm limits are off by default, so that the EA can be backtested over many years without stopping. Turn them on to simulate a funded-account challenge.

## Inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `BufferUSD` | 0.50 | Stop-loss buffer beyond the sweep, in USD |
| `RiskPct` | 0.25 | Risk per trade, % of balance |
| `RR_Ratio` | 2.0 | Take-profit as a multiple of risk |
| `CooldownMinutes` | 60 | Pause after a losing trade |
| `Use_Volume_Filter` | false | Require above-average tick volume |
| `VolPeriod` | 20 | Bars in the volume average |
| `Enable_FTMO_Limits` | false | Apply daily and total drawdown limits |
| `MaxDailyDD_Pct` | 4.5 | Daily drawdown limit, % |
| `MaxTotalDD_Pct` | 9.5 | Total drawdown limit, % |
| `MagicNumber` | 88888 | Identifies this EA's trades |

## Installation

1. Copy `XAUUSD_Liquidity_Sweep_EA.mq5` to `MQL5/Experts/` in your MetaTrader 5 data folder (File → Open Data Folder).
2. Compile it in MetaEditor (F7).
3. Attach it to an XAUUSD chart and enable algorithmic trading.

## Disclaimer

This project is for educational and portfolio purposes. Trading involves substantial risk, and past or backtested results do not guarantee future performance.
