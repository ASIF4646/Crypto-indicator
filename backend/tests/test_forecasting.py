import pytest

from app.forecasting import build_price_projection, price_at_move_pct


def test_price_at_move_pct_calculates_upward_move():
    assert price_at_move_pct(50.0, 2.0) == 51.0


def test_price_at_move_pct_calculates_downward_move():
    assert price_at_move_pct(50.0, -5.0) == 47.5


def test_price_projection_converts_return_quantiles_to_prices():
    result = build_price_projection(
        50.0,
        {"p10": -0.05, "p25": -0.01, "p50": 0.01, "p75": 0.02, "p90": 0.05},
    )
    assert result["quantiles"]["p10"]["price"] == 47.5
    assert result["quantiles"]["p50"]["price"] == 50.5
    assert result["quantiles"]["p90"]["price"] == 52.5
    assert result["range_p10_p90"]["low_return_pct"] == -5.0
    assert result["range_p10_p90"]["high_return_pct"] == 5.0


def test_price_projection_rejects_crossed_quantiles():
    with pytest.raises(ValueError, match="monotonically"):
        build_price_projection(
            50.0,
            {"p10": -0.01, "p25": 0.01, "p50": 0.0, "p75": 0.02, "p90": 0.05},
        )


def test_price_projection_rejects_missing_quantiles():
    with pytest.raises(ValueError, match="Missing"):
        build_price_projection(50.0, {"p10": -0.05})


def test_price_projection_rejects_invalid_reference_price():
    with pytest.raises(ValueError):
        build_price_projection(0.0, {"p10": -0.05, "p25": -0.01, "p50": 0.01, "p75": 0.02, "p90": 0.05})
