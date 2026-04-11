"""Shared session → report JSON for student and instructor views."""

from __future__ import annotations

import uuid
from collections import Counter

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.models.feedback_event import FeedbackEvent
from app.models.procedure import Procedure
from app.models.session import Session as PractiqoSession
from app.models.session_step import SessionStep


def build_session_report_dict(db: Session, session_id: uuid.UUID) -> dict | None:
    sess = db.get(PractiqoSession, session_id)
    if sess is None:
        return None

    proc = db.get(Procedure, sess.procedure_id)
    proc_name = proc.name if proc else "Procedure"

    steps = db.scalars(
        select(SessionStep)
        .where(SessionStep.session_id == session_id)
        .options(selectinload(SessionStep.step))
    ).all()
    events = db.scalars(
        select(FeedbackEvent)
        .where(FeedbackEvent.session_id == session_id)
        .order_by(FeedbackEvent.timestamp_ms)
    ).all()

    violations = [e for e in events if e.event_type == "rule_violation"]
    mistake_timeline = [
        {
            "event_type": e.event_type,
            "message": e.message,
            "timestamp_ms": e.timestamp_ms,
            "severity": e.severity,
        }
        for e in violations
    ]

    top_msgs = Counter(e.message for e in violations).most_common(5)
    improvement_suggestions: list[str] = [f"Review: {m}" for m, _ in top_msgs if m]
    incomplete = [ss for ss in steps if ss.status not in ("completed", "skipped")]
    if incomplete:
        improvement_suggestions.append("Finish each step in order when you practice again.")
    if not violations and sess.status == "completed":
        improvement_suggestions.append("Strong run — keep consistent form on the next attempt.")

    score_v = float(sess.overall_score) if sess.overall_score is not None else None
    comp = sess.competency_level or ""
    summary = (
        f"{proc_name}: {sess.status}. "
        + (f"Score {score_v} ({comp}). " if score_v is not None else "")
        + f"{sum(1 for ss in steps if ss.status == 'completed')}/{len(steps)} steps completed."
    )

    return {
        "session": {
            "id": str(sess.id),
            "user_id": str(sess.user_id),
            "procedure_id": str(sess.procedure_id),
            "procedure_name": proc_name,
            "status": sess.status,
            "started_at": sess.started_at.isoformat() if sess.started_at else None,
            "ended_at": sess.ended_at.isoformat() if sess.ended_at else None,
            "overall_score": score_v,
        },
        "steps": [
            {
                "step_id": str(ss.step_id),
                "step_name": ss.step.step_name if ss.step else "",
                "status": ss.status,
                "score": float(ss.score) if ss.score is not None else None,
                "error_count": ss.error_count,
            }
            for ss in sorted(steps, key=lambda x: (x.step.step_order if x.step else 999))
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
        "mistake_timeline": mistake_timeline,
        "competency_level": sess.competency_level,
        "summary": summary,
        "improvement_suggestions": improvement_suggestions[:8],
    }
