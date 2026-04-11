"""100-point rubric → overall score and competency label."""

from __future__ import annotations

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.feedback_event import FeedbackEvent
from app.models.session import Session as PractiqoSession
from app.models.session_step import SessionStep


def competency_label(score: float) -> str:
    if score >= 90:
        return "Excellent"
    if score >= 75:
        return "Competent"
    if score >= 60:
        return "Needs improvement"
    return "Requires retraining"


def finalize_session_scores(db: Session, session_id) -> tuple[float, str]:
    """
    Weights (spec): step completion 40, sequence 20, timing 15, safety 15, posture 10.
    Derived from session_steps + feedback_events.
    """
    sess = db.get(PractiqoSession, session_id)
    if sess is None:
        return 0.0, "Requires retraining"

    steps = db.scalars(select(SessionStep).where(SessionStep.session_id == session_id)).all()
    events = db.scalars(select(FeedbackEvent).where(FeedbackEvent.session_id == session_id)).all()

    total_steps = len(steps)
    completed = sum(1 for s in steps if s.status == "completed")
    skipped = sum(1 for s in steps if s.status == "skipped")
    failed = sum(1 for s in steps if s.status == "failed")

    if total_steps == 0:
        return 0.0, competency_label(0)

    # Step completion accuracy (40 pts)
    step_acc = 40.0 * (completed / total_steps)

    # Sequence (20 pts) — penalize explicit sequence_error events
    seq_errors = sum(1 for e in events if e.event_type == "sequence_error")
    sequence = max(0.0, 20.0 - min(20.0, seq_errors * 7.0))

    # Timing (15 pts) — incomplete / skipped steps suggest timing issues
    incomplete_ratio = (total_steps - completed) / total_steps
    timing = max(0.0, 15.0 * (1.0 - incomplete_ratio))

    # Safety (15 pts)
    safety_hits = sum(1 for e in events if e.severity == "safety")
    safety = max(0.0, 15.0 - min(15.0, safety_hits * 5.0))

    # Posture / stability proxy (10 pts) — few rule violations helps
    violations = sum(1 for e in events if e.event_type == "rule_violation")
    posture = max(0.0, 10.0 - min(10.0, violations * 0.5))

    raw = step_acc + sequence + timing + safety + posture
    total = round(min(100.0, raw), 2)
    return total, competency_label(total)
