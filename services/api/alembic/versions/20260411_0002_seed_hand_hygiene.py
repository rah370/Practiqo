"""seed hand hygiene procedure

Revision ID: 0002
Revises: 0001
"""

from typing import Sequence, Union

from alembic import op

revision: str = "0002"
down_revision: Union[str, None] = "0001"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

PROC_ID = "a0000001-0000-4000-8000-000000000001"
STEP1 = "a0000001-0000-4000-8000-000000000011"
STEP2 = "a0000001-0000-4000-8000-000000000012"


def upgrade() -> None:
    op.execute(
        f"""
        INSERT INTO procedures (id, name, description, difficulty, status, version)
        VALUES (
            '{PROC_ID}'::uuid,
            'Hand hygiene',
            'WHO-style hand rub sequence (demo).',
            'beginner',
            'active',
            1
        );
        INSERT INTO procedure_steps
        (id, procedure_id, step_order, step_name, instruction_text, voice_prompt, timeout_seconds, score_weight)
        VALUES
        (
            '{STEP1}'::uuid,
            '{PROC_ID}'::uuid,
            1,
            'Apply rub',
            'Apply hand rub and cover all surfaces.',
            'Rub palms together',
            120,
            50
        ),
        (
            '{STEP2}'::uuid,
            '{PROC_ID}'::uuid,
            2,
            'Dry hands',
            'Allow hands to dry completely before continuing.',
            'Hold still until dry',
            60,
            50
        );
        INSERT INTO procedure_rules (id, step_id, rule_type, rule_config_json, error_message, severity)
        VALUES (
            gen_random_uuid(),
            '{STEP1}'::uuid,
            'timing',
            '{{"min_duration_sec": 20}}'::jsonb,
            'Rub long enough to cover surfaces',
            'warning'
        );
        """
    )


def downgrade() -> None:
    op.execute(
        f"""
        DELETE FROM procedure_rules WHERE step_id IN ('{STEP1}'::uuid, '{STEP2}'::uuid);
        DELETE FROM procedure_steps WHERE procedure_id = '{PROC_ID}'::uuid;
        DELETE FROM procedures WHERE id = '{PROC_ID}'::uuid;
        """
    )
