from __future__ import annotations

import uuid
from datetime import datetime
from typing import Optional

from sqlalchemy import DateTime, ForeignKey, Integer, String, Text, UniqueConstraint, func
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base


class ProcedureStep(Base):
    __tablename__ = "procedure_steps"
    __table_args__ = (UniqueConstraint("procedure_id", "step_order", name="uq_procedure_step_order"),)

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    procedure_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("procedures.id", ondelete="CASCADE"), nullable=False, index=True
    )
    step_order: Mapped[int] = mapped_column(Integer, nullable=False)
    step_name: Mapped[str] = mapped_column(String(255), nullable=False)
    instruction_text: Mapped[str] = mapped_column(Text, nullable=False)
    voice_prompt: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    timeout_seconds: Mapped[Optional[float]] = mapped_column(nullable=True)
    score_weight: Mapped[float] = mapped_column(nullable=False, default=1.0)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    procedure: Mapped["Procedure"] = relationship("Procedure", back_populates="steps")
    rules: Mapped[list["ProcedureRule"]] = relationship("ProcedureRule", back_populates="step")
    session_steps: Mapped[list["SessionStep"]] = relationship("SessionStep", back_populates="step")
    feedback_events: Mapped[list["FeedbackEvent"]] = relationship("FeedbackEvent", back_populates="step")
