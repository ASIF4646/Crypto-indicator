# MarketPilot AI — Market Analysis and Forecast Research Report

**Report date:** 13 December 2026  
**Repository:** ASIF4646/Crypto-indicator  
**Current development branch:** feature/offline-ai-history  
**Current app build:** 0.4.1 preview  
**Purpose:** Record the current forecasting implementation, explain the probability and accuracy metrics, identify why the current estimates are weak, and define the complete research and engineering plan for technical, candlestick, derivatives, on-chain, macro, news and fundamental analysis.

> This is a research and engineering report, not a promise of future returns. A displayed probability must come from a tested model; it must never be manually raised to make the interface look more confident.

## 1. Executive summary

MarketPilot AI already contains a substantial local-first Flutter application and an on-device forecasting research engine. The repository is not empty: the forecast engine, dashboard, crypto news feed, global markets page, market-data proxy, news proxy and tests are implemented.

The important limitation is that these components are not yet one integrated predictive model:

- The current forecast classifier is a calibrated logistic-regression model using OHLCV-derived technical features.
- The current crypto news score is a keyword-counting headline summary. It is displayed as a separate market-confluence indicator; it is not an input to the forecast classifier.
- The global-market page can request stock fundamentals through Twelve Data, but these stock fundamentals are not connected to the BTCUSDT forecast model.
- Crypto derivatives, ETF flows, on-chain flows, macro data and full-article news analysis are not yet historical, aligned training features for the forecast engine.
- The current app has a candlestick chart and a technical-indicator panel. The forecast engine and the chart should be made more visibly connected through multi-timeframe evidence and an explainable analysis report.

The correct next step is not to force predictions to 70/30. It is to improve the target definition, data quality, time-series validation, probability calibration and breadth of genuinely available evidence. A model should be allowed to say 48/52 or “no reliable edge” when the evidence is weak.

## 2. Project scope and forecast horizons

The project scope is a Windows 10/11 and Android installable market-intelligence application. The current agreed architecture is local-first: BTC/ETH market data, indicators, forecasts and local history operate on the user's devices without depending on the user's Ubuntu/NetSpeed server. Optional authenticated Supabase services are used only for configured provider gateways and encrypted private history sync.

The forecast horizon catalogue currently contains:

| Horizon | Candle interval | Forward bars |
|---|---:|---:|
| 10 minutes | 1 minute | 10 |
| 15 minutes | 1 minute | 15 |
| 20 minutes | 1 minute | 20 |
| 1 hour | 5 minutes | 12 |
| 2 hours | 5 minutes | 24 |
| 4 hours | 15 minutes | 16 |
| 6 hours | 1 hour | 6 |
| 12 hours | 1 hour | 12 |
| 1 day | 1 hour | 24 |
| 2 days | 1 hour | 48 |
| 3 days | 1 hour | 72 |
| 4 days | 1 hour | 96 |
| 6 days | 1 hour | 144 |
| 7 days | 1 hour | 168 |
| 1 month | 1 day | 30 |
| 3 months | 1 day | 90 |
| 6 months | 1 day | 180 |
| 1 year | 1 day | 365 |

The dashboard refreshes market data about every 60 seconds. Forecast calculations are throttled to at most once every five minutes and reuse cached history. The current history limits are 12,000 one-minute candles, 12,000 five-minute candles, 24,000 fifteen-minute candles, 12,000 hourly candles and 3,500 daily candles. Binance klines are fetched in pages of up to 1,000 rows. Still-forming candles are excluded from model training and prediction.

## 3. What the current code actually does

### 3.1 Current forecast engine

The implementation is in frontend/lib/services/forecast_engine.dart (approximately 927 lines in the current branch). It is a Dart on-device research model, not a hosted AI service and not a large language model.

For each horizon it:

1. Receives OHLCV candles for the selected interval.
2. Calculates RSI and EMA series.
3. Discards the initial 1,000 candles as warm-up.
4. Builds labelled historical examples using the close price at the forecast origin and the close price after the requested forward horizon.
5. Splits examples chronologically into training, validation and held-out test partitions.
6. Purges examples close to partition boundaries so a forward label does not cross into the next partition.
7. Trains a compact nine-feature logistic model and an expanded eighteen-feature logistic model.
8. Uses validation data to choose between those two candidates.
9. Fits Platt probability calibration on validation data.
10. Evaluates the selected model on non-overlapping held-out test windows.
11. Calculates the current up probability and complementary down probability.
12. Fits a separate linear regression for the expected percentage move.

