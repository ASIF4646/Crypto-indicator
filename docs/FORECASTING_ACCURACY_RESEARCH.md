# MarketPilot AI — Forecast Accuracy Research & Implementation Plan

**Research date:** 13 December 2026  
**Repository:** ASIF4646/Crypto-indicator  
**Branch:** development  
**Scope:** BTC/ETH-first crypto forecasting, with an architecture that can later support stocks, FX and gold.

## Executive conclusion

There is no reliable way to promise that a trading model's accuracy will rise by a fixed 5 or 10 percentage points simply by adding more indicators, news feeds or a larger neural network. Financial returns have weak, changing signals, and complex models can overfit historical data. The defensible route is to improve the information set, remove redundant features, train horizon-specific models, test them chronologically, calibrate both probabilities and return ranges, and disable forecasts when evidence is weak.

The product must show two different forecast outputs:

1. **Direction probability:** probability of an up, down or sideways outcome over a clearly defined horizon.
2. **Return/price distribution:** expected percentage move and a calibrated range of possible future prices.

A 70% probability of an up outcome does not mean the price will rise 70%. A +2% expected return is a magnitude estimate, not a probability.

## 1. What the repository has today

The development branch already contains:
- Binance spot market overview and OHLCV candle retrieval.
- Binance active USDT-pair directory/search API.
- Native Binance candle intervals plus 10m/20m aggregation from 1m candles.
- Technical calculations: EMA/SMA, RSI, MACD, Bollinger Bands, ATR, ADX, stochastic, VWAP, OBV, relative volume, candidate candle patterns and support/resistance.
- Multi-timeframe technical confluence for 15m, 1h, 4h and 1d.
- Windows/Android Flutter client and FastAPI backend foundation.

The repository does **not** yet have:
- A trained and validated price-direction model.
- A calibrated probability model.
- A return-distribution / quantile forecast model.
- Persistent, timestamped historical feature storage and a reproducible training dataset.
- A complete walk-forward evaluation and accuracy dashboard.
- News provider, news sentiment or news-event database.
- Crypto derivatives, order-book, liquidation or on-chain data integrations.
- Asset-class fundamental data integrations.
- Stock, FX and gold market-data providers.

The existing technical confluence score is an indicator-agreement summary. It must never be presented as prediction accuracy or probability.

## 2. Evidence from research

### 2.1 Feature selection beats blindly adding indicators

A 2025 cryptocurrency study tested more than 130 technical indicators across momentum, volatility, volume and trend families. It compared Mutual Information, Recursive Feature Elimination and Random-Forest feature importance. In many configurations, reducing the input set by roughly 80–85% to a smaller selected group maintained or improved performance. The study supports testing a compact, non-redundant feature set rather than adding every indicator.

Reference: El Youssefi et al. (2025), *Optimizing Forecast Accuracy in Cryptocurrency Markets: Evaluating Feature Selection Techniques for Technical Indicators*.
https://doi.org/10.32604/cmc.2025.063218

### 2.2 Regime-aware features and mixed information sets

A 2026 Scientific Reports study describes a multi-input crypto framework using 47 heterogeneous features, including on-chain metrics, sentiment, macroeconomic indicators and technical patterns, with regime-aware weighting and prediction intervals. Its reported results are specific to its assets, period, data quality, target and validation setup; they are not a performance promise for MarketPilot AI.

Reference: *Predicting token prices in the blockchain market using neural networks* (Scientific Reports, 2026).
https://www.nature.com/articles/s41598-026-59216-0

A 2025 Springer study also examines regime-switching forecasting for cryptocurrencies. This supports testing whether a model behaves differently in trending, ranging and high-volatility conditions rather than assuming one fixed model works equally well in every market.
https://link.springer.com/article/10.1007/s42521-024-00123-2

### 2.3 News sentiment is useful only as one input

A study using about 1.86 million financial-news headlines found that sentiment-only signals were limited in its stock-market classification experiments; adding implied volatility and trading intensity improved reported balanced accuracy in that particular dataset. The result is not directly transferable to crypto, but it demonstrates why sentiment should be combined with price, volatility and activity data rather than treated as a standalone signal.

Reference: *News Sentiment and Stock Market Dynamics: A Machine Learning Investigation*.
https://www.mdpi.com/1911-8074/18/8/412

