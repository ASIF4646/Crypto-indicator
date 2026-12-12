# MarketPilot AI provider setup

This app does not use the user's Ubuntu/NetSpeed server. BTC/ETH data and the on-device forecast engine work directly on each device. Global equities, fundamentals and news use authenticated Supabase Edge Functions as a small serverless gateway so provider API keys are not placed in the Windows or Android binaries.

## 1. Create/configure Supabase

The same Supabase project can provide private history sync and the serverless data gateway.

1. Create a Supabase project.
2. Run `private_history_schema.sql` in the SQL editor.
3. Install the Supabase CLI and log in.
4. From the repository root, link the project:
   ```bash
supabase login
supabase link --project-ref YOUR_PROJECT_REF
```
5. Add provider keys as server-side secrets:
   ```bash
supabase secrets set TWELVE_DATA_API_KEY=YOUR_TWELVE_DATA_KEY
supabase secrets set MARKETNEWS_API_KEY=YOUR_MARKETNEWS_KEY
```
6. Deploy the two functions:
   ```bash
supabase functions deploy market-data
supabase functions deploy market-news
```

The functions validate the signed-in Supabase user and read provider keys only from server-side secrets. The app uses the Supabase publishable/anon key with authenticated user sessions. Never place a service-role key or provider key in the app.

## 2. Build the clients

Use the project URL and publishable/anon key at build time. For GitHub Actions builds, add repository Actions secrets named `SUPABASE_URL` and `SUPABASE_ANON_KEY`; the workflow passes them as Dart defines. If those secrets are empty, the app still builds, but Twelve Data markets, fundamentals and news remain unavailable. CoinPaprika global crypto search remains available without them.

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

These two values are public client configuration. RLS, authenticated Edge Functions, and server-side provider secrets enforce access control. Sign in through **More features → Account & sync** before using Twelve Data markets. Keep `TWELVE_DATA_API_KEY` and `MARKETNEWS_API_KEY` only in Supabase Edge Function secrets, never in GitHub Actions build arguments or the app binary.

## 3. Data-provider plan and licensing

### CoinPaprika (global crypto search)

- Global crypto search and aggregated USD tickers work without an API key or Supabase account.
- The free personal-use tier is limited to 2,000 assets, 20,000 requests/month per IP and 10 requests/second; price refreshes can be up to 10 minutes.
- The app shows a “Powered by CoinPaprika” attribution. The free tier is not licensed for public/commercial redistribution. If the app is shared with customers or the public, obtain an appropriate redistribution licence before enabling this feed.
- Free-tier OHLCV history and asset availability are plan-limited. The Binance dashboard remains the source for low-latency intraday USDT spot charts and forecasts.
- The free tier is not the entire universe of crypto tokens. Full asset coverage requires an eligible paid plan or a separately licensed provider.

### Bangladesh DSE (DSE Intelligence third-party API)

- The DSE Bangladesh category uses the read-only JSON API published by StockChartBD / DSE Intelligence for company search, latest quote and daily history.
- The provider documents 120 requests/hour per IP, no API key, and asks applications to credit “DSE Intelligence” and “dsebd.org”.
- This is a third-party republished feed, not an official DSE data service. The provider describes the data as-is with no accuracy warranty; verify prices, corporate disclosures and trading status against the official DSE before relying on them.
- DSE itself lists official MDS real-time data feeds and EOD data services for licensed access. Use an official DSE feed for regulated or production-grade redistribution.

### Twelve Data

- Basic is free with 800 API credits per day and includes real-time US equities, forex and crypto, with trial symbols for international exchanges.
- Global equities coverage and fundamentals depend on the paid tier and the exchange. Grow starts at $29/month for a subset of international markets; Pro starts at $99/month for most international markets; Ultra/Enterprise tiers add broader exchange access. Check the live plan matrix before subscribing.
- Twelve Data supports multiple asset classes including stocks, forex, crypto, ETFs/funds, indices and commodities, but plan entitlements differ by asset class and exchange.
- Bangladesh's Dhaka Stock Exchange is not shown in Twelve Data's current public exchange catalogue. The app uses the separate third-party DSE Intelligence feed described above; this is not a replacement for official DSE licensing.
- No plan should be described as covering every exchange in every country.
- Individual plans are licensed for personal/internal use. If market data is displayed to other app users, customers or the public, a business/commercial data license is required.

### MarketNewsAPI

- Free access is limited to 50 requests/day and headlines can be delayed by 15 minutes.
- The dashboard and News page check headlines no more than once every three hours while open, to avoid exhausting a small free quota. The dashboard's sentiment is a keyword-based headline summary, not full-article AI analysis.
- Pro is listed at $15/month for real-time REST/WebSocket access, but the provider's current terms do not permit commercial redistribution under that standard Pro plan. A separate commercial agreement is required for a public product.

Provider plans, exchange entitlements and licensing can change. The app must show the source and data delay where provided.

## 4. Notifications

The app can show local Windows/Android notifications when it fetches new headlines while the app is running and the user has enabled notifications. The current client does not claim guaranteed push delivery while the app is closed or suspended. True always-on push requires a separately configured push service (for example Firebase Cloud Messaging) and device registration.

## 5. Production checks

- Test that unauthenticated calls to both Edge Functions return 401.
- Test that no provider key is present in app bundles, repository history, logs or client responses.
- Test that account A cannot read account B's encrypted history.
- Test that invalid provider requests and quota exhaustion are shown clearly.
- Verify the data provider license covers the actual use case and every displayed exchange.
