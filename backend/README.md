# MarketPilot API

FastAPI service used by the Windows and Android client.

## Local start

    py -3.11 -m venv .venv
    .\\.venv\\Scripts\\Activate.ps1
    pip install -r requirements-dev.txt
    uvicorn app.main:app --host 127.0.0.1 --port 8000 --reload

## Container build

Run from the repository root:

    docker build -t marketpilot-api .
    docker run --rm -p 8000:8000 marketpilot-api

The container listens on PORT (default 8000). Deploy it to a trusted container host with HTTPS. Set CORS_ORIGINS to the allowed origins if browser-based clients are added.

The current API uses public Binance market data and does not need a secret key. Licensed equities, FX, commodities and news providers are future integrations. Never put provider credentials in the client app.
