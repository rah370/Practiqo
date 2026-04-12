"""Append-only audit trail for instructor and admin actions."""

from __future__ import annotations

import uuid
from typing import Any, Optional

from sqlalchemy.orm import Session

from app.models.audit_event import AuditEvent


def log_audit_event(
    db: Session,
    *,
    actor_user_id: Optional[uuid.UUID],
    action: str,
    target_type: Optional[str] = None,
    target_id: Optional[str] = None,
    meta: Optional[dict[str, Any]] = None,
) -> None:
    db.add(
        AuditEvent(
            actor_user_id=actor_user_id,
            action=action,
            target_type=target_type,
            target_id=target_id,
            meta_json=meta if isinstance(meta, dict) else {},
        )
    )
