from __future__ import annotations

import os
from datetime import datetime, timezone

import httpx
from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware

from app.indicators import analyse_candles
from app.providers.binance import fetch_klines, fetch_overview

app = FastAPI(
    title="MarketPilot AI API",
    version="0.2.0",
    description="Market data and technical-indicator API for desktop and mobile clients.",
)

origins = [
    value.strip()
    for value in os.getenv("CORS_ORIGINS", "http://localhost,http://127.0.0.1").split(",")
    if value.strip()
]
app.add_middleware(
    CORSMiddleware,
    allow_origins=origins,
    allow_credentials=False,
    allow_methods=["GET"],
    allow_headers=["*"],
)


@app.get("/api/v1/health")
async def health() -> dict:
    return {
        "status": "ok",
        "service": "marketpilot-ai-api",
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }


@app.get("/api/v1/market/overview")
async def market_overview() -> dict:
    try:
        markets = await fetch_overview()
    except (httpx.HTTPError, ValueError, KeyError) as exc:
        raise HTTPException(status_code=502, detail="Market data provider unavailable") from exc
    return {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "refresh_seconds": 60,
        "markets": markets,
        "provider": "Binance public market data",
    }


@app.get("/api/v1/market/klines")
async def market_klines(
    symbol: str = Query(default="BTCUSDT"),
    interval: str = Query(default="1m"),
    limit: int = Query(default=100, ge=20, le=500),
) -> dict:
    try:
        candles = await fetch_klines(symbol, interval, limit)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="Candle provider unavailable") from exc
    return {
        "symbol": symbol.upper(),
        "interval": interval,
        "count": len(candles),
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "candles": candles,
    }


@app.get("/api/v1/analysis/technical")
async def technical_analysis(
    symbol: str = Query(default="BTCUSDT"),
    interval: str = Query(default="1h"),
) -> dict:
    try:
        candles = await fetch_klines(symbol, interval, 200)
        analysis = analyse_candles(candles)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="Market data provider unavailable") from exc
    return {
        "symbol": symbol.upper(),
        "interval": interval,
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "analysis_type": "technical_indicators_not_a_forecast",
        **analysis,
    }


@app.get("/api/v1/analysis/prediction")
async def prediction_status(
    symbol: str = Query(default="BTCUSDT"),
    horizon: str = Query(default="1h"),
) -> dict:
    return {
        "symbol": symbol.upper(),
        "horizon": horizon,
        "status": "not_enabled_pending_validation",
        "up_probability": None,
        "down_probability": None,
        "expected_upside_pct": None,
        "expected_downside_pct": None,
        "message": "Forecasts are disabled until historical training, walk-forward backtesting and probability calibration are complete.",
    }


@app.get("/api/v1/news")
async def news_status() -> dict:
    return {
        "status": "provider_not_configured",
        "items": [],
        "message": "Configure a licensed news provider before enabling news alerts.",
    }
