import uuid
from datetime import datetime, timezone
from typing import Annotated, Optional

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.config import get_settings
from app.db.session import get_db
from app.deps import StudentUser
from app.models.feedback_event import FeedbackEvent
from app.models.procedure import Procedure
from app.models.session import Session as PractiqoSession
from app.models.session_step import SessionStep
from app.services.audit import log_audit_event
from app.services.rate_limit import allow_message
from app.services.rule_engine import process_landmark_frame
from app.services.scoring import finalize_session_scores
from app.services.session_report import build_session_report_dict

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
    log_audit_event(
        db,
        actor_user_id=user.id,
        action="student.session.start",
        target_type="session",
        target_id=str(sess.id),
        meta={"procedure_id": str(body.procedure_id)},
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


@router.get("/{session_id}")
def get_session(
    session_id: uuid.UUID,
    db: Annotated[Session, Depends(get_db)],
    user: StudentUser,
):
    sess = db.get(PractiqoSession, session_id)
    if sess is None or sess.user_id != user.id:
        raise HTTPException(status_code=404, detail="Session not found")
    return {
        "id": str(sess.id),
        "procedure_id": str(sess.procedure_id),
        "status": sess.status,
        "started_at": sess.started_at.isoformat() if sess.started_at else None,
        "ended_at": sess.ended_at.isoformat() if sess.ended_at else None,
        "overall_score": float(sess.overall_score) if sess.overall_score is not None else None,
        "competency_level": sess.competency_level,
    }


@router.delete("/{session_id}")
def delete_session(
    session_id: uuid.UUID,
    db: Annotated[Session, Depends(get_db)],
    user: StudentUser,
):
    sess = db.get(PractiqoSession, session_id)
    if sess is None or sess.user_id != user.id:
        raise HTTPException(status_code=404, detail="Session not found")
    log_audit_event(
        db,
        actor_user_id=user.id,
        action="student.session.delete",
        target_type="session",
        target_id=str(session_id),
        meta=None,
    )
    db.delete(sess)
    db.commit()
    return {"ok": True, "id": str(session_id)}


class ClientFeedbackBody(BaseModel):
    event_type: str = Field(..., max_length=64)
    message: str = Field(..., min_length=1, max_length=4000)
    timestamp_ms: int
    severity: str = Field(default="info", max_length=32)
    step_id: Optional[uuid.UUID] = None


@router.post("/{session_id}/feedback")
def post_client_feedback(
    session_id: uuid.UUID,
    body: ClientFeedbackBody,
    db: Annotated[Session, Depends(get_db)],
    user: StudentUser,
):
    """Record client-originated feedback (e.g. TTS played, manual marker)."""
    sess = db.get(PractiqoSession, session_id)
    if sess is None or sess.user_id != user.id:
        raise HTTPException(status_code=404, detail="Session not found")
    db.add(
        FeedbackEvent(
            session_id=session_id,
            step_id=body.step_id,
            event_type=body.event_type,
            message=body.message,
            timestamp_ms=body.timestamp_ms,
            severity=body.severity,
        )
    )
    db.commit()
    return {"ok": True}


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
    if sess.overall_score is None:
        score, label = finalize_session_scores(db, sess.id)
        sess.overall_score = score
        sess.competency_level = label
    log_audit_event(
        db,
        actor_user_id=user.id,
        action="student.session.complete",
        target_type="session",
        target_id=str(session_id),
        meta={"overall_score": float(sess.overall_score) if sess.overall_score is not None else None},
    )
    db.commit()
    db.refresh(sess)
    return {
        "id": str(sess.id),
        "status": sess.status,
        "ended_at": sess.ended_at.isoformat() if sess.ended_at else None,
        "overall_score": float(sess.overall_score) if sess.overall_score is not None else None,
        "competency_level": sess.competency_level,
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
    payload = build_session_report_dict(db, session_id)
    if payload is None:
        raise HTTPException(status_code=404, detail="Session not found")
    return payload


class FrameEventBody(BaseModel):
    timestamp_ms: int
    pose_landmarks: Optional[list] = None
    hands_landmarks: Optional[list] = None


@router.post("/{session_id}/frame-event")
def frame_event(
    request: Request,
    session_id: uuid.UUID,
    body: FrameEventBody,
    db: Annotated[Session, Depends(get_db)],
    user: StudentUser,
):
    """REST fallback for landmark batches (prefer WebSocket for live streams)."""
    settings = get_settings()
    if settings.frame_event_rate_per_second > 0:
        client_host = request.client.host if request.client else "unknown"
        key = f"frame:{client_host}"
        if not allow_message(key, settings.frame_event_rate_per_second):
            raise HTTPException(status_code=429, detail="Too many frame events; slow down or use WebSocket")
    sess = db.get(PractiqoSession, session_id)
    if sess is None or sess.user_id != user.id:
        raise HTTPException(status_code=404, detail="Session not found")
    engine = process_landmark_frame(
        db,
        sess,
        body.timestamp_ms,
        body.pose_landmarks if isinstance(body.pose_landmarks, list) else [],
        body.hands_landmarks if isinstance(body.hands_landmarks, list) else [],
    )
    db.refresh(sess)
    return {"ok": True, "received_ms": body.timestamp_ms, "engine": engine}
