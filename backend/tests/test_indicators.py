from app.indicators import (
    analyse_candles,
    bollinger_bands,
    detect_candlestick_patterns,
    ema,
    rsi,
)


def _candle(open_price, high, low, close, volume=100.0):
    return {
        "open": float(open_price),
        "high": float(high),
        "low": float(low),
        "close": float(close),
        "volume": float(volume),
    }


def test_ema_returns_none_when_history_is_short():
    assert ema([1.0, 2.0], 3) is None


def test_ema_initial_average():
    assert ema([1.0, 2.0, 3.0], 3) == 2.0


def test_rsi_for_continuous_rise():
    values = [float(value) for value in range(1, 20)]
    assert rsi(values, 14) == 100.0


def test_insufficient_history_is_explicit():
    candles = [_candle(value, value + 1, value - 1, value, 100) for value in range(1, 20)]
    result = analyse_candles(candles)
    assert result["technical_trend"] == "insufficient_history"
    assert result["ema20"] is None
    assert result["technical_bias"] in {"bullish", "bearish", "neutral"}


def test_bollinger_bands_are_flat_for_constant_prices():
    result = bollinger_bands([100.0] * 20)
    assert result["middle"] == 100.0
    assert result["upper"] == 100.0
    assert result["lower"] == 100.0
    assert result["bandwidth_pct"] == 0.0


def test_bullish_engulfing_candidate_is_detected():
    candles = [
        _candle(12, 12.5, 9.5, 10),
        _candle(9.8, 13, 9.5, 12.5),
    ]
    assert "bullish_engulfing" in detect_candlestick_patterns(candles)


def test_analysis_exposes_indicators_and_does_not_call_score_probability():
    candles = []
    for value in range(1, 221):
        close = 100.0 + value * 0.25
        candles.append(_candle(close - 0.1, close + 0.5, close - 0.5, close, 100 + value))
    result = analyse_candles(candles)
    assert result["ema20"] is not None
    assert result["ema50"] is not None
    assert result["bollinger_bands"]["upper"] is not None
    assert result["atr14"] is not None
    assert result["adx14"]["adx"] is not None
    assert -100 <= result["technical_score"] <= 100
    assert "probability" not in result
