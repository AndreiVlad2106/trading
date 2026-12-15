# SMC Reversal Expert Advisor (MQL5)

An automated trading algorithm for MetaTrader 5 that trades reversals using Smart Money Concepts. It looks for higher-timeframe order blocks backed by volume and waits for a confirmed change of character on a lower timeframe. It then enters with a limit order in the 0.5–0.618 Fibonacci retracement zone, under strict risk rules.

## How it works

1. **Order blocks (M30 and M15).** The EA scans the last 150 bars for a displacement candle. Its body must be at least 1.2 × ATR and its tick volume at least 1.3 × the 20-bar average. The last opposite candle before that move becomes the order block. Blocks that a later candle has closed through are discarded.
2. **Volume heatmap.** A volume profile is built from the last 300 bars on M30, split into 60 price levels. The top 20% of levels by volume are marked as high-volume nodes (HVN). An order block only counts if it overlaps an HVN.
3. **Sweep into the zone (M5).** The lowest low (for buys) or highest high (for sells) of the last 30 bars must sit inside a valid order block.
4. **Change of character (CHoCH).** The last M5 candle must close its body beyond the most recent swing high or low. It must be the first break of that swing. The candle body must be at least 60% of its range, and its volume at least 1.2 × average.
5. **Entry.** The EA measures the impulse from the sweep extreme to the CHoCH. It places a limit order at the 0.618 retracement, provided a fair value gap overlaps the 0.5–0.618 zone. The stop loss goes beyond the extreme plus 0.2 × ATR, and the take-profit sits at 1:3.
6. **Trade management.** At 1:2 the EA closes 50% of the position and moves the stop to break-even. Unfilled limit orders expire after 12 M5 bars, or when price reaches the take-profit without filling them.

## Risk management

| Rule | Default |
| --- | --- |
| Risk per trade (1st / 2nd / 3rd of the day) | 0.4% / 0.4% / 0.2% of the day's starting balance |
| Maximum daily risk | 1% |
| Maximum trades per day | 3 |
| Daily stop | no new trades after a closed loss of 1% |
| Position sizing | lots rounded down, so risk is never exceeded; trade skipped if below minimum lot |
| One position or order per symbol | yes |
| Each order block used once | yes |
| Session and spread filters | 08:00–20:00 server time, max spread 30 points |

## Main inputs

| Group | Input | Default |
| --- | --- | --- |
| Timeframes | Zone TFs / Entry TF | M30, M15 / M5 |
| Order blocks | Lookback, displacement ATR ×, volume × | 150, 1.2, 1.3 |
| Heatmap | Bars, price levels, HVN percentile | 300, 60, 0.80 |
| CHoCH | Swing strength, min body ratio, volume × | 3, 0.60, 1.2 |
| Entry | Fibonacci zone, entry level, require FVG | 0.5–0.618, 0.618, true |
| Exits | Take-profit R, partial at R, partial % | 3.0, 2.0, 50% |

## Installation

1. Copy `SMC_Reversal_CHoCH_EA.mq5` to `MQL5/Experts/` in your MetaTrader 5 data folder.
2. Compile it in MetaEditor (F7).
3. Attach it to an M5 chart and enable algorithmic trading.


## Disclaimer

This project is for educational and portfolio purposes. Trading involves substantial risk, and past or backtested results do not guarantee future performance.
