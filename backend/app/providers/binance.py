from __future__ import annotations

import asyncio
import os
import re
import time
from typing import Any

import httpx

BASE_URL = os.getenv("BINANCE_BASE_URL", "https://data-api.binance.vision/api/v3").rstrip("/")
DEFAULT_SYMBOLS = ("BTCUSDT", "ETHUSDT")
CUSTOM_MINUTE_INTERVALS = {"10m": 10, "20m": 20}
INTERVALS = (
    "1m", "3m", "5m", "10m", "15m", "20m", "30m", "1h", "2h", "4h",
    "6h", "12h", "1d", "3d", "1w", "1M",
)
_SYMBOL_CACHE: list[dict[str, str]] | None = None
_SYMBOL_CACHE_AT = 0.0
_SYMBOL_CACHE_TTL_SECONDS = 900


def validate_symbol(symbol: str) -> str:
    symbol = symbol.strip().upper()
    if not re.fullmatch(r"[A-Z0-9]{1,15}USDT", symbol):
        raise ValueError("Use a Binance USDT-quoted trading pair, for example BTCUSDT")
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


async def fetch_symbols(query: str = "", limit: int = 30) -> list[dict[str, str]]:
    global _SYMBOL_CACHE, _SYMBOL_CACHE_AT
    now = time.monotonic()
    if _SYMBOL_CACHE is None or now - _SYMBOL_CACHE_AT >= _SYMBOL_CACHE_TTL_SECONDS:
        raw = await _get("/exchangeInfo", {})
        _SYMBOL_CACHE = [
            {
                "symbol": item["symbol"],
                "base_asset": item["baseAsset"],
                "quote_asset": item["quoteAsset"],
            }
            for item in raw.get("symbols", [])
            if item.get("status") == "TRADING" and item.get("quoteAsset") == "USDT"
        ]
        _SYMBOL_CACHE_AT = now

    needle = query.strip().upper()
    matches = [
        item for item in (_SYMBOL_CACHE or [])
        if not needle or needle in item["symbol"] or needle in item["base_asset"]
    ]
    safe_limit = max(1, min(int(limit), 100))
    return matches[:safe_limit]


def _aggregate_minute_rows(rows: list[list[Any]], minutes: int, limit: int) -> list[dict[str, Any]]:
    bucket_ms = minutes * 60_000
    grouped: dict[int, list[list[Any]]] = {}
    for row in rows:
        bucket = (int(row[0]) // bucket_ms) * bucket_ms
        grouped.setdefault(bucket, []).append(row)

    ordered = sorted(grouped.items())
    candles: list[dict[str, Any]] = []
    for index, (bucket, group) in enumerate(ordered):
        if len(group) < minutes and index != len(ordered) - 1:
            continue
        candles.append({
            "open_time": bucket,
            "open": float(group[0][1]),
            "high": max(float(row[2]) for row in group),
            "low": min(float(row[3]) for row in group),
            "close": float(group[-1][4]),
            "volume": sum(float(row[5]) for row in group),
            "close_time": int(group[-1][6]),
        })
    return candles[-limit:]


async def _fetch_minute_history(symbol: str, target_count: int) -> list[list[Any]]:
    rows = await _get(
        "/klines",
        {"symbol": symbol, "interval": "1m", "limit": min(target_count, 1000)},
    )
    while rows and len(rows) < target_count:
        oldest_open_time = int(rows[0][0])
        older = await _get(
            "/klines",
            {
                "symbol": symbol,
                "interval": "1m",
                "limit": min(target_count - len(rows), 1000),
                "endTime": oldest_open_time - 1,
            },
        )
        if not older:
            break
        rows = older + rows
    return rows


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
    return list(await asyncio.gather(*(fetch_ticker(symbol) for symbol in DEFAULT_SYMBOLS)))


async def fetch_klines(symbol: str, interval: str, limit: int = 100) -> list[dict[str, Any]]:
    symbol = validate_symbol(symbol)
    interval = validate_interval(interval)
    safe_limit = max(20, min(int(limit), 1000))

    if interval in CUSTOM_MINUTE_INTERVALS:
        minutes = CUSTOM_MINUTE_INTERVALS[interval]
        minute_rows = await _fetch_minute_history(symbol, safe_limit * minutes)
        return _aggregate_minute_rows(minute_rows, minutes, safe_limit)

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
