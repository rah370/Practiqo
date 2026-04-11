"""Institution and role-based access helpers."""

from __future__ import annotations

import uuid
from typing import Optional

from sqlalchemy.orm import Session

from app.models.session import Session as PractiqoSession
from app.models.user import User


def institution_match(a: Optional[uuid.UUID], b: Optional[uuid.UUID]) -> bool:
    if a is None or b is None:
        return False
    return a == b


def can_admin(user: User) -> bool:
    return user.role == "admin"


def can_instructor_access_student(db: Session, instructor: User, student_id: uuid.UUID) -> bool:
    if instructor.role == "admin":
        return True
    if instructor.role not in ("instructor", "admin"):
        return False
    student = db.get(User, student_id)
    if student is None or student.role != "student":
        return False
    return institution_match(instructor.institution_id, student.institution_id)


def can_instructor_access_session(db: Session, instructor: User, session: PractiqoSession) -> bool:
    if instructor.role == "admin":
        return True
    owner = db.get(User, session.user_id)
    if owner is None:
        return False
    return institution_match(instructor.institution_id, owner.institution_id)
