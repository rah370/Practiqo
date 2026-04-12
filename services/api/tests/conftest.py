"""Pytest hooks shared by all API tests."""

from __future__ import annotations

import os


def pytest_configure(config) -> None:
    # CI runs with PostgreSQL + alembic; dev bypass avoids JWT in integration tests.
    if os.environ.get("CI") == "true" or os.environ.get("GITHUB_ACTIONS") == "true":
        os.environ.setdefault("DEV_AUTH_BYPASS", "true")
