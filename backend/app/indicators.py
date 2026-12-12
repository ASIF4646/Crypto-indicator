from __future__ import annotations

from statistics import mean, pstdev
from typing import Any


def ema(values: list[float], period: int) -> float | None:
    if period <= 0 or len(values) < period:
        return None
    multiplier = 2.0 / (period + 1.0)
    current = sum(values[:period]) / period
    for value in values[period:]:
        current = (value - current) * multiplier + current
    return current


def sma(values: list[float], period: int) -> float | None:
    if period <= 0 or len(values) < period:
        return None
    return mean(values[-period:])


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
    result: list[float | None] = [None] * (period - 1)
    multiplier = 2.0 / (period + 1.0)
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


def bollinger_bands(
    values: list[float], period: int = 20, deviations: float = 2.0
) -> dict[str, float | None]:
    if period <= 0 or len(values) < period:
        return {"middle": None, "upper": None, "lower": None, "bandwidth_pct": None}
    window = values[-period:]
    middle = mean(window)
    deviation = pstdev(window)
    upper = middle + deviations * deviation
    lower = middle - deviations * deviation
    bandwidth = ((upper - lower) / middle * 100.0) if middle else None
    return {
        "middle": middle,
        "upper": upper,
        "lower": lower,
        "bandwidth_pct": bandwidth,
    }


def atr(candles: list[dict[str, Any]], period: int = 14) -> float | None:
    if period <= 0 or len(candles) <= period:
        return None
    true_ranges: list[float] = []
    for index in range(1, len(candles)):
        current = candles[index]
        previous_close = float(candles[index - 1]["close"])
        high = float(current["high"])
        low = float(current["low"])
        true_ranges.append(
            max(high - low, abs(high - previous_close), abs(low - previous_close))
        )
    if len(true_ranges) < period:
        return None
    current_atr = sum(true_ranges[:period]) / period
    for value in true_ranges[period:]:
        current_atr = (current_atr * (period - 1) + value) / period
    return current_atr


def stochastic(
    candles: list[dict[str, Any]], period: int = 14, smooth: int = 3
) -> dict[str, float | None]:
    if period <= 0 or smooth <= 0 or len(candles) < period:
        return {"k": None, "d": None}
    k_values: list[float] = []
    for end in range(period, len(candles) + 1):
        window = candles[end - period : end]
        highest = max(float(item["high"]) for item in window)
        lowest = min(float(item["low"]) for item in window)
        close = float(window[-1]["close"])
        k_values.append(50.0 if highest == lowest else (close - lowest) / (highest - lowest) * 100.0)
    recent = k_values[-smooth:]
    return {"k": k_values[-1], "d": mean(recent) if len(recent) == smooth else None}


def adx(candles: list[dict[str, Any]], period: int = 14) -> dict[str, float | None]:
    if period <= 0 or len(candles) < period * 2 + 1:
        return {"adx": None, "plus_di": None, "minus_di": None}

    true_ranges: list[float] = []
    plus_moves: list[float] = []
    minus_moves: list[float] = []
    for index in range(1, len(candles)):
        current = candles[index]
        previous = candles[index - 1]
        up_move = float(current["high"]) - float(previous["high"])
        down_move = float(previous["low"]) - float(current["low"])
        plus_moves.append(up_move if up_move > down_move and up_move > 0 else 0.0)
        minus_moves.append(down_move if down_move > up_move and down_move > 0 else 0.0)
        previous_close = float(previous["close"])
        high = float(current["high"])
        low = float(current["low"])
        true_ranges.append(max(high - low, abs(high - previous_close), abs(low - previous_close)))

    smoothed_tr = sum(true_ranges[:period])
    smoothed_plus = sum(plus_moves[:period])
    smoothed_minus = sum(minus_moves[:period])
    dx_values: list[float] = []
    latest_plus_di: float | None = None
    latest_minus_di: float | None = None

    for index in range(period - 1, len(true_ranges)):
        if index >= period:
            smoothed_tr = smoothed_tr - smoothed_tr / period + true_ranges[index]
            smoothed_plus = smoothed_plus - smoothed_plus / period + plus_moves[index]
            smoothed_minus = smoothed_minus - smoothed_minus / period + minus_moves[index]
        if smoothed_tr <= 0:
            latest_plus_di = 0.0
            latest_minus_di = 0.0
            dx_values.append(0.0)
            continue
        latest_plus_di = 100.0 * smoothed_plus / smoothed_tr
        latest_minus_di = 100.0 * smoothed_minus / smoothed_tr
        denominator = latest_plus_di + latest_minus_di
        dx_values.append(
            100.0 * abs(latest_plus_di - latest_minus_di) / denominator
            if denominator > 0
            else 0.0
        )

    if len(dx_values) < period:
        return {"adx": None, "plus_di": latest_plus_di, "minus_di": latest_minus_di}
    current_adx = mean(dx_values[:period])
    for value in dx_values[period:]:
        current_adx = (current_adx * (period - 1) + value) / period
    return {
        "adx": current_adx,
        "plus_di": latest_plus_di,
        "minus_di": latest_minus_di,
    }


