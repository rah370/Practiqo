import uuid
from typing import Annotated, Any, Optional

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.deps import AdminUser
from app.models.audit_event import AuditEvent
from app.models.feedback_event import FeedbackEvent
from app.models.institution import Institution
from app.models.procedure import Procedure
from app.models.session import Session as PractiqoSession
from app.models.user import User
from app.schemas.procedure_import import ProcedureImportPayload, ProcedureMetadataPatch
from app.services.audit import log_audit_event
from app.services.procedure_admin import (
    import_procedure_from_dict,
    procedure_full_dict,
    replace_procedure_rules,
)

router = APIRouter()


# --- Analytics ---


@router.get("/analytics")
def analytics(
    db: Annotated[Session, Depends(get_db)],
    _user: AdminUser,
):
    users = db.scalar(select(func.count()).select_from(User)) or 0
    procedures = db.scalar(select(func.count()).select_from(Procedure)) or 0
    sessions = db.scalar(select(func.count()).select_from(PractiqoSession)) or 0
    completed = (
        db.scalar(
            select(func.count()).select_from(PractiqoSession).where(PractiqoSession.status == "completed")
        )
        or 0
    )
    avg_score = db.scalar(
        select(func.avg(PractiqoSession.overall_score)).where(PractiqoSession.overall_score.isnot(None))
    )
    violations = (
        db.scalar(
            select(func.count()).select_from(FeedbackEvent).where(FeedbackEvent.event_type == "rule_violation")
        )
        or 0
    )

    return {
        "users_total": users,
        "procedures_total": procedures,
        "sessions_total": sessions,
        "sessions_completed": completed,
        "overall_score_avg": round(float(avg_score), 2) if avg_score is not None else None,
        "rule_violation_events_total": violations,
    }


@router.get("/audit-events")
def list_audit_events(
    db: Annotated[Session, Depends(get_db)],
    _user: AdminUser,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0, le=10_000),
    action_prefix: Optional[str] = Query(
        default=None,
        max_length=128,
        description="If set, only events whose action starts with this string (e.g. admin. or student.)",
    ),
):
    q = select(AuditEvent).order_by(AuditEvent.created_at.desc())
    if action_prefix:
        q = q.where(AuditEvent.action.startswith(action_prefix.strip()))
    q = q.offset(offset).limit(limit)
    rows = db.scalars(q).all()
    return {
        "items": [
            {
                "id": str(r.id),
                "actor_user_id": str(r.actor_user_id) if r.actor_user_id else None,
                "action": r.action,
                "target_type": r.target_type,
                "target_id": r.target_id,
                "meta_json": r.meta_json,
                "created_at": r.created_at.isoformat() if r.created_at else None,
            }
            for r in rows
        ]
    }


# --- Institutions ---


@router.get("/institutions")
def list_institutions(
    db: Annotated[Session, Depends(get_db)],
    _user: AdminUser,
):
    rows = db.scalars(select(Institution).order_by(Institution.name)).all()
    return {
        "items": [
            {"id": str(i.id), "name": i.name, "type": i.type}
            for i in rows
        ]
    }


class InstitutionCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=255)
    type: str = Field(default="school", max_length=64)


@router.post("/institutions")
def create_institution(
    body: InstitutionCreate,
    db: Annotated[Session, Depends(get_db)],
    admin: AdminUser,
):
    inst = Institution(name=body.name.strip(), type=body.type.strip() or "school")
    db.add(inst)
    db.flush()
    log_audit_event(
        db,
        actor_user_id=admin.id,
        action="admin.institution.create",
        target_type="institution",
        target_id=str(inst.id),
        meta={"name": inst.name},
    )
    db.commit()
    db.refresh(inst)
    return {"id": str(inst.id), "name": inst.name, "type": inst.type}


# --- Users ---


@router.get("/users")
def list_users(
    db: Annotated[Session, Depends(get_db)],
    _user: AdminUser,
    role: Optional[str] = Query(default=None, description="Filter by role"),
):
    q = select(User).order_by(User.created_at.desc())
    if role:
        q = q.where(User.role == role)
    rows = db.scalars(q).all()
    return {
        "items": [
            {
                "id": str(u.id),
                "name": u.name,
                "email": u.email,
                "role": u.role,
                "institution_id": str(u.institution_id) if u.institution_id else None,
                "created_at": u.created_at.isoformat() if u.created_at else None,
            }
            for u in rows
        ]
    }


class UserPatch(BaseModel):
    name: Optional[str] = Field(default=None, max_length=255)
    email: Optional[EmailStr] = None
    role: Optional[str] = Field(default=None, max_length=32)
    institution_id: Optional[uuid.UUID] = None


