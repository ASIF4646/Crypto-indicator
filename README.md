# MarketPilot AI

Installable market-intelligence app for Windows 10/11 and Android.

## Architecture

- Local-first: market data, indicators and forecast calculations run directly on the installed device.
- No dependency on the user's Ubuntu/NetSpeed server.
- BTC/ETH public market data is fetched directly from Binance over HTTPS.
- Local forecast history is encrypted on the device with AES-256-GCM. The encryption key is held in the operating system's secure credential store.
- Optional private account sync uses Supabase Auth + row-level security. History is encrypted on the client before upload; the cloud stores ciphertext only.
- No live order execution and no exchange API keys.

## Market dashboard

- BTCUSDT and ETHUSDT 24-hour tickers.
- Candlestick history for 1m, 5m, 15m, 1h, 4h and 1d chart views.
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
- Global equities, licensed fundamentals, a news provider, news notifications and exchange execution are not part of this build yet. Global market coverage requires a market-data provider and credentials; do not put provider secrets in source code.
- The optional Python/FastAPI backend remains in the repository for future services, but the current Windows/Android app does not need it.