def obv(candles: list[dict[str, Any]]) -> float | None:
    if not candles:
        return None
    value = 0.0
    for previous, current in zip(candles, candles[1:]):
        previous_close = float(previous["close"])
        current_close = float(current["close"])
        volume = float(current["volume"])
        if current_close > previous_close:
            value += volume
        elif current_close < previous_close:
            value -= volume
    return value


def rolling_vwap(candles: list[dict[str, Any]], period: int = 20) -> float | None:
    if period <= 0 or not candles:
        return None
    window = candles[-period:]
    total_volume = sum(float(item["volume"]) for item in window)
    if total_volume <= 0:
        return None
    weighted_price = sum(
        ((float(item["high"]) + float(item["low"]) + float(item["close"])) / 3.0)
        * float(item["volume"])
        for item in window
    )
    return weighted_price / total_volume


def detect_candlestick_patterns(candles: list[dict[str, Any]]) -> list[str]:
    if not candles:
        return []
    current = candles[-1]
    open_price = float(current["open"])
    high = float(current["high"])
    low = float(current["low"])
    close = float(current["close"])
    candle_range = high - low
    if candle_range <= 0:
        return []

    body = abs(close - open_price)
    upper_wick = high - max(open_price, close)
    lower_wick = min(open_price, close) - low
    patterns: list[str] = []

    if body <= candle_range * 0.10:
        patterns.append("doji")
    if (
        lower_wick >= max(body * 2.0, candle_range * 0.35)
        and upper_wick <= candle_range * 0.25
        and close >= open_price
    ):
        patterns.append("hammer_candidate")
    if (
        upper_wick >= max(body * 2.0, candle_range * 0.35)
        and lower_wick <= candle_range * 0.25
        and close <= open_price
    ):
        patterns.append("shooting_star_candidate")

    if len(candles) >= 2:
        previous = candles[-2]
        previous_open = float(previous["open"])
        previous_close = float(previous["close"])
        if (
            previous_close < previous_open
            and close > open_price
            and open_price <= previous_close
            and close >= previous_open
        ):
            patterns.append("bullish_engulfing")
        if (
            previous_close > previous_open
            and close < open_price
            and open_price >= previous_close
            and close <= previous_open
        ):
            patterns.append("bearish_engulfing")
        if high <= float(previous["high"]) and low >= float(previous["low"]):
            patterns.append("inside_bar")

    return patterns


def support_resistance(
    candles: list[dict[str, Any]], radius: int = 2
) -> dict[str, float | None]:
    if len(candles) < radius * 2 + 1:
        return {"support": None, "resistance": None}
    close = float(candles[-1]["close"])
    pivot_lows: list[float] = []
    pivot_highs: list[float] = []
    for index in range(radius, len(candles) - radius):
        window = candles[index - radius : index + radius + 1]
        low = float(candles[index]["low"])
        high = float(candles[index]["high"])
        if low == min(float(item["low"]) for item in window):
            pivot_lows.append(low)
        if high == max(float(item["high"]) for item in window):
            pivot_highs.append(high)
    supports = [value for value in pivot_lows if value < close]
    resistances = [value for value in pivot_highs if value > close]
    return {
        "support": max(supports) if supports else None,
        "resistance": min(resistances) if resistances else None,
    }


