from __future__ import annotations

import math
from typing import Mapping

RETURN_QUANTILES = ("p10", "p25", "p50", "p75", "p90")


def price_at_move_pct(current_price: float, move_pct: float) -> float:
    """Convert a percentage return into a future price.

    Example: price_at_move_pct(50, 2) returns 51.0.
    move_pct is expressed in percentage points, not as a decimal fraction.
    """
    price = float(current_price)
    percentage = float(move_pct)
    if not math.isfinite(price) or price <= 0:
        raise ValueError("current_price must be a finite positive number")
    if not math.isfinite(percentage) or percentage <= -100:
        raise ValueError("move_pct must be finite and greater than -100")
    return price * (1.0 + percentage / 100.0)


def build_price_projection(
    current_price: float,
    return_quantiles: Mapping[str, float],
) -> dict:
    """Convert calibrated return quantiles (decimal returns) to price levels.

    Example: {"p10": -0.05, "p50": 0.01, "p90": 0.05}.
    Quantiles must be ordered from lower to upper. Missing quantiles are rejected
    so the caller cannot accidentally present an incomplete range as complete.
    """
    price = float(current_price)
    if not math.isfinite(price) or price <= 0:
        raise ValueError("current_price must be a finite positive number")

    missing = [key for key in RETURN_QUANTILES if key not in return_quantiles]
    if missing:
        raise ValueError(f"Missing return quantiles: {', '.join(missing)}")

    values = {key: float(return_quantiles[key]) for key in RETURN_QUANTILES}
    if any(not math.isfinite(value) or value <= -1.0 for value in values.values()):
        raise ValueError("Return quantiles must be finite and greater than -100%")

    ordered_values = [values[key] for key in RETURN_QUANTILES]
    if ordered_values != sorted(ordered_values):
        raise ValueError("Return quantiles must be monotonically non-decreasing")

    projections = {
        key: {
            "return_pct": values[key] * 100.0,
            "price": price * (1.0 + values[key]),
        }
        for key in RETURN_QUANTILES
    }
    return {
        "reference_price": price,
        "quantiles": projections,
        "range_p10_p90": {
            "low_price": projections["p10"]["price"],
            "high_price": projections["p90"]["price"],
            "low_return_pct": projections["p10"]["return_pct"],
            "high_return_pct": projections["p90"]["return_pct"],
        },
        "median": projections["p50"],
        "interpretation": (
            "Quantile price projections are calibrated conditional ranges, "
            "not guaranteed minimums, maximums or price targets."
        ),
    }
