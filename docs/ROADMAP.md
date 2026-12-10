# Product roadmap

## Phase 1 — Working market-data terminal
- [x] Flutter Windows/Android client foundation
- [x] FastAPI backend foundation
- [x] Binance BTC/ETH 24-hour tickers
- [x] Candlestick history for supported intervals
- [x] EMA, RSI and MACD calculations
- [x] 60-second client refresh
- [x] CI workflows for Windows and Android builds
- [ ] Run Flutter builds and resolve platform-specific issues on CI
- [ ] Deploy the API over HTTPS for independent Android use

## Phase 2 — Data reliability and history
- Add persistent OHLCV storage (PostgreSQL/TimescaleDB).
- Add provider health, stale-data detection, retries, rate limits and audit logs.
- Add licensed market-data provider for equities, FX and commodities.
- Add exchange calendars, timezone handling and symbol metadata.

## Phase 3 — News and fundamentals
- Integrate a licensed news provider and source attribution.
- Add news deduplication and sentiment with confidence/uncertainty.
- Add fundamentals only where the provider grants rights to display the data.
- Add device notifications with user-controlled alert settings.

## Phase 4 — Forecast research
- Define horizons from 1 minute to 1 week and define targets precisely.
- Build leakage-safe features and walk-forward backtests.
- Calibrate probabilities and report Brier score, precision/recall, coverage and error bands.
- Show expected upside/downside as calibrated ranges, never guaranteed values.
- Keep forecasts hidden when data quality or confidence is insufficient.

## Phase 5 — Paper trading and controlled execution
- Add a paper-trading ledger and realistic fees/slippage assumptions.
- Evaluate signal performance across different market regimes.
- Consider exchange execution only after security review, explicit opt-in, per-trade limits, a kill switch and restricted API-key permissions.
- Never store exchange secrets in the mobile or desktop client.

## Not in the current release
- No live trading.
- No validated AI price forecasts.
- No global stock-market coverage yet.
- No news provider or push-notification integration yet.
