from typing import Any, Optional

from pydantic import BaseModel, Field


class ProcedureImportPayload(BaseModel):
    """Aligned with packages/procedure-schema; rules may use rule_config or rule_config_json."""

    model_config = {"extra": "allow"}

    name: str = Field(..., min_length=1)
    description: Optional[str] = None
    difficulty: str = "beginner"
    version: int = 1
    steps: list[dict[str, Any]]


class ProcedureMetadataPatch(BaseModel):
    name: Optional[str] = Field(default=None, max_length=255)
    description: Optional[str] = None
    difficulty: Optional[str] = Field(default=None, max_length=32)
    status: Optional[str] = Field(default=None, max_length=32)
    version: Optional[int] = Field(default=None, ge=1)