def analyse_candles(candles: list[dict[str, Any]]) -> dict[str, Any]:
    if not candles:
        raise ValueError("At least one candle is required")
    required = ("open", "high", "low", "close", "volume")
    for index, item in enumerate(candles):
        if any(key not in item for key in required):
            raise ValueError(f"Candle {index} is missing required OHLCV fields")

    closes = [float(item["close"]) for item in candles]
    volumes = [float(item["volume"]) for item in candles]
    last_close = closes[-1]
    ema20 = ema(closes, 20)
    ema50 = ema(closes, 50)
    ema100 = ema(closes, 100)
    ema200 = ema(closes, 200)
    macd_values = macd(closes)
    rsi14 = rsi(closes, 14)
    atr14 = atr(candles, 14)
    bands = bollinger_bands(closes, 20, 2.0)
    stochastic_values = stochastic(candles, 14, 3)
    adx_values = adx(candles, 14)
    vwap20 = rolling_vwap(candles, 20)
    obv_value = obv(candles)

    if ema20 is not None and ema50 is not None:
        if last_close > ema20 > ema50:
            trend = "bullish"
        elif last_close < ema20 < ema50:
            trend = "bearish"
        else:
            trend = "neutral"
    else:
        trend = "insufficient_history"

    baseline_volumes = volumes[-21:-1] if len(volumes) > 1 else []
    average_volume = mean(baseline_volumes) if baseline_volumes else None
    volume_ratio = (
        volumes[-1] / average_volume
        if average_volume is not None and average_volume > 0
        else None
    )

    score_components: dict[str, int] = {}
    if ema20 is not None and ema50 is not None:
        score_components["ema_alignment"] = 1 if ema20 > ema50 else -1 if ema20 < ema50 else 0
    if ema20 is not None:
        score_components["price_vs_ema20"] = 1 if last_close > ema20 else -1 if last_close < ema20 else 0
    histogram = macd_values["histogram"]
    if histogram is not None:
        score_components["macd_momentum"] = 1 if histogram > 0 else -1 if histogram < 0 else 0
    if rsi14 is not None:
        score_components["rsi_momentum"] = 1 if rsi14 > 55 else -1 if rsi14 < 45 else 0
    if vwap20 is not None:
        score_components["price_vs_vwap"] = 1 if last_close > vwap20 else -1 if last_close < vwap20 else 0
    k_value = stochastic_values["k"]
    d_value = stochastic_values["d"]
    if k_value is not None and d_value is not None:
        score_components["stochastic_momentum"] = 1 if k_value > d_value else -1 if k_value < d_value else 0

    technical_score = (
        round(100.0 * sum(score_components.values()) / len(score_components))
        if score_components
        else 0
    )
    technical_bias = (
        "bullish" if technical_score >= 25
        else "bearish" if technical_score <= -25
        else "neutral"
    )
    absolute_score = abs(technical_score)
    signal_strength = (
        "strong" if absolute_score >= 60
        else "moderate" if absolute_score >= 35
        else "weak"
    )

    return {
        "last_close": last_close,
        "ema20": ema20,
        "ema50": ema50,
        "ema100": ema100,
        "ema200": ema200,
        "sma20": sma(closes, 20),
        "sma50": sma(closes, 50),
        "rsi14": rsi14,
        "macd": macd_values,
        "bollinger_bands": bands,
        "atr14": atr14,
        "atr14_pct": atr14 / last_close * 100.0 if atr14 is not None and last_close else None,
        "adx14": adx_values,
        "stochastic14": stochastic_values,
        "volume_ratio": volume_ratio,
        "obv": obv_value,
        "vwap20": vwap20,
        "candlestick_patterns": detect_candlestick_patterns(candles),
        "support_resistance": support_resistance(candles),
        "technical_trend": trend,
        "technical_score": technical_score,
        "technical_bias": technical_bias,
        "signal_strength": signal_strength,
        "score_components": score_components,
        "data_quality": {
            "candle_count": len(candles),
            "volume_available": any(value > 0 for value in volumes),
        },
        "interpretation": (
            "Technical confluence score is a summary of indicator agreement, not a "
            "calibrated probability or a guaranteed forecast. Candlestick patterns "
            "are candidates and need trend/context confirmation."
        ),
    }
