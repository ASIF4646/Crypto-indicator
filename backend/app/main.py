from __future__ import annotations

import asyncio
import os
from datetime import datetime, timezone

import httpx
from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware

from app.forecasting import RETURN_QUANTILES
from app.indicators import analyse_candles
from app.providers.binance import fetch_klines, fetch_overview, fetch_symbols, fetch_ticker

app = FastAPI(
    title="MarketPilot AI API",
    version="0.3.0",
    description="Market data and multi-layer technical-analysis API for desktop and mobile clients.",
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


@app.get("/api/v1/market/symbols")
async def market_symbols(
    query: str = Query(default="", max_length=30),
    limit: int = Query(default=30, ge=1, le=100),
) -> dict:
    try:
        symbols = await fetch_symbols(query=query, limit=limit)
    except (httpx.HTTPError, KeyError, TypeError) as exc:
        raise HTTPException(status_code=502, detail="Binance symbol directory unavailable") from exc
    return {
        "query": query,
        "count": len(symbols),
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "provider": "Binance exchangeInfo",
        "symbols": symbols,
    }


@app.get("/api/v1/market/klines")
async def market_klines(
    symbol: str = Query(default="BTCUSDT"),
    interval: str = Query(default="1m"),
    limit: int = Query(default=100, ge=20, le=1000),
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
        "analysis_type": "technical_confluence_not_a_forecast",
        **analysis,
    }


@app.get("/api/v1/analysis/multi-timeframe")
async def multi_timeframe_analysis(
    symbol: str = Query(default="BTCUSDT"),
) -> dict:
    intervals = ("15m", "1h", "4h", "1d")
    try:
        candle_sets = await asyncio.gather(
            *(fetch_klines(symbol, interval, 200) for interval in intervals)
        )
        analyses = {
            interval: analyse_candles(candles)
            for interval, candles in zip(intervals, candle_sets)
        }
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="Multi-timeframe market data unavailable") from exc

    scores = [item["technical_score"] for item in analyses.values()]
    consensus_score = round(sum(scores) / len(scores)) if scores else 0
    consensus = (
        "bullish" if consensus_score >= 25
        else "bearish" if consensus_score <= -25
        else "mixed_or_neutral"
    )
    return {
        "symbol": symbol.upper(),
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "analysis_type": "multi_timeframe_technical_confluence_not_a_forecast",
        "timeframes": analyses,
        "consensus": {
            "bias": consensus,
            "score": consensus_score,
            "timeframes_agreeing": sum(
                1 for item in analyses.values()
                if item["technical_bias"] == consensus
            ) if consensus in {"bullish", "bearish"} else 0,
            "timeframes_total": len(analyses),
        },
        "message": (
            "This consensus summarizes technical indicator agreement across timeframes. "
            "It is not a calibrated probability or a future-price guarantee."
        ),
    }


@app.get("/api/v1/analysis/prediction")
async def prediction_status(
    symbol: str = Query(default="BTCUSDT"),
    horizon: str = Query(default="1h"),
) -> dict:
    normalized_symbol = symbol.strip().upper()
    current_price = None
    try:
        ticker = await fetch_ticker(normalized_symbol)
        current_price = ticker["last_price"]
    except (httpx.HTTPError, ValueError, KeyError):
        # A missing quote must not be replaced with a fabricated or stale value.
        current_price = None

    return {
        "symbol": normalized_symbol,
        "horizon": horizon,
        "status": "not_enabled_pending_validation",
        "reference_price": current_price,
        "reference_price_source": "Binance Spot" if current_price is not None else None,
        "reference_price_timestamp": datetime.now(timezone.utc).isoformat() if current_price is not None else None,
        "up_probability": None,
        "down_probability": None,
        "sideways_probability": None,
        "expected_return_pct": None,
        "expected_price": None,
        "expected_upside_pct": None,
        "expected_downside_pct": None,
        "return_quantiles_pct": {key: None for key in RETURN_QUANTILES},
        "projected_prices": {key: None for key in RETURN_QUANTILES},
        "threshold_probabilities": {
            "up_1pct": None,
            "up_2pct": None,
            "up_5pct": None,
            "down_1pct": None,
            "down_2pct": None,
            "down_5pct": None,
        },
        "calibration_status": "not_calibrated",
        "backtest_status": "not_run",
        "message": (
            "The current spot reference price may be shown, but forecast percentages "
            "and projected prices remain unavailable until historical training, "
            "leakage-safe walk-forward testing and probability/quantile calibration pass."
        ),
    }

@app.get("/api/v1/news")
async def news_status() -> dict:
    return {
        "status": "provider_not_configured",
        "items": [],
        "message": "Configure a licensed news provider before enabling news alerts.",
    }
