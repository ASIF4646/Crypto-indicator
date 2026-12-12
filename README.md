# MarketPilot AI

Installable market-intelligence app for Windows 10/11 and Android.

## Architecture

- Local-first: market data, indicators and forecast calculations run directly on the installed device.
- No dependency on the user's Ubuntu/NetSpeed server.
- Binance powers the low-latency USDT spot dashboard and intraday charts. The Global Markets page also searches globally aggregated crypto assets through CoinPaprika.
- Local forecast history is encrypted on the device with AES-256-GCM. The encryption key is held in the operating system's secure credential store.
- Optional private account sync uses Supabase Auth + row-level security. History is encrypted on the client before upload; the cloud stores ciphertext only.
- No live order execution and no exchange API keys.
- Global equities, forex, ETFs, indices, commodities, funds, fundamentals and news use authenticated Supabase Edge Functions; provider keys stay server-side.
- Global crypto search uses CoinPaprika's public API, subject to its free-tier asset, request and personal-use limits.

## Market dashboard

- Searchable Binance USDT spot-pair catalogue for the crypto dashboard.
- BTC and ETH are the initial defaults; selecting another listed Binance USDT pair refreshes its ticker, candles, indicators and research forecast.
- Chart candle intervals: 1m, 5m, 15m, 30m, 1h, 4h, 1d, 1w and 1M.
- Selectable history ranges: 1, 2, 4, 6 or 7 days; 1, 3 or 6 months; and 1 year. Incompatible interval/range combinations are disabled so the chart does not silently display a shorter range.
- Candlesticks include a volume histogram. The market overview shows 24-hour quote turnover.
- Technical analysis includes RSI 14, EMA 20/50/200, MACD histogram, volume ratio, ATR 14, Bollinger position, range VWAP, and recent 50-candle support/resistance.
- Market refresh every 60 seconds. Forecasts are recalculated at most every five minutes and use cached history with incremental candle refreshes.
- Responsive dark interface for Windows and Android.

## On-device forecast research

The app calculates estimates across 18 horizons:

- 10, 15 and 20 minutes from 1-minute candles.
- 1 and 2 hours from 5-minute candles; 4 hours from 15-minute candles.
- 6 and 12 hours plus 1, 2, 3, 4, 6 and 7 days from hourly candles.
- 1, 3 and 6 months plus 1 year from daily candles.

Historical Binance candles are paginated in batches of up to 1,000 so longer horizons can use deeper history. Forecast calculations exclude still-forming candles. The model uses OHLCV structure, returns, Wilder RSI, standard precomputed EMA relationships, volume ratio, volatility, MACD, ATR, Bollinger position and VWAP deviation. A compact nine-feature model is compared with an expanded 18-feature model using a chronological validation-only split; the final held-out test partition is not used for model selection.

Training, calibration and held-out test partitions remain chronological with forward-label purging. A horizon is marked a validated research candidate only when it has at least 10 non-overlapping test windows, at least 5% Brier improvement over the training-only baseline, and a positive 95% paired-loss confidence bound. When calibration or independent test history is insufficient, the app can still show a clearly labelled **unvalidated estimate**; it must never be presented as a validated signal. If training history itself is insufficient, it shows that limitation.

Expected move and historical average up/down moves are estimates, not promises. The model is a research prototype, not a proven trading edge. It must be evaluated across longer market regimes and paper-trading periods before being treated as decision support. Never assume a forecast is correct.

See [the complete MarketPilot market-analysis and forecast research report](docs/MARKETPILOT_AI_MARKET_ANALYSIS_AND_FORECAST_REPORT.md) for the current model's exact probability calculation, feature list, known limitations, live-market research snapshot, and the planned technical, candlestick, derivatives, on-chain, macro, news and fundamental-analysis roadmap.

## Global equities, fundamentals and news

The app includes a global stock search page, provider-backed quote/candlestick views, and expandable fundamentals sections. The crypto dashboard also includes a crypto headline feed and a transparent keyword-based positive/negative headline summary. This headline score is not full-article AI sentiment and is not fed into historical model training because there is no aligned historical news dataset for backtesting. Stock/crypto/forex/macro news feeds and opt-in Windows/Android local notifications require a Supabase project, deployed Edge Functions, and provider secrets; no provider key is embedded in the app.
See docs/PROVIDER_SETUP.md for setup, provider limits and licensing. Twelve Data Basic is free but limited to 800 API credits/day and real-time US equities/forex/crypto; global equities and fundamentals require an eligible paid plan. The app does not promise every exchange in every country. News free access is rate-limited and delayed; notifications are generated while the app is running, not guaranteed push delivery after the app is closed.

## Private history and account sync

Local analysis history works without an account. To sync a user's own history between their Windows PC and Android phone:

1. Create a Supabase project.
2. Run `supabase/private_history_schema.sql` in the Supabase SQL editor.
3. Build the app with the project URL and publishable/anon key:

```bash
cd frontend
flutter pub get
flutter build windows --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_KEY

flutter build apk --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_KEY
```

4. Sign in with the same private account on both devices.
5. Set the same separate vault passphrase on both devices and use **Sync my devices**.

The vault passphrase is never sent to Supabase. If it is lost, cloud history cannot be decrypted. Keep it in a secure password manager. Do not put a Supabase service-role key in the app or repository. The SQL schema uses account-scoped RLS and immutable history events.

Cross-device sync is optional and requires the user to create/configure the Supabase project. Until those steps are done, local encrypted history still works and no Ubuntu server is needed.

See `docs/PRIVATE_HISTORY_SYNC_SECURITY.md` for the security design and release checklist.

## Build locally

Requirements:
- Flutter stable / Dart 3.4+
- Windows builds: Visual Studio 2022 with Desktop development with C++
- Android builds: Android Studio and Android SDK

Windows:
```powershell
cd frontend
flutter create --platforms=windows .
flutter pub get
flutter run -d windows
flutter build windows --release
```

Android:
```bash
cd frontend
flutter create --platforms=android .
flutter pub get
flutter run
flutter build apk --release
```

GitHub Actions creates a Windows Setup EXE, a portable Windows ZIP and an Android APK when the PR/build workflow passes.

## Project status and limitations

- The core BTC/ETH dashboard is local-first and does not call the user's Ubuntu server.
- The on-device forecast engine is implemented as a research prototype; real-world predictive performance is not established.
- Private sync code and the RLS schema are included, but a Supabase project must be configured and two-device / cross-account security tests must pass before production use.
- Global equities/fundamentals/news UI and secure provider proxies are implemented, but provider keys, plan entitlements, exchange coverage and licensing must be configured before use. No provider secrets belong in the app binary.
- Always-on push delivery while the app is closed is not implemented; current news notifications run when the app is active.
- The optional Python/FastAPI backend remains in the repository for future services, but the current Windows/Android app does not need it.
