# Trading Algorithms

Automated trading strategies for MetaTrader 5, written in MQL5 by Vlad Andrei Lucian. Each strategy has fixed rules for entries and exits, and risk management built into the code.

| Project | Market | Strategy | Risk rules |
| --- | --- | --- | --- |
| [SMC Reversal EA](smc-reversal-ea/) | Any symbol (M30/M15 zones, M5 entries) | Order block with volume confirmation, change of character, Fibonacci 0.5–0.618 limit entry | 0.4% / 0.4% / 0.2% per trade, 1% daily limit, max 3 trades a day, partial at 1:2, break-even stop |
| [XAUUSD Liquidity Sweep EA](xauusd-liquidity-sweep-ea/) | Gold (XAUUSD) | Reversal after a sweep of the previous day's high or low | 0.25% per trade, 1:2 target, 60-minute cooldown after a loss, optional prop-firm drawdown limits |

Each folder contains the `.mq5` source code and a README that explains the logic, the inputs and how to install it.

## Disclaimer

These projects are for educational and portfolio purposes. Trading involves substantial risk, and past or backtested results do not guarantee future performance.
