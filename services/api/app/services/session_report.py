"""Shared session → report JSON for student and instructor views."""

from __future__ import annotations

import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.feedback_event import FeedbackEvent
from app.models.session import Session as PractiqoSession
from app.models.session_step import SessionStep


def build_session_report_dict(db: Session, session_id: uuid.UUID) -> dict | None:
    sess = db.get(PractiqoSession, session_id)
    if sess is None:
        return None
    steps = db.scalars(select(SessionStep).where(SessionStep.session_id == session_id)).all()
    events = db.scalars(
        select(FeedbackEvent)
        .where(FeedbackEvent.session_id == session_id)
        .order_by(FeedbackEvent.timestamp_ms)
    ).all()
    return {
        "session": {
            "id": str(sess.id),
            "user_id": str(sess.user_id),
            "procedure_id": str(sess.procedure_id),
            "status": sess.status,
            "started_at": sess.started_at.isoformat() if sess.started_at else None,
            "ended_at": sess.ended_at.isoformat() if sess.ended_at else None,
            "overall_score": float(sess.overall_score) if sess.overall_score is not None else None,
        },
        "steps": [
            {
                "step_id": str(ss.step_id),
                "status": ss.status,
                "score": float(ss.score) if ss.score is not None else None,
                "error_count": ss.error_count,
            }
            for ss in steps
        ],
        "feedback_timeline": [
            {
                "event_type": e.event_type,
                "message": e.message,
                "timestamp_ms": e.timestamp_ms,
                "severity": e.severity,
            }
            for e in events
        ],
        "competency_level": sess.competency_level,
    }
