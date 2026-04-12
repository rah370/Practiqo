import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.deps import InstructorUser
from app.models.feedback_event import FeedbackEvent
from app.models.instructor_note import InstructorNote
from app.models.session import Session as PractiqoSession
from app.models.user import User
from app.services.access import can_instructor_access_session, can_instructor_access_student
from app.services.audit import log_audit_event
from app.services.session_report import build_session_report_dict

router = APIRouter()


@router.get("/metrics")
def instructor_metrics(
    db: Annotated[Session, Depends(get_db)],
    user: InstructorUser,
):
    """Score trends, averages, and common rule_violation messages for accessible students."""
    q = (
        select(PractiqoSession)
        .join(User, PractiqoSession.user_id == User.id)
        .where(User.role == "student")
    )
    if user.role == "instructor":
        if user.institution_id is None:
            return {
                "session_count": 0,
                "completed_count": 0,
                "avg_overall_score": None,
                "score_trend": [],
                "common_errors": [],
            }
        q = q.where(User.institution_id == user.institution_id)

    sessions = db.scalars(q.order_by(PractiqoSession.started_at.desc()).limit(2000)).all()
    scores = [float(s.overall_score) for s in sessions if s.overall_score is not None]
    avg = round(sum(scores) / len(scores), 2) if scores else None

    trend: list[dict] = []
    for s in sessions:
        if s.status == "completed" and s.overall_score is not None and s.ended_at is not None:
            trend.append(
                {
                    "session_id": str(s.id),
                    "ended_at": s.ended_at.isoformat(),
                    "score": float(s.overall_score),
                }
            )
        if len(trend) >= 30:
            break

    sids = [s.id for s in sessions[:800]]
    common_errors: list[dict] = []
    if sids:
        rows = db.execute(
            select(FeedbackEvent.message, func.count())
            .where(
                FeedbackEvent.session_id.in_(sids),
                FeedbackEvent.event_type == "rule_violation",
            )
            .group_by(FeedbackEvent.message)
            .order_by(func.count().desc())
            .limit(10)
        ).all()
        common_errors = [{"message": str(r[0]), "count": int(r[1])} for r in rows if r[0]]

    return {
        "session_count": len(sessions),
        "completed_count": sum(1 for s in sessions if s.status == "completed"),
        "avg_overall_score": avg,
        "score_trend": trend,
        "common_errors": common_errors,
    }


@router.get("/students")
def list_students(
    db: Annotated[Session, Depends(get_db)],
    user: InstructorUser,
):
    q = select(User).where(User.role == "student").order_by(User.name)
    if user.role == "instructor":
        if user.institution_id is None:
            return {"items": []}
        q = q.where(User.institution_id == user.institution_id)
    rows = db.scalars(q).all()
    return {
        "items": [
            {
                "id": str(u.id),
                "name": u.name,
                "email": u.email,
                "institution_id": str(u.institution_id) if u.institution_id else None,
            }
            for u in rows
        ]
    }


@router.get("/student/{student_id}/attempts")
def student_attempts(
    student_id: str,
    db: Annotated[Session, Depends(get_db)],
    user: InstructorUser,
):
    try:
        sid = uuid.UUID(student_id)
    except ValueError as e:
        raise HTTPException(status_code=400, detail="Invalid student id") from e
    if not can_instructor_access_student(db, user, sid):
        raise HTTPException(status_code=403, detail="Cannot access this student")
    q = (
        select(PractiqoSession)
        .where(PractiqoSession.user_id == sid)
        .order_by(PractiqoSession.started_at.desc())
    )
    rows = db.scalars(q).all()
    return {
        "items": [
            {
                "id": str(s.id),
                "procedure_id": str(s.procedure_id),
                "status": s.status,
                "started_at": s.started_at.isoformat() if s.started_at else None,
                "ended_at": s.ended_at.isoformat() if s.ended_at else None,
                "overall_score": float(s.overall_score) if s.overall_score is not None else None,
                "competency_level": s.competency_level,
            }
            for s in rows
        ]
    }


@router.get("/sessions/{session_id}")
def instructor_session_detail(
    session_id: uuid.UUID,
    db: Annotated[Session, Depends(get_db)],
    user: InstructorUser,
):
    sess = db.get(PractiqoSession, session_id)
    if sess is None:
        raise HTTPException(status_code=404, detail="Session not found")
    if not can_instructor_access_session(db, user, sess):
        raise HTTPException(status_code=403, detail="Cannot access this session")
    owner = db.get(User, sess.user_id)
    report = build_session_report_dict(db, session_id)
    if report is None:
        raise HTTPException(status_code=404, detail="Session not found")
    notes = db.scalars(
        select(InstructorNote).where(InstructorNote.session_id == session_id).order_by(InstructorNote.created_at)
    ).all()
    report["student"] = (
        {
            "id": str(owner.id),
            "name": owner.name,
            "email": owner.email,
        }
        if owner
        else None
    )
    report["instructor_notes"] = [
        {
            "id": str(n.id),
            "instructor_id": str(n.instructor_id),
            "note": n.note,
            "created_at": n.created_at.isoformat() if n.created_at else None,
        }
        for n in notes
    ]
    return report


class NoteCreate(BaseModel):
    note: str = Field(..., min_length=1)


@router.post("/session/{session_id}/note")
def add_note(
    session_id: str,
    body: NoteCreate,
    db: Annotated[Session, Depends(get_db)],
    user: InstructorUser,
):
    try:
        sid = uuid.UUID(session_id)
    except ValueError as e:
        raise HTTPException(status_code=400, detail="Invalid session id") from e
    sess = db.get(PractiqoSession, sid)
    if sess is None:
        raise HTTPException(status_code=404, detail="Session not found")
    if not can_instructor_access_session(db, user, sess):
        raise HTTPException(status_code=403, detail="Cannot access this session")
    n = InstructorNote(session_id=sid, instructor_id=user.id, note=body.note)
    db.add(n)
    db.flush()
    log_audit_event(
        db,
        actor_user_id=user.id,
        action="instructor.session.note",
        target_type="session",
        target_id=str(sid),
        meta={"note_len": len(body.note)},
    )
    db.commit()
    db.refresh(n)
    return {"id": str(n.id), "created_at": n.created_at.isoformat() if n.created_at else None}
