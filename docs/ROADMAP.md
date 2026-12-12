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
- [ ] Deploy the API over HTTPS for optional advanced services

## Phase 2 — Technical depth and data reliability
- [x] Expanded backend technical indicators: SMA/EMA, RSI, MACD, Bollinger Bands, ATR, ADX, stochastic, VWAP and OBV
- [x] Candidate candlestick patterns and support/resistance levels
- [x] Multi-timeframe technical-analysis API and dashboard confirmation (15m, 1h, 4h, 1d)
- [x] Binance USDT-pair directory/search API
- [x] Native chart intervals plus 10m/20m aggregation in backend and standalone client
- [ ] Add a dedicated searchable symbol picker to the Flutter dashboard
- [ ] Add chart overlays, volume/indicator panes and candle tooltips
- [ ] Add persistent OHLCV storage, stale-data detection, retries, rate limits and audit logs
- [ ] Add licensed market-data provider for equities, FX and commodities

## Phase 3 — News and fundamentals
- [ ] Integrate a news provider and source attribution
- [ ] Add news deduplication and sentiment with confidence/uncertainty
- [ ] Add crypto, stock, FX and gold-specific fundamental data where providers grant display rights
- [ ] Add device notifications with user-controlled alert settings

## Phase 4 — Forecast research
- [ ] Define separate up/down/sideways labels and return targets for each asset and horizon
- [ ] Build persistent point-in-time data and leakage-safe chronological walk-forward / purged validation
- [ ] Establish no-change, historical-quantile, logistic and tree-based baselines
- [ ] Run feature-group ablations: technical, volume/order book, derivatives, on-chain, news, macro/fundamentals
- [ ] Select stable features with mutual information, RFE, embedded importance and temporal stability checks
- [ ] Calibrate direction probabilities; report Brier score, log loss, ECE and reliability diagrams
- [ ] Forecast P10/P25/P50/P75/P90 return quantiles and calibrate prediction intervals
- [ ] Convert return quantiles into future price levels and threshold probabilities (+1/+2/+5%, -1/-2/-5%)
- [ ] Report accuracy, range coverage, interval width, sample size and cost-aware performance by asset/horizon/regime
- [ ] Keep forecasts hidden when data quality, sample size or calibration is insufficient

## Phase 5 — Paper trading and controlled execution
- [ ] Add a paper-trading ledger and realistic fees/slippage assumptions
- [ ] Evaluate signal performance across different market regimes
- [ ] Consider exchange execution only after security review, explicit opt-in, per-trade limits, a kill switch and restricted API-key permissions
- [ ] Never store exchange secrets in the mobile or desktop client

## Not in the current release
- No live trading.
- No validated AI price forecasts.
- No licensed stock/FX/gold provider configured.
- No news provider or push-notification integration yet.
- Basic public crypto market data and local technical indicators must remain usable without an Ubuntu server.
