from typing import Annotated, Optional

from fastapi import Depends, HTTPException, Request, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.auth.jwt import safe_decode
from app.config import get_settings
from app.db.session import get_db
from app.models.user import User
from app.services.user_sync import get_or_create_dev_user, upsert_user_from_jwt

security = HTTPBearer(auto_error=False)


def _token_from_request(
    request: Request,
    credentials: Annotated[Optional[HTTPAuthorizationCredentials], Depends(security)],
) -> Optional[str]:
    if credentials and credentials.scheme.lower() == "bearer":
        return credentials.credentials
    return request.headers.get("Authorization", "").removeprefix("Bearer ").strip() or None


def get_current_user_optional(
    request: Request,
    db: Annotated[Session, Depends(get_db)],
    credentials: Annotated[Optional[HTTPAuthorizationCredentials], Depends(security)],
) -> Optional[User]:
    settings = get_settings()
    if settings.dev_auth_bypass:
        return get_or_create_dev_user(db, settings)

    token = _token_from_request(request, credentials)
    if not token:
        return None
    payload = safe_decode(token)
    if not payload:
        return None
    return upsert_user_from_jwt(db, payload)


def get_current_user(
    user: Annotated[Optional[User], Depends(get_current_user_optional)],
) -> User:
    if user is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Not authenticated")
    return user


def require_roles(*allowed: str):
    def _dep(user: Annotated[User, Depends(get_current_user)]) -> User:
        if user.role not in allowed:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Insufficient role")
        return user

    return _dep


StudentUser = Annotated[User, Depends(require_roles("student", "instructor", "admin"))]
InstructorUser = Annotated[User, Depends(require_roles("instructor", "admin"))]
AdminUser = Annotated[User, Depends(require_roles("admin"))]
