"""Widen stored report fingerprints for version and key identifiers.

Revision ID: 20261118_0003
Revises: 20261116_0002
Create Date: 2026-11-18
"""
from alembic import op
import sqlalchemy as sa


revision = "20261118_0003"
down_revision = "20261116_0002"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Widening preserves every existing 64-character legacy SHA-256 value.
    op.alter_column(
        "waste_reports",
        "client_request_hash",
        existing_type=sa.String(length=64),
        type_=sa.String(length=128),
        existing_nullable=True,
    )


def downgrade() -> None:
    bind = op.get_bind()
    has_long_fingerprints = bind.execute(
        sa.text(
            "SELECT EXISTS ("
            "SELECT 1 FROM waste_reports "
            "WHERE length(client_request_hash) > 64"
            ")"
        )
    ).scalar_one()
    if has_long_fingerprints:
        raise RuntimeError(
            "Cannot narrow client_request_hash while versioned HMAC fingerprints exist."
        )
    op.alter_column(
        "waste_reports",
        "client_request_hash",
        existing_type=sa.String(length=128),
        type_=sa.String(length=64),
        existing_nullable=True,
    )