The current chronological partition is approximately 70% training, 15% validation and 15% test after warm-up and horizon purging. Training and validation samples are capped at 1,600 rows each.

### 3.2 Current eighteen technical features

The expanded model uses these eighteen OHLCV-derived features:

1. One-bar percentage return.
2. Five-bar percentage return.
3. Twenty-bar percentage return.
4. RSI-14, centered and scaled.
5. Percentage distance from EMA-20.
6. Percentage distance from EMA-50.
7. Percentage distance from EMA-200.
8. Relative volume versus the preceding twenty-bar average.
9. Twenty-bar return volatility.
10. MACD percentage distance, based on EMA-12 and EMA-26.
11. Candle body percentage.
12. High-low candle range percentage.
13. Close location within the candle range.
14. Upper-wick percentage.
15. Lower-wick percentage.
16. ATR-14 percentage.
17. Bollinger z-score over twenty closes.
18. Twenty-bar VWAP deviation.

The compact model uses a selected subset of nine features. The code compares compact and expanded candidates on validation data and prefers the compact candidate unless the expanded candidate improves validation Brier score by a measurable margin.

### 3.3 Current training target

The current binary label is:

- UP (label 1): future close is greater than the close at the forecast origin.
- DOWN (label 0): future close is equal to or below the reference close.

This target treats even a tiny positive or negative move as a directional outcome. It does not currently include a neutral/sideways class or a volatility-adjusted minimum move threshold. That can make short-horizon labels noisy: a very small move caused by ordinary market fluctuation is treated as a full directional success or failure.

### 3.4 Current probability calculation

The logistic model computes a weighted sum of standardized features (a logit). A sigmoid function converts that logit to a raw probability. A Platt calibrator, fitted on validation data, adjusts the raw probability to better match observed historical frequencies.

The current display is:

- UP probability = calibrated probability.
- DOWN probability = 1 − calibrated UP probability.

These two values sum to 100%. They describe the model's estimated probability of the binary target, not the model's historical accuracy and not the percentage price move.

The expected move percentage is calculated separately by a linear regression model. It is not the same thing as the UP/DOWN probability.

### 3.5 Current reliability gate

The code only labels a forecast a “validated research candidate” when all of these conditions pass:

- Validation history is sufficient for calibration.
- There are at least 10 non-overlapping held-out test windows.
- The model's Brier score improves by at least 5% over the training-only constant-probability baseline.
- The lower bound of the 95% paired-loss confidence interval is positive.

If the gate does not pass, the estimate may remain visible but must be labelled unvalidated. If training history itself is insufficient, the app must not invent a probability.

This gate is intentional. It protects the user from seeing an untested estimate as a validated trading signal.

## 4. Probability is not accuracy

These metrics must always be displayed separately.

| Metric | Meaning |
|---|---|
| UP probability | Estimated probability that the future close is above the current reference close |
| DOWN probability | Estimated probability that the future close is not above the reference close |
| Expected move | Separate estimate of the size and direction of the percentage move |
| Test accuracy | Share of held-out test outcomes whose direction was classified correctly at the 50% decision threshold |
| Baseline accuracy | Accuracy of a simple probability based on the training-set UP frequency |
| Brier score | Mean squared error of predicted probabilities; lower is better |
| Baseline Brier score | Brier score for the simple training-frequency baseline |
| Brier improvement | Percentage improvement or deterioration versus that baseline |
| Independent test windows | Count of non-overlapping test observations |

For the screenshot previously reviewed, the four-hour result showed UP 44.4%, DOWN 55.6%, test accuracy 52.5%, Brier score 0.25, baseline Brier score 0.25 and baseline improvement −0.9%. This is weak evidence. It does not establish a profitable edge and should not be treated as a dependable short signal.

A probability close to 50/50 is not automatically a bug. It can correctly indicate that the available features do not distinguish the two outcomes. The model must not be modified to manufacture 70/30 probabilities. Extreme probabilities should appear only when strong, validated evidence supports them.

## 5. Current dashboard analysis already present

### 5.1 Candlestick chart and market data

The Binance crypto dashboard already fetches spot tickers and OHLCV candles. Supported chart intervals include 1m, 5m, 15m, 30m, 1h, 4h, 1d, 1w and 1M. The dashboard chart includes candlesticks and a volume histogram. The chart's selected interval is separate from the intervals used by the forecast engine.