### 2.4 Fundamentals need to match the asset class

CFA Institute distinguishes technical analysis, which uses price and volume, from fundamental analysis, which uses economic, industry and company information to estimate intrinsic value. Its financial-analysis framework emphasizes combining multiple ratios, industry context, trend comparisons, sensitivity analysis and scenario analysis. Fundamentals are especially important for longer horizons; they should not be forced into a 10-minute forecast when the data updates only quarterly or monthly.

References:
- CFA Institute, *Equity Valuation: Concepts and Basic Tools* (2026).
  https://www.cfainstitute.org/insights/professional-learning/refresher-readings/2026/equity-valuation-concepts-basic-tools
- CFA Institute, *Financial Analysis Techniques* (2026).
  https://www.cfainstitute.org/insights/professional-learning/refresher-readings/2026/financial-analysis-techniques

### 2.5 Time-series validation and leakage prevention are essential

Randomly shuffling financial time-series rows can leak future information into training. A financial time-series paper explains the use of purging overlapping label windows and embargoing nearby observations. Recent work comparing out-of-sample testing methods also highlights backtest overfitting and the danger of selecting a model after trying many variants.

References:
- *A Bayesian-based classification framework for financial time series trend prediction* (2022).
  https://pmc.ncbi.nlm.nih.gov/articles/PMC9521884/
- Arian et al. (2024), *Backtest overfitting in the machine learning era*.
  https://doi.org/10.1016/j.knosys.2024.112477
- Bailey et al., *The Probability of Backtest Overfitting*.
  https://papers.ssrn.com/sol3/papers.cfm?abstract_id=2326253

### 2.6 Probabilities and price ranges need separate calibration

Probability calibration should be evaluated with Brier score, log loss, Expected Calibration Error and reliability diagrams. Calibration methods such as isotonic regression must be fitted only on a separate chronological calibration block, never on the final test outcomes.

For return magnitudes, quantile regression can estimate conditional lower, median and upper return quantiles. Conformal calibration can then adjust the prediction interval on a separate calibration sample. Interval coverage and interval width must both be reported: a very wide interval may achieve high coverage but be too vague to help.

References:
- Calibration assessment and isotonic calibration example:
  https://www.mdpi.com/2079-9292/15/6/1334
- Yu et al. (2026), *Conditional Quantile Adjusted Conformal Prediction for Time Series*.
  https://proceedings.mlr.press/v306/yu26by.html

### 2.7 Price-level fit is not the same as return predictability

A 2026 leakage-controlled equity forecasting study found that price-level fit can look strong because prices are persistent, while return-space predictive performance remained weak or negative on some horizons. This is directly relevant to the requested +2% / -3% output: validate errors on future returns and price changes, not only whether a model reproduces a price series that mostly drifts from its previous value.

Reference: *Leakage-Controlled Horizon-Specific Model Selection for Daily Equity Forecasting* (2026).
https://www.mdpi.com/2571-9394/8/2/34

Also distinguish percentage points from relative percentage improvement. If balanced accuracy moves from 50% to 55%, that is a gain of 5 percentage points (and a 10% relative increase over the 50% baseline). The dashboard should report the metric and unit explicitly.

## 3. Recommended analysis layers

### Layer A — Price action and technical analysis

Retain the current indicators, but create features from their values, slopes, crossovers and changes rather than counting every indicator as a separate vote.

Recommended features:
- Log returns and lagged returns over multiple windows.
- EMA/SMA alignment, slopes and distance from price.
- RSI, MACD line/signal/histogram, stochastic.
- ATR, realized volatility, high-low range and Bollinger bandwidth.
- Relative volume, VWAP distance and OBV change.
- Swing highs/lows, support/resistance distance, breakout/retest state.
- Candle body/wick proportions and candidate pattern flags.
- Multi-timeframe agreement and disagreement.

### Layer B — Volume, trades and market microstructure

For short-horizon crypto forecasts, add:
- Bid/ask spread and spread changes.
- Order-book depth and imbalance at several levels.
- Microprice deviation from mid-price.
- Buyer-initiated versus seller-initiated trade volume.
- Trade count, average trade size and unusually large trades.
- VWAP deviation and order-flow imbalance.

