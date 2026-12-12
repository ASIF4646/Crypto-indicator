# MarketPilot AI — Market Intelligence & Prediction Specification

**Repository:** ASIF4646/Crypto-indicator  
**Implementation branch:** development  
**Target clients:** Windows desktop and Android  
**Primary refresh cadence:** 60 seconds  
**Deployment constraint:** The application must remain usable directly on Windows and Android without depending on an Ubuntu server. A backend may be used optionally for protected provider credentials, longer-term storage, news aggregation and private cross-device sync.

## 1. Product goal

Turn MarketPilot AI from a basic live-price dashboard into a transparent market-intelligence terminal. It must combine price/volume data, technical analysis, candlestick/price-action analysis, multi-timeframe context, news sentiment and asset-specific fundamentals. It must provide probability-based forecasts only after those forecasts pass out-of-sample validation and calibration.

The app is a research and decision-support tool. Live order execution is out of scope for this milestone.

## 2. Supported markets

### 2.1 Cryptocurrency
- Binance spot market data as the initial exchange source.
- BTCUSDT and ETHUSDT are the first default instruments.
- Add searchable, active USDT trading pairs rather than hard-coding only two symbols.
- Display last price, 24-hour change, high/low, quote volume, spread where available, and source timestamp.
- Future derivatives context may include funding rate, open interest, liquidations and long/short ratios, clearly labelled as derivatives data.

### 2.2 Stocks and indices
- Support US equities and major indices first, then other exchanges when a licensed provider is configured.
- Show exchange, currency, session state, last trade time and whether the quote is real-time or delayed.
- Fundamental fields: revenue, earnings/EPS, margins, P/E, debt, cash flow, dividends, earnings dates and corporate actions where the data provider licenses them.

### 2.3 Forex
- Support major and selected minor currency pairs.
- Show bid/ask, spread, session state, daily range and quote timestamp.
- Fundamental context must include central-bank rate decisions, inflation, employment, GDP and scheduled high-impact economic releases.

### 2.4 Gold and commodities
- Initial instrument: XAU/USD spot or a clearly identified gold benchmark.
- Show source, quote currency, unit (troy ounce), bid/ask, daily range and session status.
- Fundamental context: real yields, US dollar strength, central-bank policy, inflation, central-bank purchases and major geopolitical risk.
- Do not mix spot, futures and retail bullion prices as if they were the same instrument.

## 3. Market data and freshness

- Refresh live dashboard data every 60 seconds, subject to provider limits.
- Every data object must include provider/source, fetched-at timestamp, market timestamp when supplied, and freshness state.
- Detect stale, missing, delayed and inconsistent data. Never silently carry an old quote forward as if it were live.
- Store OHLCV history locally for analysis and backtesting. Optional encrypted sync can be added without making a server mandatory for basic local use.
- Keep the latest still-forming candle for chart display, but use completed candles for pattern confirmation and historical training labels.
- Respect exchange trading sessions and time zones for stocks, FX and commodities.

## 4. Charting requirements

- Interactive OHLC candlestick chart with volume bars.
- Crosshair/tooltip with timestamp, open, high, low, close and volume.
- Zoom, pan, reset view, symbol search and interval selection.
- Overlay support: EMA 20/50/100/200, SMA 20/50 and Bollinger Bands.
- Separate indicator panes: volume, RSI, MACD, stochastic and optionally ATR.
- Mark detected support/resistance zones and candidate candlestick patterns on the chart.
- Requested intervals/horizons: 1m, 5m, 10m, 15m, 20m, 30m, 1h, 2h, 4h, 6h, 12h, 1d, 3d, 1w and 1M. Where an exchange does not provide a native interval (for example 10m or 20m), aggregate completed lower-timeframe candles and verify OHLCV aggregation.

## 5. Technical and price-action analysis

Calculate and explain, where sufficient history exists:
- Trend: EMA/SMA alignment, slope and price location relative to averages.
- Momentum: RSI, MACD line/signal/histogram and stochastic %K/%D.
- Volatility: ATR, ATR percentage and Bollinger Band width.
- Volume: relative volume, rolling VWAP and OBV.
- Market structure: swing highs/lows, support/resistance and breakout/retest candidates.
- Candlestick candidates: doji, hammer, shooting star, bullish/bearish engulfing and inside bar. Patterns must be described as candidates, not certainty; require trend/context confirmation.
- Multi-timeframe agreement: at minimum 15m, 1h, 4h and 1d for crypto. Show disagreements rather than hiding them.

