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

- Searchable Binance USDT spot-pair catalogue for the intraday crypto dashboard.
- BTC and ETH are the initial defaults; selecting another listed Binance USDT pair refreshes its ticker, candles, indicators and research forecast.
- Candlestick history for 1m, 5m, 15m, 1h, 4h and 1d chart views.

## Global markets explorer

The Global Markets page provides one search field with market-category filters for:

- Globally aggregated cryptocurrencies (CoinPaprika).
- Bangladesh DSE-listed shares (DSE Intelligence third-party read-only API, with source attribution).
- International equities/stocks, forex pairs, ETFs, indices, commodities, bonds and mutual funds (Twelve Data).
- Stock quotes, candlesticks and expandable company fundamentals where the selected provider plan supports them.

Coverage is provider- and subscription-dependent; this is not a promise that every listed asset, exchange or market is available. The CoinPaprika free personal-use tier covers up to 2,000 assets, 20,000 requests/month per IP and price refreshes of up to 10 minutes. It requires a visible “Powered by CoinPaprika” credit and is not licensed for public/commercial redistribution. Broader crypto coverage requires an appropriate paid data plan and licence.

Twelve Data requires a server-side API key in Supabase. Its free Basic plan is primarily real-time US equities/forex/crypto with trial international symbols; broader international exchange coverage requires an eligible paid plan. Bangladesh's Dhaka Stock Exchange is not listed in Twelve Data's current public exchange catalogue. The DSE category therefore uses a separate third-party DSE Intelligence data API; it is not an official DSE feed and must be verified against official DSE data.
- EMA 20/50, RSI 14, MACD and volume ratio.
- Market refresh every 60 seconds.
- Responsive dark interface for Windows and Android.

## On-device forecast research

The app includes a lightweight statistical machine-learning research engine for these horizons:

- 10 minutes, 15 minutes and 20 minutes using 1-minute candles.
- 1 hour and 2 hours using 5-minute candles.
- 1 day and 3 days using 1-hour candles.

It uses chronological training, calibration and held-out test partitions with a forward-label purge at split boundaries. A direction probability is marked as a candidate only when its held-out Brier score beats a constant-probability baseline. Otherwise the app explicitly displays **No reliable signal** or **Insufficient history**.

Expected move and historical average up/down moves are estimates from the training sample, not promises. This model is a research prototype, not a proven trading edge. It must be evaluated across longer market regimes and paper-trading periods before being treated as decision support. Never assume a forecast is correct.

## Global equities, fundamentals and news

The app includes a global stock search page, provider-backed quote/candlestick views, and expandable fundamentals sections. It also includes stock/crypto/forex/macro news feeds and opt-in Windows/Android local notifications. These require a Supabase project, deployed Edge Functions, and provider secrets; no provider key is embedded in the app.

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