@router.patch("/users/{user_id}")
def patch_user(
    user_id: uuid.UUID,
    body: UserPatch,
    db: Annotated[Session, Depends(get_db)],
    admin: AdminUser,
):
    u = db.get(User, user_id)
    if u is None:
        raise HTTPException(status_code=404, detail="User not found")
    patch = body.model_dump(exclude_unset=True)
    if "email" in patch and patch["email"] is not None:
        other = db.scalar(select(User).where(User.email == str(patch["email"]), User.id != user_id))
        if other is not None:
            raise HTTPException(status_code=409, detail="Email already in use")
        u.email = str(patch["email"])
    if "name" in patch and patch["name"] is not None:
        u.name = str(patch["name"]).strip()
    if "role" in patch and patch["role"] is not None:
        if patch["role"] not in ("student", "instructor", "admin"):
            raise HTTPException(status_code=400, detail="Invalid role")
        u.role = patch["role"]
    if "institution_id" in patch:
        iid = patch["institution_id"]
        if iid is not None and db.get(Institution, iid) is None:
            raise HTTPException(status_code=400, detail="Institution not found")
        u.institution_id = iid
    log_audit_event(
        db,
        actor_user_id=admin.id,
        action="admin.user.patch",
        target_type="user",
        target_id=str(user_id),
        meta={"fields": list(patch.keys())},
    )
    db.commit()
    db.refresh(u)
    return {
        "id": str(u.id),
        "name": u.name,
        "email": u.email,
        "role": u.role,
        "institution_id": str(u.institution_id) if u.institution_id else None,
    }


# --- Procedures (admin) ---


@router.get("/procedures")
def admin_list_procedures(
    db: Annotated[Session, Depends(get_db)],
    _user: AdminUser,
    status: Optional[str] = Query(default=None),
):
    q = select(Procedure).order_by(Procedure.name)
    if status:
        q = q.where(Procedure.status == status)
    rows = db.scalars(q).all()
    return {
        "items": [
            {
                "id": str(p.id),
                "name": p.name,
                "description": p.description or "",
                "difficulty": p.difficulty,
                "status": p.status,
                "version": p.version,
                "created_at": p.created_at.isoformat() if p.created_at else None,
            }
            for p in rows
        ]
    }


@router.get("/procedures/{procedure_id}")
def admin_get_procedure(
    procedure_id: uuid.UUID,
    db: Annotated[Session, Depends(get_db)],
    _user: AdminUser,
):
    out = procedure_full_dict(db, procedure_id)
    if out is None:
        raise HTTPException(status_code=404, detail="Procedure not found")
    return out


@router.patch("/procedures/{procedure_id}")
def admin_patch_procedure(
    procedure_id: uuid.UUID,
    body: ProcedureMetadataPatch,
    db: Annotated[Session, Depends(get_db)],
    admin: AdminUser,
):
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
        action="admin.procedure.patch",
        target_type="procedure",
        target_id=str(procedure_id),
        meta={"fields": list(patch.keys())},
    )
    db.commit()
    db.refresh(p)
    return {"id": str(p.id), "status": p.status, "version": p.version}


@router.post("/procedure/import")
def import_procedure(
    body: ProcedureImportPayload,
    db: Annotated[Session, Depends(get_db)],
    admin: AdminUser,
    activate: bool = Query(default=False, description="If true, status=active (publish)"),
):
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
        action="admin.procedure.import",
        target_type="procedure",
        target_id=str(proc.id),
        meta={"name": proc.name, "activate": activate},
    )
    db.commit()
    db.refresh(proc)
    return {"id": str(proc.id), "status": proc.status, "version": proc.version}


class RulesReplaceBody(BaseModel):
    steps: list[dict[str, Any]] = Field(..., description="Each item: step_order, rules[]")


@router.put("/procedure/{procedure_id}/rules")
def put_procedure_rules(
    procedure_id: uuid.UUID,
    body: RulesReplaceBody,
    db: Annotated[Session, Depends(get_db)],
    admin: AdminUser,
):
    try:
        n = replace_procedure_rules(db, procedure_id, body.steps, commit=False)
    except LookupError:
        raise HTTPException(status_code=404, detail="Procedure not found") from None
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e)) from e
    log_audit_event(
        db,
        actor_user_id=admin.id,
        action="admin.procedure.rules_replace",
        target_type="procedure",
        target_id=str(procedure_id),
        meta={"steps_updated": n},
    )
    db.commit()
    return {"ok": True, "steps_updated": n}
