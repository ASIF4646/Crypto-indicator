from __future__ import annotations

import asyncio
import os
from typing import Any

import httpx

BASE_URL = os.getenv("BINANCE_BASE_URL", "https://data-api.binance.vision/api/v3").rstrip("/")
SYMBOLS = ("BTCUSDT", "ETHUSDT")
INTERVALS = ("1m", "5m", "15m", "1h", "4h", "1d")


def validate_symbol(symbol: str) -> str:
    symbol = symbol.upper()
    if symbol not in SYMBOLS:
        raise ValueError(f"Unsupported symbol. Allowed: {', '.join(SYMBOLS)}")
    return symbol


def validate_interval(interval: str) -> str:
    if interval not in INTERVALS:
        raise ValueError(f"Unsupported interval. Allowed: {', '.join(INTERVALS)}")
    return interval


async def _get(path: str, params: dict[str, Any]) -> Any:
    async with httpx.AsyncClient(timeout=12.0) as client:
        response = await client.get(f"{BASE_URL}{path}", params=params)
        response.raise_for_status()
        return response.json()


async def fetch_ticker(symbol: str) -> dict[str, Any]:
    symbol = validate_symbol(symbol)
    raw = await _get("/ticker/24hr", {"symbol": symbol})
    return {
        "symbol": raw["symbol"],
        "last_price": float(raw["lastPrice"]),
        "change_24h_pct": float(raw["priceChangePercent"]),
        "high_24h": float(raw["highPrice"]),
        "low_24h": float(raw["lowPrice"]),
        "base_volume_24h": float(raw["volume"]),
        "quote_volume_24h": float(raw["quoteVolume"]),
        "source": "Binance public market data",
    }


async def fetch_overview() -> list[dict[str, Any]]:
    return list(await asyncio.gather(*(fetch_ticker(symbol) for symbol in SYMBOLS)))


async def fetch_klines(symbol: str, interval: str, limit: int = 100) -> list[dict[str, Any]]:
    symbol = validate_symbol(symbol)
    interval = validate_interval(interval)
    safe_limit = max(20, min(int(limit), 500))
    rows = await _get("/klines", {"symbol": symbol, "interval": interval, "limit": safe_limit})
    return [
        {
            "open_time": int(row[0]),
            "open": float(row[1]),
            "high": float(row[2]),
            "low": float(row[3]),
            "close": float(row[4]),
            "volume": float(row[5]),
            "close_time": int(row[6]),
        }
        for row in rows
    ]