A technical confluence score is not a probability. Do not label a rule-based score as AI accuracy or forecast confidence.

## 6. News intelligence

- Integrate a provider with clear source attribution, article URL, published time and retrieval time.
- Deduplicate syndicated/repeated headlines.
- Classify each item as positive, negative, neutral or uncertain for the selected asset.
- Show the reason/evidence behind sentiment, confidence/uncertainty, source reliability and freshness.
- Separate direct asset news from broad macro news.
- Add user-controlled notifications for high-impact events, major asset-specific news, and significant sentiment shifts.
- Do not generate an alert from an unverified rumour as if it were confirmed news.

A news model may summarize and classify headlines, but it must not independently invent a price target or probability.

## 7. Fundamental and macro analysis

Fundamentals must be asset-class aware; a single generic checklist is not sufficient.

- Crypto: market cap, circulating/maximum supply where available, token unlocks, network activity, fees, exchange flows, ETF flows where relevant, funding/open interest and ecosystem/security events.
- Stocks: revenue/earnings growth, EPS, margins, valuation, balance sheet, cash flow, dividends, guidance and earnings calendar.
- Forex: interest-rate differentials, inflation, GDP, labour data, central-bank decisions and economic calendar surprises.
- Gold: real yields, USD/DXY, inflation expectations, central-bank purchases, ETF flows and geopolitical risk.

Every field must identify the provider, timestamp, reporting period and whether it is preliminary, delayed or unavailable. Missing data must be shown as unavailable, not guessed.

## 8. Prediction engine

### 8.1 Horizons
The requested horizons are 10m, 15m, 20m, 1h, 2h, 1d, 3d, 1–7 days, monthly and yearly. Short, medium and long horizons must have separate targets and separately trained/evaluated models. Monthly/yearly predictions must remain disabled until enough clean history exists for a meaningful test.

### 8.2 Output contract
For each asset and horizon, the prediction panel should show:
- Up, down and sideways probabilities (summing to 100%).
- Expected upside and downside as ranges, not guaranteed point values.
- Forecast horizon, generated-at time and data freshness.
- Model version and training/backtest window.
- Independent model reliability/coverage and sample size.
- Main supporting factors, conflicting factors and invalidation conditions.
- A clear no-reliable-forecast state when evidence is weak or data is stale.

If the UI displays only up/down, explain whether those probabilities are conditional on a directional move. Do not force probabilities to 70/30 or any other preferred split.

### 8.3 Model design
- Establish a simple, transparent baseline before adding complex ML.
- Candidate features: lagged returns, volatility, volume/relative volume, trend/momentum indicators, candle structure, multi-timeframe features, sentiment and asset-specific fundamentals.
- Compare at least a calibrated logistic baseline with a tree-based model; use sequence models only if they improve genuinely out-of-sample results.
- Keep news/fundamental features timestamped and prevent look-ahead leakage.
- Use chronological walk-forward validation; never random-shuffle time-series samples.
- Include trading fees, spread and slippage in any strategy simulation.
- Evaluate across bull, bear, sideways and high-volatility regimes.

### 8.4 Accuracy and calibration
Track per asset and per horizon:
- Directional accuracy and balanced accuracy.
- Precision, recall and confusion matrix for up/down/sideways.
- Brier score, log loss and calibration/reliability curves.
- Coverage: how often the model is confident enough to issue a forecast.
- Return-range error and baseline comparison.
- Number of evaluated predictions and date range.

A forecast labelled 70% up should be correct approximately 70% of the time across a sufficiently large set of comparable, calibrated forecasts. A high confidence number is not proof of high accuracy. Never raise the displayed percentage just to make the interface look more decisive.

### 8.5 Release gate
Enable a forecast for an asset/horizon only when:
1. Data coverage and freshness meet the documented requirement.
2. No leakage is detected in the training/backtest pipeline.
3. Walk-forward results beat the chosen baseline after realistic costs.
4. Probability calibration is acceptable on a holdout period.
5. Sample size and confidence intervals are displayed.
6. Monitoring detects drift and can automatically disable unreliable forecasts.

## 9. User experience and notifications

