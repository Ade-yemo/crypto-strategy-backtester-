# Crypto Strategy Backtester

A MATLAB desktop application (App Designer-style `uifigure` GUI) that pulls historical
price/volume data from the [CoinGecko API](https://www.coingecko.com/en/api), backtests
seven rule-based trading strategies against it, picks the best-performing one by win rate,
and generates a live trade signal (entry, take-profit, stop-loss, risk/reward, and
projected P&L) for the chosen coin.

## Features

- **GUI input** for coin (name/ID/symbol), time interval (e.g. `1h`, `1d`), leverage
  (preset or manual), and capital.
- **Fuzzy coin lookup** against the full CoinGecko coin list (exact match on id/symbol/name,
  falling back to partial/contains matching).
- **Automatic data fetch** of historical prices and volumes via
  `GET /coins/{id}/market_chart`, cached coin list refreshed every 12 hours.
- **Seven backtested strategies**, each returning a binary buy signal per bar:
  | Strategy | Logic |
  |---|---|
  | `MACD_RSI` | MACD line above signal line, RSI > 50 |
  | `MACD_RSI_VMC` | MACD_RSI + rising volatility momentum |
  | `SMA_RSI` | Price above 50-period SMA, RSI > 50 |
  | `SMA_RSI_VMC` | SMA_RSI + rising volatility momentum |
  | `Bollinger_Stochastic` | Price above upper Bollinger band, Stochastic < 20 |
  | `Bollinger_Stochastic_VMC` | Bollinger_Stochastic + rising volatility momentum |
  | `VMC` | Rising volatility momentum only |
- **Backtest engine** simulates each strategy with a 2% stop-loss / 3% take-profit and
  reports win rate over all completed trades.
- **Best-strategy selection** by highest win rate, then generates a live BUY/SELL/HOLD
  signal using ATR-based entry, TP, and SL levels.
- **Position sizing output**: risk/reward ratio and estimated USD profit/loss scaled by
  leverage and capital.

## Technical Indicators Implemented

- SMA (20 & 50 period)
- EMA (12 & 26 period) → MACD line + signal line (9-period EMA of MACD)
- RSI (14-period, Wilder-style average gain/loss via moving mean)
- ATR (14-period, mean absolute bar-to-bar price change — proxy ATR since only close
  prices are available from CoinGecko, not full OHLC)
- Bollinger Bands (20-period, ±2 std dev)
- Stochastic Oscillator (14-period %K)
- Custom "VMC" (Volatility Momentum Change) — flags bars where rolling std dev of price
  is increasing

## Requirements

- MATLAB R2019b or later (uses `uifigure`, `uidropdown`, `uieditfield` — App Designer
  components)
- No additional toolboxes required beyond base MATLAB (`movmean`, `movstd`, `webread`,
  `weboptions` are all base/MATLAB-Online compatible)
- Internet access to `api.coingecko.com`

## Usage

1. Open `crypto_strategy_backtester.m` in MATLAB.
2. Run the file — this launches the GUI (function name: `final_form_with_gui`).
3. Fill in:
   - **Coin ID or Name** — e.g. `bitcoin`, `BTC`, or `ethereum`
   - **Time Interval** — e.g. `1h` or `1d` (hours or days of lookback, also sets
     CoinGecko's `interval` granularity: hourly or daily)
   - **Leverage** — pick a preset (5–30x) or select `Manual` to type a custom value
   - **Capital (USD)** — amount used to scale the projected profit/loss
4. Click **Run Backtest**. Results (best strategy, win rate, trade action, entry/TP/SL,
   risk/reward, and estimated profit/loss) appear in a popup alert.

## Project Structure

```
crypto-strategy-backtester/
├── crypto_strategy_backtester.m   # Main GUI + backtesting engine (single-file app)
├── README.md
├── LICENSE
└── .gitignore
```

## Known Limitations / Notes

- ATR is approximated from close-price differences only, since CoinGecko's
  `market_chart` endpoint does not return OHLC (open/high/low/close) data — only price
  and volume points.
- The backtest loop assumes one open position at a time and does not account for
  slippage or the `feeRate`/`stopLossPct`/`takeProfitPct` variables defined but unused
  in the outer `runBacktest` scope (the actual backtest uses its own local 2%/3%
  defaults inside `backtestStrategy`).
- CoinGecko's public API has rate limits; frequent re-runs in a short window may return
  `429` errors.
- This tool is for educational/research purposes — it is **not financial advice**, and
  past win rate on historical data does not guarantee future performance.

## License

MIT — see [LICENSE](LICENSE).
