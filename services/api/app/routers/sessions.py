import uuid
from datetime import datetime, timezone
from typing import Annotated, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.db.session import get_db
from app.deps import StudentUser
from app.models.feedback_event import FeedbackEvent
from app.models.procedure import Procedure
from app.models.session import Session as PractiqoSession
from app.models.session_step import SessionStep

router = APIRouter()


class SessionStartBody(BaseModel):
    procedure_id: uuid.UUID = Field(..., description="Procedure UUID")


@router.post("/start")
def start_session(
    body: SessionStartBody,
    db: Annotated[Session, Depends(get_db)],
    user: StudentUser,
):
    proc = db.scalar(
        select(Procedure)
        .options(selectinload(Procedure.steps))
        .where(Procedure.id == body.procedure_id, Procedure.status == "active")
    )
    if proc is None:
        raise HTTPException(status_code=404, detail="Procedure not found or inactive")
    sess = PractiqoSession(user_id=user.id, procedure_id=body.procedure_id, status="in_progress")
    db.add(sess)
    db.flush()
    for step in sorted(proc.steps, key=lambda s: s.step_order):
        db.add(
            SessionStep(
                session_id=sess.id,
                step_id=step.id,
                status="pending",
            )
        )
    db.commit()
    db.refresh(sess)
    return {
        "id": str(sess.id),
        "user_id": str(sess.user_id),
        "procedure_id": str(sess.procedure_id),
        "status": sess.status,
        "started_at": sess.started_at.isoformat() if sess.started_at else None,
        "ended_at": None,
    }


@router.post("/{session_id}/complete")
def complete_session(
    session_id: uuid.UUID,
    db: Annotated[Session, Depends(get_db)],
    user: StudentUser,
):
    sess = db.get(PractiqoSession, session_id)
    if sess is None or sess.user_id != user.id:
        raise HTTPException(status_code=404, detail="Session not found")
    sess.status = "completed"
    sess.ended_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(sess)
    return {
        "id": str(sess.id),
        "status": sess.status,
        "ended_at": sess.ended_at.isoformat() if sess.ended_at else None,
        "overall_score": float(sess.overall_score) if sess.overall_score is not None else None,
    }


@router.get("/{session_id}/report")
def session_report(
    session_id: uuid.UUID,
    db: Annotated[Session, Depends(get_db)],
    user: StudentUser,
):
    sess = db.get(PractiqoSession, session_id)
    if sess is None or sess.user_id != user.id:
        raise HTTPException(status_code=404, detail="Session not found")
    steps = db.scalars(select(SessionStep).where(SessionStep.session_id == session_id)).all()
    events = db.scalars(
        select(FeedbackEvent).where(FeedbackEvent.session_id == session_id).order_by(FeedbackEvent.timestamp_ms)
    ).all()
    return {
        "session": {
            "id": str(sess.id),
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
        "competency_level": None,
    }


class FrameEventBody(BaseModel):
    timestamp_ms: int
    pose_landmarks: Optional[list] = None
    hands_landmarks: Optional[list] = None


@router.post("/{session_id}/frame-event")
def frame_event(
    session_id: uuid.UUID,
    body: FrameEventBody,
    db: Annotated[Session, Depends(get_db)],
    user: StudentUser,
):
    """REST fallback for landmark batches (prefer WebSocket for live streams)."""
    sess = db.get(PractiqoSession, session_id)
    if sess is None or sess.user_id != user.id:
        raise HTTPException(status_code=404, detail="Session not found")
    return {"ok": True, "received_ms": body.timestamp_ms}
