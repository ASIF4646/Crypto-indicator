# Product roadmap

## Phase 1 — Local-first market terminal
- [x] Flutter Windows/Android client foundation
- [x] Direct Binance BTC/ETH 24-hour tickers
- [x] Candlestick history for supported crypto intervals
- [x] EMA, RSI, MACD and volume-ratio calculations
- [x] 60-second client refresh
- [x] Windows and Android CI build workflow
- [x] Remove runtime dependency on the user's Ubuntu/NetSpeed server

## Phase 2 — On-device forecast research
- [x] Define 18 horizons from 10 minutes to 1 year
- [x] Add chronological training/calibration/test splits with forward-label purging
- [x] Add logistic direction model and separate return regression on-device
- [x] Add Platt probability calibration
- [x] Compare held-out Brier score against a constant-probability baseline
- [x] Require independent non-overlapping test evidence and baseline improvement before showing a validated candidate
- [x] Document exact probability calculation, metrics, current limitations and the full forecast research plan in MARKETPILOT_AI_MARKET_ANALYSIS_AND_FORECAST_REPORT.md
- [ ] Replace the binary tiny-move target with a validated UP / SIDEWAYS / DOWN target and cost/volatility-aware thresholds
- [ ] Run rolling walk-forward studies across bull, bear, sideways and high-volatility regimes
- [ ] Add timestamp-aligned multi-timeframe technical and candlestick-pattern features
- [ ] Add per-horizon calibration charts, balanced accuracy, log loss, confidence intervals and uncertainty bands
- [ ] Research and validate a small multi-model ensemble against the logistic baseline
- [ ] Add historical derivatives, ETF-flow, on-chain and macro features where licensed data is available
- [ ] Integrate historical news-event features only after timestamp alignment and leakage checks
- [ ] Paper-trade candidate signals with fees, spread, slippage and funding before any real-money use

## Phase 3 — Local history and private sync
- [x] Encrypt local history with AES-256-GCM
- [x] Store local keys in the OS secure credential store
- [x] Add Supabase Auth account screen
- [x] Add client-side encrypted cloud event sync
- [x] Add account-scoped Supabase row-level security policies
- [ ] Configure the user's Supabase project and build-time public client settings
- [ ] Test two-device sync, wrong passphrases, ciphertext tampering and cross-account isolation
- [ ] Add secure recovery-code export/import and account data export/delete flow

## Phase 4 — Global markets, fundamentals and news
- [x] Select Twelve Data for personal/internal use and add a server-side provider adapter
- [x] Add CoinPaprika global cryptocurrency search and aggregated quote/candlestick UI (free-tier coverage limits apply)
- [x] Add Bangladesh DSE company search, quote and daily-history view through a credited third-party API
- [x] Add one multi-asset search page for crypto, DSE, stocks, forex, ETFs, indices, commodities, bonds and funds
- [x] Add exchange/symbol search and global stock quote/candlestick UI
- [ ] Add exchange calendars, timezone and delayed/live-data labels
- [ ] Configure provider credentials and subscriptions for the user's required exchanges
- [ ] Replace/augment the third-party Bangladesh DSE feed with official DSE MDS/EOD data licensing for production-grade use
- [x] Add provider-backed global stock candlesticks
- [ ] Add stock-specific technical indicator calculations
- [x] Add expandable provider-backed fundamentals sections
- [ ] Normalize fundamental ratios/financial statements and add source timestamps
- [x] Select MarketNewsAPI and add authenticated server-side news proxy
- [x] Add stock/crypto/forex/macro news feed
- [x] Add opt-in Windows/Android local news notifications while app is active
- [ ] Add push delivery when the app is closed
- [x] Keep provider API secrets in Supabase Edge Function secrets, never in app binaries

## Phase 5 — Controlled trading research
- [ ] Add paper-trading ledger with fees, spread and slippage assumptions
- [ ] Track forecast outcomes by horizon and market regime
- [ ] Add explicit risk limits, kill switch and audit log before considering exchange integration
- [ ] Never store exchange secrets in the mobile or desktop client
- [ ] No automatic live trading until a separate security and compliance review

## Not ready for production yet
- Forecast performance has not been established in real-time paper trading.
- Cross-device sync needs the user's Supabase project and independent security tests.
- Global stocks, forex, ETFs, indices, commodities, funds, fundamentals and news need the user's Supabase project, sign-in, provider plan entitlements and server-side secrets; the UI/proxy is implemented but not activated.
- Global crypto search is enabled through CoinPaprika's free personal-use tier, which is limited to 2,000 assets and 20,000 requests/month per IP; broader coverage and redistribution require a paid licence.
- Bangladesh DSE data currently comes from a third-party republisher with a documented 120 requests/hour limit; verify against official DSE and obtain official data rights for production use.
- No live order execution.