### 5.2 Current technical dashboard

The current technical analysis calculates:

- RSI-14.
- EMA-20, EMA-50 and EMA-200.
- MACD line, signal and histogram.
- Relative volume and volume trend.
- ATR-14 and ATR percentage.
- Bollinger upper/lower bands and position.
- Range VWAP.
- Recent fifty-candle support and resistance.
- A simple trend label based on price and EMA ordering.

The forecast engine uses its own eighteen-feature calculation. The technical dashboard summary and the model feature pipeline should be made consistent and shown together, with interval and timestamp labels.

### 5.3 Current crypto news score

frontend/lib/services/market_sentiment.dart counts positive and negative keywords in the headline, summary and description. It returns a positive, negative or mixed headline-bias label.

The dashboard's market-confluence score combines a small number of technical conditions with this keyword score. It is an explanatory heuristic only. It is not the forecast classifier and it does not alter the UP/DOWN probabilities.

The current news implementation does not perform full-article language understanding, reliable negation handling, source-quality weighting, asset relevance scoring, duplicate-story clustering or time-decay weighting.

### 5.4 Current global-market fundamentals

frontend/lib/global_markets_page.dart provides a multi-asset search and chart view. For supported stocks it can request company profile, statistics, income statement, balance sheet, cash flow, earnings and dividends through Twelve Data.

These stock fundamental endpoints are not the same as Bitcoin fundamentals. The BTCUSDT forecast model does not currently receive stock-style financial statements or crypto on-chain fundamentals as input features.

## 6. Why the current accuracy is limited

The current model has several structural limitations:

1. **Binary target noise:** tiny moves are labelled UP or DOWN even when the move is not economically meaningful after spread, fees and slippage.
2. **One model family:** the forecast uses logistic regression, not a tested ensemble of different model families.
3. **Single chronological split:** one 70/15/15 split can overstate or understate performance depending on the market regime captured by that particular period.
4. **Correlated validation examples:** overlapping forward outcomes in calibration data can make the effective sample count smaller than the raw row count.
5. **One-timeframe feature context:** the current model's features are calculated from the candle interval assigned to each horizon. It does not yet have a timestamp-aligned multi-timeframe feature matrix.
6. **No historical derivatives inputs:** funding, open interest, long/short positioning, basis, taker buy/sell flow and liquidation clusters are not currently part of training.
7. **No historical on-chain inputs:** exchange netflows, whale flows, miner activity and network valuation metrics are not part of training.
8. **No historical ETF flow inputs:** ETF creations/redemptions are not aligned with forecast timestamps in the model.
9. **News is separate:** headline keyword counts are not historical training features.
10. **No macro feature history:** policy rates, inflation surprises, yields, dollar strength and equity-risk indicators are not aligned to each training observation.
11. **No full regime study:** performance has not yet been demonstrated across bull, bear, sideways, high-volatility and low-volatility regimes.
12. **No verified live paper-trading record:** the app has not established a real-time net-of-cost trading edge.

Adding more indicators alone will not solve these issues. Too many correlated features can increase overfitting.

## 7. Recommended next-generation forecast design

### 7.1 Change the target to UP / SIDEWAYS / DOWN

The next model version should test a three-class target:

- UP: forward return exceeds a positive volatility- and cost-adjusted threshold.
- SIDEWAYS: forward return stays within the neutral band.
- DOWN: forward return falls below the negative threshold.

The threshold must be selected using training/validation data and should account for the horizon's realised volatility and realistic round-trip trading costs. It must not be tuned on the final test partition.

The app should display all three unconditional probabilities. If a two-way UP/DOWN view is also offered, it must be clearly labelled as the conditional directional split excluding SIDEWAYS. This prevents a 50/50 direction split from hiding the fact that the model expects little movement.

### 7.2 Multi-timeframe technical evidence

Create timestamp-aligned technical context from the appropriate short, medium and long intervals. Candidate inputs:

- 1m/5m/15m short-term momentum and volume.
- 1h/4h swing trend, EMA alignment, RSI, MACD and volatility.
- 1d/1w market structure, long-term trend and major support/resistance.
- ADX or another trend-strength measure.
- OBV and volume delta where the source supports them.
- Confirmed candle patterns: engulfing, hammer, shooting star, doji, morning/evening star and inside-bar breakouts.
- Swing highs/lows, break of structure, range boundaries and retest status.
- ATR-normalized distance to support/resistance and invalidation levels.

