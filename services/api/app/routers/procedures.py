import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.db.session import get_db
from app.deps import AdminUser, StudentUser
from app.models.procedure import Procedure
from app.models.procedure_step import ProcedureStep
from app.schemas.procedure_import import ProcedureImportPayload, ProcedureMetadataPatch
from app.services.audit import log_audit_event
from app.services.procedure_admin import import_procedure_from_dict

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


@router.post("")
def create_procedure(
    body: ProcedureImportPayload,
    db: Annotated[Session, Depends(get_db)],
    admin: AdminUser,
    activate: bool = Query(default=True, description="Publish as active (default true)"),
):
    """Spec: POST /procedures — admin-only; same payload shape as /admin/procedure/import."""
    try:
        proc = import_procedure_from_dict(
            db,
            {
                "name": body.name,
                "description": body.description,
                "difficulty": body.difficulty,
                "version": body.version,
                "steps": body.steps,
            },
            activate=activate,
            commit=False,
        )
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e)) from e
    log_audit_event(
        db,
        actor_user_id=admin.id,
        action="admin.procedure.create",
        target_type="procedure",
        target_id=str(proc.id),
        meta={"name": proc.name, "activate": activate, "via": "POST /procedures"},
    )
    db.commit()
    db.refresh(proc)
    return {"id": str(proc.id), "status": proc.status, "version": proc.version}


@router.put("/{procedure_id}")
def put_procedure(
    procedure_id: uuid.UUID,
    body: ProcedureMetadataPatch,
    db: Annotated[Session, Depends(get_db)],
    admin: AdminUser,
):
    """Spec: PUT /procedures/{id} — admin metadata update (partial fields allowed)."""
    p = db.get(Procedure, procedure_id)
    if p is None:
        raise HTTPException(status_code=404, detail="Procedure not found")
    patch = body.model_dump(exclude_unset=True)
    if "name" in patch and patch["name"] is not None:
        p.name = str(patch["name"]).strip()
    if "description" in patch:
        p.description = patch["description"]
    if "difficulty" in patch and patch["difficulty"] is not None:
        p.difficulty = patch["difficulty"]
    if "status" in patch and patch["status"] is not None:
        if patch["status"] not in ("draft", "active", "archived"):
            raise HTTPException(status_code=400, detail="Invalid status")
        p.status = patch["status"]
    if "version" in patch and patch["version"] is not None:
        p.version = patch["version"]
    log_audit_event(
        db,
        actor_user_id=admin.id,
        action="admin.procedure.put",
        target_type="procedure",
        target_id=str(procedure_id),
        meta={"fields": list(patch.keys()), "via": "PUT /procedures/{id}"},
    )
    db.commit()
    db.refresh(p)
    return {"id": str(p.id), "status": p.status, "version": p.version}
