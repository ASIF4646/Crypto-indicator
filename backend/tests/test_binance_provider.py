from app.providers.binance import validate_interval, validate_symbol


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


def test_unknown_interval_is_rejected():
    try:
        validate_interval("10m")
    except ValueError as error:
        assert "Unsupported interval" in str(error)
    else:
        raise AssertionError("Expected unsupported interval to be rejected")