- Windows and Android installable builds.
- Search/select asset and market category.
- One-minute market refresh with a visible last-updated timestamp.
- News and price alerts with per-asset controls, quiet hours and frequency limits.
- Dashboard sections: Market Overview, Chart, Technical Analysis, Multi-Timeframe, News, Fundamentals, Prediction Desk, Backtest/Accuracy and Settings.
- Responsive layout for phone and desktop.
- Show unavailable integrations explicitly; do not render empty sections as if analysis succeeded.

## 10. Security and privacy

- Never embed provider API keys or exchange secrets in Flutter source, APK or Windows binaries.
- Keep optional provider credentials in environment variables on a trusted backend.
- Basic public crypto quotes and local calculations must continue to work without a hosted backend.
- Private history sync, if enabled, must use authenticated encrypted transport and per-user access controls.
- No exchange trading keys are needed because live trading is not in scope.

## 11. Current repository audit (2026-12-13)

The development branch currently contains:
- Flutter Windows/Android client foundation and a custom OHLC candlestick painter.
- Direct Binance BTC/ETH ticker and candle requests.
- One-minute client refresh.
- Local and backend technical calculations: EMA/SMA, RSI, MACD, Bollinger Bands, ATR, stochastic, VWAP, OBV, relative volume, candlestick candidates and support/resistance. The backend additionally calculates ADX.
- Multi-timeframe analysis across 15m, 1h, 4h and 1d, with a dashboard confirmation card.
- Binance USDT-pair directory/search API and native interval support plus 10m/20m aggregation.
- Prediction endpoint deliberately returns not_enabled_pending_validation, but now defines the current spot reference, return-quantile, projected-price and threshold-probability response fields.
- Pure return-quantile-to-price projection utility and unit tests are present; they do not create a forecast without a trained model.
- News endpoint returns provider_not_configured.

Not yet implemented in the current client/API:
- A dedicated Flutter symbol-search picker (the backend search endpoint exists).
- Advanced chart overlays, separate indicator panes and detailed crosshair/tooltips.
- News provider, deduplication, sentiment and device push notifications. The dashboard currently labels these integrations as pending.
- Asset-class-specific fundamentals and licensed stock/FX/gold market data.
- Persistent historical feature store, walk-forward backtests, calibrated prediction models and accuracy dashboard.
- News provider, deduplication, sentiment and device push notifications.
- Asset-class-specific fundamentals and licensed stock/FX/gold market data.
- Persistent historical feature store, walk-forward backtests, calibrated prediction models and accuracy dashboard.

## 12. Delivery phases and acceptance criteria

**Phase A — Technical depth:** expanded indicators, candlestick candidates, support/resistance, multi-timeframe endpoint, tests and clear non-probability technical score.

**Phase B — Data and charting:** symbol search, requested intervals (including safe aggregation), chart overlays/panes, local history and stale-data handling.

**Phase C — News and fundamentals:** provider adapters, source attribution, sentiment, asset-class fundamentals and opt-in alerts. Stock/FX/gold coverage depends on an appropriate data provider and licensing.

**Phase D — Prediction research:** target definitions, feature store, chronological walk-forward backtest, calibrated probabilities, return ranges and accuracy dashboard. No forecast is shown before the release gate passes.

**Phase E — Packaging and reliability:** Windows/Android CI, offline/error states, local-first operation, security review and private optional sync.

Acceptance requires that displayed prices show source/time, analysis shows the evidence behind its bias, prediction percentages are empirically calibrated, and all Windows/Android builds pass automated checks.


## 13. Research-backed accuracy and return-forecast requirements

See [FORECASTING_ACCURACY_RESEARCH.md](FORECASTING_ACCURACY_RESEARCH.md) for the research review, feature families, model candidates, validation protocol and source list.

The prediction output must separate:
- Direction probabilities: P(up), P(down), P(sideways).
- Calibrated return quantiles: P10, P25, P50, P75 and P90.
- Price projections derived from the current verified price and each return quantile.
- Threshold probabilities such as the chance of exceeding +1%, +2%, +5% or falling below -1%, -2%, -5%, only when supported by the calibrated return distribution.

For current price P0 and return quantile r_q, calculate projected price as P0 * (1 + r_q). For example, a $50 reference price and a +2% return quantile imply $51.00 at that quantile. The percentage is a forecast return, not the probability of that return.

Do not promise a fixed improvement in accuracy. Establish a baseline and run feature-group ablation experiments. A proposed 2–5 percentage-point balanced-accuracy improvement is an experiment threshold only, not a promised result. Keep forecasts disabled until the untouched chronological test, probability calibration, interval coverage and cost-aware evaluation pass.