Binance Spot market-data documentation exposes public depth, aggregate trades, book ticker, ticker and kline endpoints. Use the official source and respect its request-weight limits.
https://github.com/binance/binance-spot-api-docs/blob/master/faqs/market_data_only.md

### Layer C — Derivatives and leverage (crypto)

Add, when available and timestamp-aligned:
- Funding rate and its change.
- Open interest and its change over 1h/4h/1d.
- Futures basis versus spot.
- Long/short account or position ratios, with methodology labels.
- Long and short liquidation volume.
- Perpetual volume versus spot volume.

Binance USDⓈ-M Futures provides a public funding-rate history endpoint. Derivatives fields must be labelled as futures data and must not be mixed with spot volume as if they were identical.
https://developers.binance.com/docs/derivatives/usds-margined-futures/market-data/rest-api/Get-Funding-Rate-History

### Layer D — On-chain and tokenomics (crypto)

Potential longer-horizon features:
- Active addresses, transaction count and network fees.
- Hash rate / staking participation where relevant.
- Exchange inflows/outflows and net flows, if a reputable provider supports them.
- Stablecoin supply and exchange flows.
- Token issuance, unlock schedules and circulating-supply changes.
- ETF flows where relevant and legally usable.
- Protocol upgrades, exploits, governance and security events.

These metrics are chain-specific. Do not compare an Ethereum metric with a Bitcoin metric without normalization and an explicit feature definition. Use a provider with historical point-in-time data; avoid revised or backfilled values that were not known at prediction time.

### Layer E — News, sentiment and event risk

For each article or event, store:
- Original source, URL, published timestamp and retrieved timestamp.
- Asset/entity tags and direct versus macro relevance.
- Event type: regulation, exchange, protocol, security, ETF, earnings, central bank, inflation, employment, geopolitical.
- Sentiment and model confidence, including neutral/uncertain.
- Source-quality score, novelty/duplicate group and age-decay.
- Surprise versus consensus for scheduled economic releases, when available.

Use a finance-domain language model such as FinBERT only as a feature generator. Test whether news adds incremental out-of-sample value over a price/volatility baseline. Do not allow an LLM to invent price targets.

### Layer F — Asset-class fundamentals and macro

**Stocks**
- Revenue, revenue growth, EPS, earnings revisions, margins.
- Operating/free cash flow, debt, cash, interest coverage.
- P/E, P/S, EV/EBITDA, P/B relative to sector and own history.
- Earnings dates, guidance, dividends and corporate actions.
- Quality and persistence of earnings.

**Forex**
- Interest-rate differential and central-bank expectations.
- CPI/core inflation, labour market, GDP and PMI.
- Central-bank statements, rate decisions and surprises.
- Trade balance and risk sentiment where relevant.

**Gold**
- US real yields, nominal yields and USD/DXY.
- Inflation expectations and central-bank policy.
- Central-bank gold purchases and gold ETF flows.
- Geopolitical and safe-haven risk.

**Crypto**
- Token supply, unlocks, network usage, fees and activity.
- Protocol revenue or fee capture where meaningful.
- Ecosystem adoption, security incidents and governance.
- Spot/derivatives flows, ETF flows and liquidity.

FRED provides a programmatic API for economic time series. Use release dates and ALFRED vintage data where available so a backtest only sees values that had actually been published at the time.
https://fred.stlouisfed.org/docs/api/fred/overview.html

## 4. Model architecture

Use a benchmark-first, horizon-specific ensemble. Do not start with a Transformer merely because it is called AI.

| Task | Baselines and candidates | Output |
|---|---|---|
| Direction | no-change/base-rate, logistic regression, LightGBM/XGBoost | P(up), P(down), P(sideways) |
| Return magnitude | zero-return, historical/conditional quantiles, LightGBM quantile regression | P10/P25/P50/P75/P90 return |
| Volatility | rolling realized volatility, EWMA, GARCH-family, tree model | expected volatility / range |
| Regime | trend/range/volatile classifier; HMM as an experiment | regime and confidence |
| News | FinBERT or another finance NLP classifier | timestamped sentiment/event features |
| Ensemble | calibrated weighted blend or stacking using out-of-fold predictions | final calibrated forecast |