Every feature must use only information available at the forecast timestamp. No future candle may leak into a historical feature.

### 7.3 Crypto derivatives and liquidity

Where a reliable, licensed provider is configured, add timestamped historical inputs for:

- Funding rate and funding-rate change.
- Open interest and open-interest change.
- Perpetual basis and spot/perpetual premium.
- Long/short account and top-trader ratios.
- Taker buy/sell volume and CVD.
- Liquidation totals and liquidation clusters.
- Order-book depth/imbalance and large-order activity.
- Spot volume versus futures volume.

These are useful for identifying crowded positioning, short squeezes, long squeezes and weak spot confirmation. They must not be inferred from a headline or from price alone.

### 7.4 Bitcoin-specific fundamental and on-chain context

For Bitcoin, “fundamentals” should mean network, supply, holder, flow and adoption evidence rather than P/E or EPS.

Candidate inputs include:

- Spot Bitcoin ETF daily and weekly net flows.
- Exchange BTC net inflows/outflows.
- Whale deposits and withdrawals, with internal wallet transfers filtered where possible.
- Miner reserves, miner-to-exchange flows and hash-rate trend.
- Active addresses, transaction counts, fees and settlement activity.
- SOPR, MVRV, NUPL and realised-cap metrics where licensed and correctly defined.
- Stablecoin supply and exchange liquidity.
- Long-term holder / short-term holder supply and realised-price context.

For other crypto assets, use asset-specific network metrics such as active users, transaction fees, TVL, token unlock schedules, circulating supply changes and protocol revenue. Do not apply Bitcoin-only metrics to every token.

### 7.5 Macro and cross-market context

Where timestamped history is available, consider:

- Federal Reserve policy rate and rate expectations.
- CPI/PCE and labour-market surprises.
- US Treasury yields and real yields.
- US Dollar Index.
- VIX and major equity indices, especially Nasdaq/S&P 500.
- Liquidity and credit-stress measures.
- Calendar flags for major scheduled macro releases.

The model must know when a macro value was actually published. It must not use revised historical data that was unavailable at the original prediction time.

### 7.6 News analysis

Upgrade the current keyword counter to a structured news pipeline:

1. Fetch headlines and summaries from configured, licensed providers.
2. Deduplicate stories and cluster reports about the same event.
3. Identify the affected asset, company, protocol or macro instrument.
4. Classify event type: regulation, ETF flow, security exploit, adoption, exchange listing, court decision, macro policy, earnings, token unlock or other.
5. Score positive, negative, mixed and uncertain sentiment.
6. Weight by source quality, asset relevance, recency and event severity.
7. Apply a time-decay function so old headlines do not dominate a current forecast.
8. Store the source, published time, fetched time and model version for audit.
9. Use historical news features in training only after the historical timestamps are aligned and survivorship/look-ahead bias is checked.

A news score should be an input only when the same type of historical news data exists for the training and test periods. A live-only score must remain a separate explanatory signal.

### 7.7 Model architecture and probability calibration

Research a small, explainable ensemble rather than relying on one logistic classifier. Candidate challengers:

- Regularized logistic regression as a transparent baseline.
- A tree-based gradient-boosting model for nonlinear interactions.
- A regime classifier or regime-specific models.
- A volatility/return model separate from direction.

Select or weight models using validation-only data. Calibrate each horizon separately. Candidate calibration methods include Platt scaling and isotonic regression, but the method must be selected using a proper validation procedure.

The final model must provide:

- UP, SIDEWAYS and DOWN probability.
- Expected return and volatility range.
- A confidence/reliability label separate from directional probability.
- Evidence breakdown by technical, derivatives, on-chain, macro and news categories.
- Missing/stale data warnings.
- A clear “no reliable edge” state when evidence is insufficient.

Do not equate a 70% UP probability with 70% historical accuracy. The calibration chart must show whether events predicted near 70% actually occurred near 70% over a sufficiently large independent sample.

## 8. Required backtesting and acceptance criteria

Use rolling walk-forward evaluation across multiple market regimes. Each fold must train only on the past, validate on a later period, and test on a still later untouched period. Apply forward-label purging and an embargo appropriate to the forecast horizon.

