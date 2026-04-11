from typing import Any, Optional

from jose import JWTError, jwt

from app.config import get_settings


def decode_supabase_access_token(token: str) -> dict[str, Any]:
    settings = get_settings()
    if not settings.supabase_jwt_secret:
        raise ValueError("SUPABASE_JWT_SECRET is not configured")
    return jwt.decode(
        token,
        settings.supabase_jwt_secret,
        algorithms=["HS256"],
        audience=settings.supabase_jwt_audience,
    )


def extract_practiqo_role(payload: dict[str, Any]) -> str:
    meta = payload.get("user_metadata") or {}
    app_meta = payload.get("app_metadata") or {}
    role = meta.get("practiqo_role") or app_meta.get("practiqo_role")
    if isinstance(role, str) and role in ("student", "instructor", "admin"):
        return role
    return "student"


def extract_display_name(payload: dict[str, Any], email: str) -> str:
    meta = payload.get("user_metadata") or {}
    name = meta.get("full_name") or meta.get("name")
    if isinstance(name, str) and name.strip():
        return name.strip()
    return email.split("@")[0] if email else "User"


def safe_decode(token: str) -> Optional[dict[str, Any]]:
    try:
        return decode_supabase_access_token(token)
    except (JWTError, ValueError):
        return None