Evaluate a separate model for each asset and horizon. A model for BTC 10m must not silently serve BTC 1d or ETH 1h. Sequence models (TCN/LSTM/Transformer) should be added only if they beat simpler models on untouched chronological tests after costs and calibration.

## 5. Exact percentage-movement contract

Let:
- P0 = latest verified spot price at forecast generation time.
- r_q10, r_q50, r_q90 = calibrated 10th, 50th and 90th percentiles of the future return distribution for the selected horizon.
- r is expressed as a decimal return, e.g. 0.02 for +2%.

Convert each return quantile into a price:

future_price_q = P0 * (1 + r_q)

The UI should show:
- Current price and source timestamp.
- Median expected return r_q50 * 100.
- Lower and upper forecast price/return range (for example P10–P90).
- Optional narrower P25–P75 range.
- Probability of exceeding +1%, +2%, +5%, etc., if the calibrated return distribution supports those probabilities.
- Probability of falling below -1%, -2%, -5%, etc.
- P(up), P(down), P(sideways), summing to 100%, with the sideways band explicitly defined.
- Horizon, model version, calibration period, test sample count and forecast freshness.
- Invalidation / risk conditions and major known events.

Example only: if P0 = $50, and the model's calibrated return quantiles are P10 = -5%, P50 = +1%, P90 = +5%, then:
- P10 price = $50 × (1 - 0.05) = $47.50
- Median price = $50 × (1 + 0.01) = $50.50
- P90 price = $50 × (1 + 0.05) = $52.50

This is a range, not a promise that the price will touch either endpoint. Do not label P10/P90 as maximum loss or maximum gain.

### Direction labels and sideways band

Define the target before training. For example, an up label is a horizon return above a volatility- and cost-aware positive threshold; down is below the negative threshold; sideways is between them. The threshold must be estimated and fixed within each training fold, with trading fees, spread and slippage considered. Avoid arbitrary thresholds that make accuracy look better.

### Avoid impossible or contradictory output

- Quantiles must be ordered: P10 ≤ P25 ≤ P50 ≤ P75 ≤ P90.
- Up/down/sideways probabilities must sum to 100% after calibration.
- If data is stale or missing, return no forecast.
- If a model has poor calibration or too few test observations, suppress the probability.
- Keep upside and downside asymmetric; do not assume the market has equal tails.
- Do not convert technical confluence score into probability.

## 6. How accuracy improvement will be measured

First record a baseline for every asset/horizon. Then add one feature group at a time (technical, order book, derivatives, on-chain, news, macro/fundamentals) and run the exact same chronological evaluation. Keep a group only if it improves the untouched test results reliably.

### Direction metrics
- Balanced accuracy and majority-class/base-rate comparison.
- Precision, recall and F1 separately for up, down and sideways.
- Confusion matrix and class distribution.
- Brier score, log loss, ECE and reliability diagram for probabilities.

### Return metrics
- MAE/RMSE on returns, not only price levels.
- Quantile pinball loss.
- Prediction-interval coverage and average interval width.
- Directional and magnitude performance by volatility regime.

### Practical metrics
- Benchmark skill against no-change and simple momentum/mean-reversion baselines.
- Net strategy results after realistic fees, spread, slippage and funding.
- Turnover, drawdown, Sharpe/Sortino and exposure.
- Performance stability by month, asset, horizon and regime.
- Sample size, confidence intervals, model-selection count and drift.

Do not report a single overall “accuracy” number. Show the number of predictions and the date range behind every percentage.

## 7. Validation protocol

1. Create immutable, timestamped raw market/news/fundamental data.
2. Build features using only information available at prediction time.
3. Define a separate target for every asset and horizon.
4. Split chronologically into train, validation, calibration and final test blocks.
5. Use rolling or expanding walk-forward evaluation; purge overlapping label windows and apply an embargo where needed.
6. Fit scaling, imputation, feature selection and hyperparameters using training data only.
7. Fit probability and quantile calibration on a separate later calibration block.
8. Evaluate once on an untouched later test block; do not tune on that result.
9. Repeat across multiple market regimes and report confidence intervals.
10. Monitor drift and re-evaluate on a schedule; automatically disable degraded forecasts.

Use combinatorial purged cross-validation as an additional robustness audit where the label design and dataset support it, not as a replacement for a true forward holdout.