Report each horizon separately and include:

- Sample count and independent test-window count.
- Accuracy and balanced accuracy.
- Precision, recall and F1 for each class.
- Brier score and log loss.
- Baseline metrics and improvement over baseline.
- Reliability/calibration curve.
- ROC-AUC or one-vs-rest AUC where appropriate.
- Performance by bull, bear, sideways and high-volatility regime.
- Net paper-trading return after fees, spread, slippage and funding where relevant.
- Maximum drawdown, profit factor and trade count for any strategy simulation.
- Confidence intervals and date range of the test.

Acceptance rules:

1. No test data may be used to select features, thresholds, models or calibration.
2. A horizon must be compared with a simple baseline.
3. A model that does not beat the baseline must be shown as unvalidated or no-edge.
4. A high accuracy claim requires enough independent observations and a confidence interval.
5. A high probability must be supported by calibration evidence, not just a large model score.
6. Paper-trading must run before a forecast is promoted as a dependable trading signal.
7. All metrics must be reproducible from a recorded dataset range, provider, code version and model version.

## 9. Required dashboard and report layout

The prediction desk should make the analysis explainable instead of showing only two percentages.

### A. Market snapshot
- Symbol, exchange/provider, last price and 24h change.
- 24h high/low, spot volume and timestamp.
- Data-source and live/delayed status.

### B. Candlestick chart
- Selectable 1m, 5m, 15m, 30m, 1h, 4h, 1d, 1w and 1M intervals.
- Volume histogram.
- EMA overlays, Bollinger bands, VWAP and support/resistance.
- Candle-pattern annotations and break/retest markers.
- Clear timezone and candle-close status.

### C. Technical analysis
- Trend and trend strength by timeframe.
- RSI, EMA alignment, MACD, Bollinger, ATR and VWAP.
- Volume confirmation, candle structure and market structure.
- Support, resistance, invalidation and volatility context.

### D. Derivatives and liquidity
- Funding, open interest, long/short ratio, basis, taker flow and liquidations.
- Spot-versus-futures participation.
- Source timestamps and missing-data states.

### E. Fundamentals and on-chain
- ETF flows, exchange netflows, whale flows, miner/network metrics and supply context.
- Asset-specific fundamentals for non-Bitcoin crypto assets.
- Source, observation time and coverage.

### F. News and macro
- Recent relevant headlines, source and published time.
- Positive/negative/mixed/uncertain event analysis.
- Fed, inflation, yields, dollar and major macro calendar.
- Clear distinction between verified facts and model interpretation.

### G. Forecast table
For each horizon:
- UP / SIDEWAYS / DOWN probability.
- Expected move and volatility range.
- Test accuracy, baseline accuracy, Brier score and calibration status.
- Independent sample count and validation status.
- Model version and last calculation time.

### H. Explainability and report export
- Which evidence is bullish, bearish or neutral.
- Which inputs are missing or stale.
- Why the model chose its direction.
- A full timestamped market report that can be saved/exported.

## 10. Current BTC market snapshot — 13 December 2026

This is a dated external research snapshot, not a value copied from the app's own Binance feed. Public providers can differ by exchange, calculation window and update time. The app must display provider and timestamp next to every live value.

### Price and market structure

CoinGlass reported BTC around **$47,883** at its 13 December 2026 snapshot, with a 24-hour range of roughly **$46,363–$48,293**. It reported a 24-hour gain of 2.33% and a seven-day gain of 11.31%, while the 30-day and 90-day changes remained materially negative. Another provider showed a slightly different 24-hour percentage at a similar price. Treat the price as an approximate cross-provider snapshot and do not merge inconsistent percentage returns.

Source: https://www.coinglass.com/currencies/BTC

### Derivatives

The same CoinGlass snapshot showed approximately:

- Futures open interest: $35.97B, up 2.78% over 24 hours.
- Open-interest-weighted funding: +0.0042% per 8 hours.
- 24-hour liquidations: about $73.03M, with approximately $66.00M from short liquidations.
- Futures volume materially greater than spot volume.

Interpretation: the rebound included substantial short liquidations. Positive but relatively modest funding and rising open interest show derivatives participation, but this alone does not prove durable spot demand.

Source: https://www.coinglass.com/currencies/BTC

### ETF flows

