"""End-to-end API flows against a migrated PostgreSQL database."""

from __future__ import annotations

import os

import pytest
from sqlalchemy import create_engine, text

pytestmark = pytest.mark.integration


def _postgres_ready() -> bool:
    url = os.environ.get("DATABASE_URL", "")
    if not url.startswith("postgresql"):
        return False
    try:
        eng = create_engine(url, pool_pre_ping=True)
        with eng.connect() as conn:
            conn.execute(text("SELECT 1"))
        return True
    except OSError:
        return False
    except Exception:
        return False


if not _postgres_ready():
    pytest.skip(
        "PostgreSQL required: export DATABASE_URL=postgresql+psycopg2://... and run `alembic upgrade head`",
        allow_module_level=True,
    )

from fastapi.testclient import TestClient

from app.main import app

# Seeded in migration 0002_seed_hand_hygiene
HAND_HYGIENE_PROCEDURE = "a0000001-0000-4000-8000-000000000001"


@pytest.fixture
def client() -> TestClient:
    return TestClient(app)


def test_session_start_frame_complete_report(client: TestClient) -> None:
    r = client.post("/sessions/start", json={"procedure_id": HAND_HYGIENE_PROCEDURE})
    assert r.status_code == 200, r.text
    sid = r.json()["id"]

    g = client.get(f"/sessions/{sid}")
    assert g.status_code == 200
    assert g.json()["status"] == "in_progress"

    fr = client.post(
        f"/sessions/{sid}/frame-event",
        json={"timestamp_ms": 1, "pose_landmarks": [], "hands_landmarks": []},
    )
    assert fr.status_code == 200, fr.text
    assert fr.json().get("ok") is True

    c = client.post(f"/sessions/{sid}/complete")
    assert c.status_code == 200, c.text
    assert c.json()["status"] == "completed"

    rep = client.get(f"/sessions/{sid}/report")
    assert rep.status_code == 200, rep.text