## 8. Accuracy-improvement target — not a promise

There is no honest way to state in advance that these changes will add exactly 5%, 10% or any other amount of accuracy. A research paper's result on a different market, asset, period and label definition is not a guarantee for this app.

For the first experiment, set a **testable engineering objective**, not a marketing claim:
- Establish the current baseline.
- Test whether selected feature groups can add at least 2–5 percentage points of balanced accuracy over the baseline on repeated untouched forward periods.
- Require no deterioration in probability calibration or downside-risk metrics.
- Require the return-range coverage to remain close to its stated nominal level.
- If the improvement is not statistically and economically robust, do not claim an accuracy gain and do not enable the forecast.

The 2–5 percentage-point objective is an experiment threshold only. It is not an expected result or a promise.

## 9. Implementation priority for MarketPilot AI

### P0 — Data and measurement foundation
- Persistent OHLCV history at the required horizons.
- Timestamp, source, freshness, completed-candle flag and data-quality checks.
- Reproducible dataset builder and target definitions.
- Baseline metrics and leakage-safe walk-forward test harness.

### P1 — Price-return forecast
- Per-asset/per-horizon direction baseline.
- Quantile return baseline and conversion to price ranges.
- Calibration and reliability dashboard.
- No forecast state when evidence is insufficient.

### P2 — Highest-value crypto data additions
- Spot trades, book ticker, order-book depth and imbalance.
- Futures funding, open interest, basis and liquidations.
- Volatility regime detection and cross-asset context.

### P3 — News and fundamentals
- Licensed news feed, deduplication, event classification and sentiment.
- Macro calendar and point-in-time economic data.
- On-chain/tokenomics data provider.
- Add each data family only after a measured ablation test.

### P4 — Model upgrades
- Feature selection and stability tests.
- LightGBM/XGBoost and quantile regression comparisons.
- Regime-aware ensemble.
- Deep sequence model only if it adds verified forward-test value.

### P5 — Broader markets
- Licensed equity, FX and gold quote/fundamental feeds.
- Separate valuation/macro feature sets and market-specific forecast targets.

## 10. Release gates

A forecast may be shown only if:
- Data is fresh, complete and correctly timestamped.
- The asset/horizon model has enough independent out-of-sample observations.
- It beats a simple benchmark on the final chronological test.
- Probabilities are calibrated and the price-range coverage is measured.
- Performance remains acceptable across multiple regimes.
- Fees, spread and slippage do not erase the claimed practical edge.
- The UI shows model version, test period, sample count and forecast range.

Otherwise show: **“Not enough validated evidence for a reliable forecast.”**

## Sources

1. El Youssefi et al. (2025), technical feature selection in crypto: https://doi.org/10.32604/cmc.2025.063218
2. Scientific Reports (2026), multimodal crypto prediction: https://www.nature.com/articles/s41598-026-59216-0
3. Springer (2025), regime switching for crypto: https://link.springer.com/article/10.1007/s42521-024-00123-2
4. CFA Institute (2026), equity valuation: https://www.cfainstitute.org/insights/professional-learning/refresher-readings/2026/equity-valuation-concepts-basic-tools
5. CFA Institute (2026), financial analysis techniques: https://www.cfainstitute.org/insights/professional-learning/refresher-readings/2026/financial-analysis-techniques
6. Financial news sentiment study: https://www.mdpi.com/1911-8074/18/8/412
7. Financial time-series purging/embargo discussion: https://pmc.ncbi.nlm.nih.gov/articles/PMC9521884/
8. Arian et al. (2024), backtest overfitting: https://doi.org/10.1016/j.knosys.2024.112477
9. Calibration metrics and isotonic calibration: https://www.mdpi.com/2079-9292/15/6/1334
10. Yu et al. (2026), conformal quantile prediction for time series: https://proceedings.mlr.press/v306/yu26by.html
11. Binance Spot public market-data endpoints: https://github.com/binance/binance-spot-api-docs/blob/master/faqs/market_data_only.md
12. Binance USDⓈ-M funding-rate history: https://developers.binance.com/docs/derivatives/usds-margined-futures/market-data/rest-api/Get-Funding-Rate-History
13. Federal Reserve Bank of St. Louis FRED API: https://fred.stlouisfed.org/docs/api/fred/overview.html
