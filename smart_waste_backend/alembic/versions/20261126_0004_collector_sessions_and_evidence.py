"""Add revocable Collector sessions and collection evidence/idempotency fields.

Revision ID: 20261126_0004
Revises: 20261118_0003
Create Date: 2026-11-26
"""

from alembic import op
import sqlalchemy as sa


revision = "20261126_0004"
down_revision = "20261118_0003"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "collector_sessions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("member_id", sa.Uuid(), nullable=False),
        sa.Column("token_hash", sa.String(length=64), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("last_seen_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(
            ["member_id"], ["collection_team_members.id"],
            name="fk_collector_sessions_member_id_collection_team_members",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_collector_sessions"),
        sa.UniqueConstraint("token_hash", name="uq_collector_sessions_token_hash"),
    )
    op.create_index(
        "ix_collector_sessions_member_expiry",
        "collector_sessions",
        ["member_id", "expires_at"],
    )

    op.add_column("report_assignments", sa.Column("completion_note", sa.String(length=200), nullable=True))
    op.add_column("report_assignments", sa.Column("completion_photo_path", sa.Text(), nullable=True))
    op.add_column("report_assignments", sa.Column("completion_photo_sha256", sa.String(length=64), nullable=True))
    op.add_column("report_assignments", sa.Column("completion_request_key", sa.Uuid(), nullable=True))
    op.add_column("report_assignments", sa.Column("completion_request_hash", sa.String(length=64), nullable=True))
    op.create_check_constraint(
        "ck_report_assignments_completion_idempotency_pair",
        "report_assignments",
        "(completion_request_key IS NULL AND completion_request_hash IS NULL) OR "
        "(completion_request_key IS NOT NULL AND completion_request_hash IS NOT NULL)",
    )
    op.create_check_constraint(
        "ck_report_assignments_completion_photo_pair",
        "report_assignments",
        "(completion_photo_path IS NULL AND completion_photo_sha256 IS NULL) OR "
        "(completion_photo_path IS NOT NULL AND completion_photo_sha256 IS NOT NULL)",
    )
    op.create_unique_constraint(
        "uq_report_assignments_completion_request_key",
        "report_assignments",
        ["completion_request_key"],
    )


def downgrade() -> None:
    op.drop_constraint(
        "uq_report_assignments_completion_request_key",
        "report_assignments",
        type_="unique",
    )
    op.drop_constraint(
        "ck_report_assignments_completion_photo_pair",
        "report_assignments",
        type_="check",
    )
    op.drop_constraint(
        "ck_report_assignments_completion_idempotency_pair",
        "report_assignments",
        type_="check",
    )
    op.drop_column("report_assignments", "completion_request_hash")
    op.drop_column("report_assignments", "completion_request_key")
    op.drop_column("report_assignments", "completion_photo_sha256")
    op.drop_column("report_assignments", "completion_photo_path")
    op.drop_column("report_assignments", "completion_note")
    op.drop_index("ix_collector_sessions_member_expiry", table_name="collector_sessions")
    op.drop_table("collector_sessions")
