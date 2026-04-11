import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.db.session import get_db
from app.deps import StudentUser
from app.models.procedure import Procedure
from app.models.procedure_step import ProcedureStep

router = APIRouter()


def _procedure_summary(p: Procedure) -> dict:
    return {
        "id": str(p.id),
        "name": p.name,
        "description": p.description or "",
        "difficulty": p.difficulty,
        "status": p.status,
        "version": p.version,
        "created_at": p.created_at.isoformat() if p.created_at else None,
    }


def _step_out(s: ProcedureStep) -> dict:
    return {
        "id": str(s.id),
        "step_order": s.step_order,
        "step_name": s.step_name,
        "instruction_text": s.instruction_text,
        "voice_prompt": s.voice_prompt,
        "timeout_seconds": s.timeout_seconds,
        "score_weight": float(s.score_weight),
    }


@router.get("")
def list_procedures(
    db: Annotated[Session, Depends(get_db)],
    _user: StudentUser,
):
    rows = db.scalars(select(Procedure).where(Procedure.status == "active").order_by(Procedure.name)).all()
    return {"items": [_procedure_summary(p) for p in rows]}


@router.get("/{procedure_id}")
def get_procedure(
    procedure_id: uuid.UUID,
    db: Annotated[Session, Depends(get_db)],
    _user: StudentUser,
):
    p = db.scalar(
        select(Procedure)
        .options(selectinload(Procedure.steps))
        .where(Procedure.id == procedure_id)
    )
    if p is None:
        raise HTTPException(status_code=404, detail="Procedure not found")
    out = _procedure_summary(p)
    out["steps"] = [_step_out(s) for s in sorted(p.steps, key=lambda x: x.step_order)]
    return out
