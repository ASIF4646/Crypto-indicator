from app.indicators import analyse_candles, ema, rsi


def test_ema_returns_none_when_history_is_short():
    assert ema([1.0, 2.0], 3) is None


def test_ema_initial_average():
    assert ema([1.0, 2.0, 3.0], 3) == 2.0


def test_rsi_for_continuous_rise():
    values = [float(value) for value in range(1, 20)]
    assert rsi(values, 14) == 100.0


def test_insufficient_history_is_explicit():
    candles = [{"close": float(value), "volume": 100.0} for value in range(1, 20)]
    result = analyse_candles(candles)
    assert result["technical_trend"] == "insufficient_history"
    assert result["ema20"] is None
