from typing import Annotated

from fastapi import APIRouter, Depends
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.deps import AdminUser
from app.models.procedure import Procedure
from app.models.session import Session as PractiqoSession
from app.models.user import User

router = APIRouter()


@router.get("/analytics")
def analytics(
    db: Annotated[Session, Depends(get_db)],
    _user: AdminUser,
):
    users = db.scalar(select(func.count()).select_from(User)) or 0
    procedures = db.scalar(select(func.count()).select_from(Procedure)) or 0
    sessions = db.scalar(select(func.count()).select_from(PractiqoSession)) or 0
    return {
        "users_total": users,
        "procedures_total": procedures,
        "sessions_total": sessions,
    }
