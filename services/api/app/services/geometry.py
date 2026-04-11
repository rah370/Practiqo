"""2D geometry helpers for pose landmark rules."""

from __future__ import annotations

import math
from typing import Any, Mapping, Optional


def landmark_by_type(landmarks: list[Any], type_name: str) -> Optional[Mapping[str, Any]]:
    for lm in landmarks:
        if isinstance(lm, dict) and str(lm.get("type")) == type_name:
            return lm
    return None


def point_xy(lm: Mapping[str, Any]) -> Optional[tuple[float, float]]:
    try:
        return (float(lm["x"]), float(lm["y"]))
    except (KeyError, TypeError, ValueError):
        return None


def angle_degrees_at_b(a: tuple[float, float], b: tuple[float, float], c: tuple[float, float]) -> float:
    """Unsigned angle at vertex B in degrees (0–180)."""

    def vec(p: tuple[float, float], q: tuple[float, float]) -> tuple[float, float]:
        return (p[0] - q[0], p[1] - q[1])

    ba = vec(a, b)
    bc = vec(c, b)
    dot = ba[0] * bc[0] + ba[1] * bc[1]
    nba = math.hypot(ba[0], ba[1])
    nbc = math.hypot(bc[0], bc[1])
    if nba < 1e-9 or nbc < 1e-9:
        return 0.0
    cosang = max(-1.0, min(1.0, dot / (nba * nbc)))
    return math.degrees(math.acos(cosang))


def pose_stats(landmarks: list[Any]) -> tuple[int, float]:
    """Count landmarks and average likelihood (0 if none)."""
    if not landmarks:
        return 0, 0.0
    total_lh = 0.0
    n = 0
    for lm in landmarks:
        if not isinstance(lm, dict):
            continue
        n += 1
        try:
            total_lh += float(lm.get("likelihood", 0.0))
        except (TypeError, ValueError):
            pass
    return n, (total_lh / n) if n else 0.0
