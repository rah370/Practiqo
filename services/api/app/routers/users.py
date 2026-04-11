import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.deps import StudentUser
from app.models.session import Session as PractiqoSession
from app.models.user import User
from app.services.access import can_instructor_access_student

router = APIRouter()


def _session_item(s: PractiqoSession) -> dict:
    return {
        "id": str(s.id),
        "procedure_id": str(s.procedure_id),
        "status": s.status,
        "started_at": s.started_at.isoformat() if s.started_at else None,
        "ended_at": s.ended_at.isoformat() if s.ended_at else None,
        "overall_score": float(s.overall_score) if s.overall_score is not None else None,
        "competency_level": s.competency_level,
    }


@router.get("/me/sessions")
def my_sessions(
    db: Annotated[Session, Depends(get_db)],
    user: StudentUser,
):
    q = (
        select(PractiqoSession)
        .where(PractiqoSession.user_id == user.id)
        .order_by(PractiqoSession.started_at.desc())
    )
    rows = db.scalars(q).all()
    return {"items": [_session_item(s) for s in rows]}


@router.get("/{user_id}/sessions")
def list_user_sessions(
    user_id: uuid.UUID,
    db: Annotated[Session, Depends(get_db)],
    current: StudentUser,
):
    if current.id != user_id:
        if current.role == "admin":
            pass
        elif current.role == "instructor":
            if not can_instructor_access_student(db, current, user_id):
                raise HTTPException(status_code=403, detail="Cannot view other users' sessions")
        else:
            raise HTTPException(status_code=403, detail="Cannot view other users' sessions")
    target = db.get(User, user_id)
    if target is None:
        raise HTTPException(status_code=404, detail="User not found")
    q = (
        select(PractiqoSession)
        .where(PractiqoSession.user_id == user_id)
        .order_by(PractiqoSession.started_at.desc())
    )
    rows = db.scalars(q).all()
    return {"items": [_session_item(s) for s in rows]}
