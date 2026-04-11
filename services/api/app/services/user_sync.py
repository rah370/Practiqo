import uuid
from typing import Any

from sqlalchemy.orm import Session

from app.auth.jwt import extract_display_name, extract_practiqo_role
from app.models.user import User


def upsert_user_from_jwt(db: Session, payload: dict[str, Any]) -> User:
    sub = payload.get("sub")
    if not sub:
        raise ValueError("JWT missing sub")
    user_id = uuid.UUID(str(sub))
    email = str(payload.get("email") or "").strip() or f"{user_id}@users.invalid"
    name = extract_display_name(payload, email)
    role = extract_practiqo_role(payload)

    user = db.get(User, user_id)
    if user is None:
        user = User(id=user_id, name=name, email=email, role=role)
        db.add(user)
    else:
        user.name = name
        user.email = email
        user.role = role
    db.commit()
    db.refresh(user)
    return user


def get_or_create_dev_user(db: Session, settings) -> User:
    uid = uuid.UUID(settings.dev_bypass_user_id)
    user = db.get(User, uid)
    if user is None:
        user = User(
            id=uid,
            name="Dev User",
            email=settings.dev_bypass_email,
            role=settings.dev_bypass_role,
        )
        db.add(user)
        db.commit()
        db.refresh(user)
    else:
        user.role = settings.dev_bypass_role
        db.commit()
        db.refresh(user)
    return user
