from app.providers.binance import (
    _aggregate_minute_rows,
    validate_interval,
    validate_symbol,
)


def test_valid_usdt_symbol_is_normalized():
    assert validate_symbol("btcusdt") == "BTCUSDT"


def test_non_usdt_pair_is_rejected():
    try:
        validate_symbol("BTCBUSD")
    except ValueError as error:
        assert "USDT" in str(error)
    else:
        raise AssertionError("Expected a non-USDT pair to be rejected")


def test_additional_binance_intervals_are_supported():
    assert validate_interval("2h") == "2h"
    assert validate_interval("3d") == "3d"
    assert validate_interval("1M") == "1M"
    assert validate_interval("10m") == "10m"
    assert validate_interval("20m") == "20m"


def test_unknown_interval_is_rejected():
    try:
        validate_interval("7m")
    except ValueError as error:
        assert "Unsupported interval" in str(error)
    else:
        raise AssertionError("Expected unsupported interval to be rejected")


def test_minute_aggregation_preserves_ohlcv():
    rows = []
    for index in range(20):
        open_price = 100 + index
        rows.append([
            index * 60_000,
            str(open_price),
            str(open_price + 2),
            str(open_price - 1),
            str(open_price + 1),
            "5",
            index * 60_000 + 59_999,
        ])
    result = _aggregate_minute_rows(rows, minutes=10, limit=2)
    assert len(result) == 2
    assert result[0]["open"] == 100.0
    assert result[0]["high"] == 111.0
    assert result[0]["low"] == 99.0
    assert result[0]["close"] == 110.0
    assert result[0]["volume"] == 50.0
    assert result[1]["open"] == 110.0
    assert result[1]["close"] == 120.0
