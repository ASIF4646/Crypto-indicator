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
- [x] Define horizons: 10m, 15m, 20m, 1h, 2h, 1d and 3d
- [x] Add chronological training/calibration/test splits with forward-label purging
- [x] Add logistic direction model and return regression on-device
- [x] Add Platt probability calibration
- [x] Compare held-out Brier score against a constant-probability baseline
- [x] Hide the signal when the model does not beat the baseline or history is insufficient
- [ ] Run larger historical walk-forward studies across bull, bear and sideways regimes
- [ ] Add per-horizon calibration charts, drawdown-aware metrics and confidence intervals
- [ ] Paper-trade candidate signals before any real-money use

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
- [ ] Select a licensed global equities market-data provider
- [ ] Add exchange/symbol search, exchange calendars, timezone and delayed/live-data labels
- [ ] Add global stock candlesticks and technical indicators
- [ ] Add provider-backed fundamentals with source attribution and update timestamps
- [ ] Select a licensed news provider and implement source-linked news/sentiment
- [ ] Add user-controlled Windows and Android news/price notifications
- [ ] Keep provider API secrets out of the app binary; use a secure per-user key vault or a protected provider gateway

## Phase 5 — Controlled trading research
- [ ] Add paper-trading ledger with fees, spread and slippage assumptions
- [ ] Track forecast outcomes by horizon and market regime
- [ ] Add explicit risk limits, kill switch and audit log before considering exchange integration
- [ ] Never store exchange secrets in the mobile or desktop client
- [ ] No automatic live trading until a separate security and compliance review

## Not ready for production yet
- Forecast performance has not been established in real-time paper trading.
- Cross-device sync needs the user's Supabase project and independent security tests.
- Global equities, fundamentals, licensed news and notifications are not implemented yet.
- No live order execution.
