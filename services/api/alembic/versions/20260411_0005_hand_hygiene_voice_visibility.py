"""voice_message on timing rules + landmark_visibility on step 1

Revision ID: 0005
Revises: 0004
"""

from typing import Sequence, Union

from alembic import op

revision: str = "0005"
down_revision: Union[str, None] = "0004"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

PROC_ID = "a0000001-0000-4000-8000-000000000001"


def upgrade() -> None:
    op.execute(
        f"""
        UPDATE procedure_rules r
        SET rule_config_json = r.rule_config_json
          || '{{"voice_message":"Rub all hand surfaces for twenty seconds"}}'::jsonb
        FROM procedure_steps s
        WHERE r.step_id = s.id
          AND s.procedure_id = '{PROC_ID}'::uuid
          AND s.step_order = 1
          AND r.rule_type = 'timing';

        UPDATE procedure_rules r
        SET rule_config_json = r.rule_config_json
          || '{{"voice_message":"Hold still in frame until your hands are dry"}}'::jsonb
        FROM procedure_steps s
        WHERE r.step_id = s.id
          AND s.procedure_id = '{PROC_ID}'::uuid
          AND s.step_order = 2
          AND r.rule_type = 'timing';

        INSERT INTO procedure_rules (id, step_id, rule_type, rule_config_json, error_message, severity)
        SELECT
            gen_random_uuid(),
            s.id,
            'landmark_visibility',
            '{{"min_count"\:12,"min_likelihood"\:0.22}}'::jsonb,
            'Stay fully in frame so we can track your form',
            'warning'
        FROM procedure_steps s
        WHERE s.procedure_id = '{PROC_ID}'::uuid
          AND s.step_order = 1
          AND NOT EXISTS (
            SELECT 1 FROM procedure_rules r2
            WHERE r2.step_id = s.id AND r2.rule_type = 'landmark_visibility'
          );
        """
    )


def downgrade() -> None:
    op.execute(
        f"""
        DELETE FROM procedure_rules r
        USING procedure_steps s
        WHERE r.step_id = s.id
          AND s.procedure_id = '{PROC_ID}'::uuid
          AND s.step_order = 1
          AND r.rule_type = 'landmark_visibility'
          AND r.rule_config_json->>'min_count' = '12';

        UPDATE procedure_rules r
        SET rule_config_json = r.rule_config_json - 'voice_message'
        FROM procedure_steps s
        WHERE r.step_id = s.id AND s.procedure_id = '{PROC_ID}'::uuid;
        """
    )