US spot Bitcoin ETFs recorded a net outflow of about $197.2M on 11 December 2026. The week of 7–11 December nevertheless remained positive by roughly $571M because earlier sessions had inflows. December-to-date flows remained negative in the cited tracker.

Interpretation: weekly flows improved, but the latest session showed renewed withdrawals. Do not label institutional demand simply bullish or bearish from one session.

Sources:
- https://www.tftc.io/bitcoin-etf-flows
- https://www.coinperps.com/etf/bitcoin

### Macro

The Federal Reserve raised its policy target range to 4.00%–4.25% on 9 December 2026 and signalled further tightening projections. Higher rates and persistent inflation can be a headwind for risk assets, although market prices respond to expectations as well as the announcement itself.

Sources:
- https://www.federalreserve.gov/newsevents/pressreleases/monetary20261209a1.htm
- https://www.reuters.com/business/feds-cook-says-financial-system-resilient-amid-volatility-2026-12-11/

### Balanced interpretation

The available snapshot suggests a short-term rebound, with a derivatives-driven short squeeze, while ETF flows and the broader medium-term price structure remain cautionary. The evidence is mixed. A proper MarketPilot report should therefore show a short-term bounce alongside a still-weak medium/long-term backdrop, not convert the whole market into a single unconditional bullish label.

## 11. Provider and security constraints

The project must remain local-first for Binance crypto candles and on-device forecasts. Do not introduce a dependency on the user's Ubuntu/NetSpeed server.

Global stock data, fundamentals and news use authenticated Supabase Edge Functions. Provider keys must remain server-side. The current provider setup requires the user's own Supabase project, build-time public client configuration, provider secrets and sign-in. If these are not configured, the app must state that the provider data is unavailable; it must not display fabricated fundamentals or news.

Current documented provider constraints include:
- MarketNewsAPI free access is limited and delayed; the app currently checks news at a low frequency while open.
- Twelve Data exchange coverage and fundamentals depend on the selected plan and exchange.
- CoinPaprika free global-crypto access has personal-use, request and coverage limits.
- Bangladesh DSE data is a third-party republished feed and must be verified against official DSE data for production use.

Provider licensing and rate limits must be checked before the app is distributed to other users.

## 12. Implementation status and next work

### Already present in the current branch
- Windows/Android Flutter app.
- Binance crypto ticker and candlestick history.
- Technical indicators and volume histogram.
- 18 forecast horizons.
- On-device logistic direction model, linear expected-move model and Platt calibration.
- Chronological training/validation/test split and independent test windows.
- Compact-versus-expanded model selection.
- Local forecast history and optional encrypted private sync.
- Crypto headline feed and keyword sentiment summary.
- Global market search, stock candlestick view and expandable stock fundamental endpoints.
- Supabase market-data and market-news proxy functions.
- Windows and Android CI build workflow.

### Not yet implemented as forecast-model inputs
- Three-class UP/SIDEWAYS/DOWN target.
- Rolling multi-fold walk-forward backtesting.
- Timestamp-aligned multi-timeframe technical features.
- Confirmed candlestick-pattern and market-structure features.
- Historical funding, open interest, basis, taker flow and liquidation features.
- Historical ETF-flow and on-chain features.
- Historical macro features.
- Full-article AI/news event analysis with aligned historical data.
- Crypto-native fundamental metrics.
- A true multi-model ensemble selected on validation data.
- Calibration charts, uncertainty bands and per-regime scorecards.
- Verified live paper-trading results.

### Priority implementation order
1. Add a reproducible walk-forward backtest and per-horizon diagnostic report before tuning model complexity.
2. Add the neutral class and volatility/cost-aware labels; compare it with the existing binary target.
3. Add timestamp-aligned multi-timeframe technical and candle-structure features.
4. Add historical derivatives and ETF-flow data through a licensed provider.
5. Add on-chain and macro context where reliable history is available.
6. Add structured news analysis and asset-specific fundamental features.
7. Compare candidate models and calibrators on validation folds; retain only changes that improve untouched out-of-sample results.
8. Add the explainable analysis report and paper-trading ledger.
9. Keep every forecast labelled by model version, data freshness, sample count and validation status.

## 13. Final principle

MarketPilot AI should optimize for honest, calibrated and repeatable predictions—not for impressive-looking percentages. A well-calibrated 53/47 forecast may be more useful than an unsupported 80/20 forecast. When the data does not establish an edge, the correct result is “uncertain / no reliable edge.”
