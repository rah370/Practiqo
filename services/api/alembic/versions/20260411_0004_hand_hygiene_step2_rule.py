"""timing rule for hand hygiene step 2 (dry hands)

Revision ID: 0004
Revises: 0003
"""

from typing import Sequence, Union

from alembic import op

revision: str = "0004"
down_revision: Union[str, None] = "0003"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

STEP2 = "a0000001-0000-4000-8000-000000000012"


def upgrade() -> None:
    op.execute(
        f"""
        INSERT INTO procedure_rules (id, step_id, rule_type, rule_config_json, error_message, severity)
        SELECT
            gen_random_uuid(),
            '{STEP2}'::uuid,
            'timing',
            '{{"min_duration_sec": 10, "min_pose_landmarks": 8, "min_avg_likelihood": 0.2}}'::jsonb,
            'Keep hands visible and still until dry',
            'warning'
        WHERE NOT EXISTS (
            SELECT 1 FROM procedure_rules WHERE step_id = '{STEP2}'::uuid
        );
        """
    )


def downgrade() -> None:
    op.execute(
        f"""
        DELETE FROM procedure_rules
        WHERE step_id = '{STEP2}'::uuid
          AND rule_type = 'timing'
          AND rule_config_json->>'min_duration_sec' = '10';
        """
    )
