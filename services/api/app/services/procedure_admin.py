"""Admin-side procedure import and rule updates."""

from __future__ import annotations

import uuid
from typing import Any

from sqlalchemy import delete, select
from sqlalchemy.orm import Session, selectinload

from app.models.procedure import Procedure
from app.models.procedure_rule import ProcedureRule
from app.models.procedure_step import ProcedureStep


def _rule_row(step_id: uuid.UUID, ru: dict[str, Any]) -> ProcedureRule:
    cfg = ru.get("rule_config_json") or ru.get("rule_config") or {}
    if not isinstance(cfg, dict):
        cfg = {}
    return ProcedureRule(
        step_id=step_id,
        rule_type=str(ru["rule_type"]),
        rule_config_json=cfg,
        error_message=ru.get("error_message"),
        severity=str(ru.get("severity") or "warning"),
    )


def import_procedure_from_dict(
    db: Session,
    data: dict[str, Any],
    *,
    activate: bool = False,
    commit: bool = True,
) -> Procedure:
    name = (data.get("name") or "").strip()
    if not name:
        raise ValueError("name is required")
    steps_raw = data.get("steps")
    if not isinstance(steps_raw, list) or len(steps_raw) < 1:
        raise ValueError("steps must be a non-empty array")

    difficulty = str(data.get("difficulty") or "beginner")
    version = int(data.get("version") or 1)
    description = (data.get("description") or "").strip() or None
    status = "active" if activate else "draft"

    proc = Procedure(
        name=name,
        description=description,
        difficulty=difficulty,
        status=status,
        version=version,
    )
    db.add(proc)
    db.flush()

    for st in sorted(steps_raw, key=lambda s: int(s.get("step_order", 0))):
        if not isinstance(st, dict):
            raise ValueError("each step must be an object")
        ps = ProcedureStep(
            procedure_id=proc.id,
            step_order=int(st["step_order"]),
            step_name=str(st["step_name"]),
            instruction_text=str(st["instruction_text"]),
            voice_prompt=st.get("voice_prompt"),
            timeout_seconds=st.get("timeout_seconds"),
            score_weight=float(st.get("score_weight", 1.0)),
        )
        db.add(ps)
        db.flush()
        rules = st.get("rules") or []
        if not isinstance(rules, list):
            raise ValueError("step.rules must be an array")
        for ru in rules:
            if not isinstance(ru, dict) or "rule_type" not in ru:
                raise ValueError("each rule needs rule_type")
            db.add(_rule_row(ps.id, ru))

    if commit:
        db.commit()
        db.refresh(proc)
    else:
        db.flush()
        db.refresh(proc)
    return proc


def replace_procedure_rules(
    db: Session,
    procedure_id: uuid.UUID,
    steps_payload: list[dict[str, Any]],
    *,
    commit: bool = True,
) -> int:
    """Replace rules for each step matched by step_order. Returns number of steps updated."""
    proc = db.scalar(
        select(Procedure)
        .options(selectinload(Procedure.steps))
        .where(Procedure.id == procedure_id)
    )
    if proc is None:
        raise LookupError("procedure not found")

    by_order = {s.step_order: s for s in proc.steps}
    updated = 0
    for block in steps_payload:
        if not isinstance(block, dict):
            raise ValueError("each steps[] entry must be an object")
        order = int(block.get("step_order", -1))
        if order not in by_order:
            raise ValueError(f"no step with step_order={order} on this procedure")
        step = by_order[order]
        rules = block.get("rules")
        if not isinstance(rules, list):
            raise ValueError("rules must be an array")
        db.execute(delete(ProcedureRule).where(ProcedureRule.step_id == step.id))
        for ru in rules:
            if not isinstance(ru, dict) or "rule_type" not in ru:
                raise ValueError("each rule needs rule_type")
            db.add(_rule_row(step.id, ru))
        updated += 1
    if commit:
        db.commit()
    else:
        db.flush()
    return updated


def procedure_full_dict(db: Session, procedure_id: uuid.UUID) -> dict[str, Any] | None:
    p = db.scalar(
        select(Procedure)
        .options(selectinload(Procedure.steps).selectinload(ProcedureStep.rules))
        .where(Procedure.id == procedure_id)
    )
    if p is None:
        return None
    steps_out = []
    for s in sorted(p.steps, key=lambda x: x.step_order):
        steps_out.append(
            {
                "id": str(s.id),
                "step_order": s.step_order,
                "step_name": s.step_name,
                "instruction_text": s.instruction_text,
                "voice_prompt": s.voice_prompt,
                "timeout_seconds": s.timeout_seconds,
                "score_weight": float(s.score_weight),
                "rules": [
                    {
                        "id": str(r.id),
                        "rule_type": r.rule_type,
                        "rule_config_json": r.rule_config_json,
                        "error_message": r.error_message,
                        "severity": r.severity,
                    }
                    for r in sorted(s.rules, key=lambda x: str(x.id))
                ],
            }
        )
    return {
        "id": str(p.id),
        "name": p.name,
        "description": p.description or "",
        "difficulty": p.difficulty,
        "status": p.status,
        "version": p.version,
        "created_at": p.created_at.isoformat() if p.created_at else None,
        "steps": steps_out,
    }
