from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Response

from app.deps import get_current_user
from app.models.user import User

router = APIRouter()


@router.get("/me")
def me(user: Annotated[User, Depends(get_current_user)]):
    return {
        "id": str(user.id),
        "name": user.name,
        "email": user.email,
        "role": user.role,
        "institution_id": str(user.institution_id) if user.institution_id else None,
    }


@router.post("/signup")
def auth_signup_stub():
    """Sign-up is handled by Supabase Auth; the API syncs the user on first authenticated request."""
    raise HTTPException(
        status_code=501,
        detail="Use Supabase Auth in the client. Send the issued JWT as Authorization: Bearer on API calls.",
    )


@router.post("/login")
def auth_login_stub():
    raise HTTPException(
        status_code=501,
        detail="Use Supabase Auth in the client. Send the issued JWT as Authorization: Bearer on API calls.",
    )


@router.post("/logout")
def auth_logout():
    """Client should clear stored tokens; no server session is kept for Supabase JWTs."""
    return Response(status_code=204)
