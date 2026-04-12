"""Simple in-process per-second rate limits (IP or session key)."""

from __future__ import annotations

import time
from collections import defaultdict, deque


def allow_message(key: str, max_per_second: int, *, now: float | None = None) -> bool:
    """Sliding 1s window. Returns False when over limit."""
    if max_per_second <= 0:
        return True
    t = now if now is not None else time.monotonic()
    dq = _windows[key]
    while dq and dq[0] < t - 1.0:
        dq.popleft()
    if len(dq) >= max_per_second:
        return False
    dq.append(t)
    return True


def reset_key(key: str) -> None:
    _windows.pop(key, None)


_windows: dict[str, deque[float]] = defaultdict(deque)
