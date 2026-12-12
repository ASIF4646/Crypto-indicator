# MarketPilot AI

Installable market-intelligence application for Windows 10/11 and Android. Flutter client, Python/FastAPI backend.

## Current development milestone

- BTCUSDT and ETHUSDT public market overview from Binance.
- Binance USDT-pair symbol search API and expanded native chart intervals.
- OHLCV candlesticks for Binance-native intervals plus aggregated 10m and 20m candles.
- Technical analysis: EMA/SMA, RSI, MACD, Bollinger Bands, ATR, ADX, stochastic, VWAP, OBV, relative volume, candidate candlestick patterns and support/resistance.
- Multi-timeframe technical-analysis API for 15m, 1h, 4h and 1d.
- Research-backed forecasting specification and a tested return-quantile-to-price projection utility. Forecasts remain disabled pending model validation.
- Client refreshes the dashboard every 60 seconds.
- Responsive dark interface for desktop and mobile.
- GitHub Actions workflows for Windows and Android build artifacts.

## Prediction integrity

The app does not invent future returns or unvalidated up/down probabilities. A technical confluence score is not a forecast. Expected upside/downside percentages and calibrated probabilities will only be enabled after historical data collection, clearly defined forecast targets, leakage-safe walk-forward backtesting, probability calibration and paper-trading validation.

The detailed product requirements, model design, market coverage, news/fundamental scope, acceptance criteria and implementation phases are in docs/MARKET_INTELLIGENCE_SPEC.md.

## Requirements

- Python 3.11+
- Flutter stable (Dart 3.4+)
- Windows builds: Visual Studio 2022 with Desktop development with C++
- Android builds: Android Studio and Android SDK

## Run the API locally (Windows PowerShell)

    cd backend
    py -3.11 -m venv .venv
    .\.venv\Scripts\Activate.ps1
    pip install -r requirements-dev.txt
    uvicorn app.main:app --host 127.0.0.1 --port 8000 --reload

Health check: http://127.0.0.1:8000/api/v1/health

## Run the Flutter app on Windows

In another PowerShell window:

    cd frontend
    flutter create --platforms=windows .
    flutter pub get
    flutter run -d windows

When API_BASE_URL is not set, both Windows and Android clients fetch public BTC/ETH market data directly from Binance over HTTPS. If API_BASE_URL is set at build time, the client uses that FastAPI backend instead.

## Run on Android

For an emulator:

    cd frontend
    flutter create --platforms=android .
    flutter pub get
    flutter run -d emulator-5554

For basic BTC/ETH prices, candles and local technical indicators, the app connects directly to Binance and does not need a separate API server. The Android main manifest must include the INTERNET permission for release builds. For advanced server-side services, optionally deploy the FastAPI backend behind HTTPS and set API_BASE_URL at build time. Do not expose the development server directly to the public internet.

## Build installable packages

    flutter build windows --release
    flutter build apk --release

GitHub Actions produces a Windows Setup EXE, a portable Windows ZIP and an Android APK. When a workflow run finishes, download them from its Artifacts section. Optionally add --dart-define=API_BASE_URL=https://YOUR-API-DOMAIN to use the hosted FastAPI backend.

## API endpoints

- GET /api/v1/health
- GET /api/v1/market/overview
- GET /api/v1/market/symbols?query=BTC&limit=30
- GET /api/v1/market/klines?symbol=BTCUSDT&interval=1m&limit=100
- GET /api/v1/analysis/technical?symbol=BTCUSDT&interval=1h
- GET /api/v1/analysis/multi-timeframe?symbol=BTCUSDT
- GET /api/v1/analysis/prediction?symbol=BTCUSDT&horizon=1h (current spot reference where available; forecast fields remain null until validated)
- GET /api/v1/news

Prediction and news endpoints currently return explicit not-configured statuses.

## Security

Never put exchange secrets or provider API keys in Flutter source code. Keep credentials on the backend. Use HTTPS, authentication, rate limiting, logging and restricted CORS before public deployment. Public market data can be delayed, incomplete or unavailable.
