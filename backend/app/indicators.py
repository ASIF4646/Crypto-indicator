from __future__ import annotations

from typing import Any


def ema(values: list[float], period: int) -> float | None:
    if period <= 0 or len(values) < period:
        return None
    multiplier = 2.0 / (period + 1.0)
    current = sum(values[:period]) / period
    for value in values[period:]:
        current = (value - current) * multiplier + current
    return current


def rsi(values: list[float], period: int = 14) -> float | None:
    if period <= 0 or len(values) <= period:
        return None
    changes = [values[i] - values[i - 1] for i in range(1, len(values))]
    gains = [max(change, 0.0) for change in changes[:period]]
    losses = [max(-change, 0.0) for change in changes[:period]]
    average_gain = sum(gains) / period
    average_loss = sum(losses) / period
    for change in changes[period:]:
        average_gain = (average_gain * (period - 1) + max(change, 0.0)) / period
        average_loss = (average_loss * (period - 1) + max(-change, 0.0)) / period
    if average_loss == 0:
        return 100.0 if average_gain > 0 else 50.0
    strength = average_gain / average_loss
    return 100.0 - (100.0 / (1.0 + strength))


def _ema_series(values: list[float], period: int) -> list[float | None]:
    if len(values) < period:
        return [None] * len(values)
    multiplier = 2.0 / (period + 1.0)
    result: list[float | None] = [None] * (period - 1)
    current = sum(values[:period]) / period
    result.append(current)
    for value in values[period:]:
        current = (value - current) * multiplier + current
        result.append(current)
    return result


def macd(values: list[float]) -> dict[str, float | None]:
    fast = _ema_series(values, 12)
    slow = _ema_series(values, 26)
    line = [
        fast_value - slow_value
        for fast_value, slow_value in zip(fast, slow)
        if fast_value is not None and slow_value is not None
    ]
    if len(line) < 9:
        return {"line": None, "signal": None, "histogram": None}
    signal = ema(line, 9)
    latest = line[-1]
    return {
        "line": latest,
        "signal": signal,
        "histogram": latest - signal if signal is not None else None,
    }


def analyse_candles(candles: list[dict[str, Any]]) -> dict[str, Any]:
    closes = [float(item["close"]) for item in candles]
    volumes = [float(item["volume"]) for item in candles]
    if not closes:
        raise ValueError("At least one candle is required")
    ema20 = ema(closes, 20)
    ema50 = ema(closes, 50)
    if ema20 is not None and ema50 is not None:
        if closes[-1] > ema20 > ema50:
            trend = "bullish"
        elif closes[-1] < ema20 < ema50:
            trend = "bearish"
        else:
            trend = "neutral"
    else:
        trend = "insufficient_history"
    average_volume = sum(volumes[-20:]) / min(len(volumes), 20)
    return {
        "last_close": closes[-1],
        "ema20": ema20,
        "ema50": ema50,
        "rsi14": rsi(closes, 14),
        "macd": macd(closes),
        "volume_ratio": volumes[-1] / average_volume if average_volume > 0 else None,
        "technical_trend": trend,
        "interpretation": "Technical indicators describe recent conditions; they do not guarantee future price movement.",
    }
