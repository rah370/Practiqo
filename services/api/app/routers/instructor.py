import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.deps import InstructorUser
from app.models.instructor_note import InstructorNote
from app.models.session import Session as PractiqoSession
from app.models.user import User
from app.services.access import can_instructor_access_session, can_instructor_access_student
from app.services.session_report import build_session_report_dict

router = APIRouter()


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
    db.commit()
    db.refresh(n)
    return {"id": str(n.id), "created_at": n.created_at.isoformat() if n.created_at else None}
