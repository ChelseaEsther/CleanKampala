"""Add citizen report idempotency and separately stored report contacts.

Revision ID: 20261116_0002
Revises: 20261116_0001
Create Date: 2026-11-16
"""
from alembic import op
import sqlalchemy as sa


revision = "20261116_0002"
down_revision = "20261116_0001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("waste_reports", sa.Column("client_report_uuid", sa.Uuid(), nullable=True))
    op.add_column("waste_reports", sa.Column("client_request_hash", sa.String(length=64), nullable=True))
    op.create_check_constraint(
        "ck_waste_reports_idempotency_pair",
        "waste_reports",
        "(client_report_uuid IS NULL AND client_request_hash IS NULL) OR "
        "(client_report_uuid IS NOT NULL AND client_request_hash IS NOT NULL)",
    )
    op.create_unique_constraint(
        "uq_waste_reports_device_client_uuid",
        "waste_reports",
        ["citizen_device_id", "client_report_uuid"],
    )
    op.create_table(
        "report_contacts",
        sa.Column("report_id", sa.Uuid(), nullable=False),
        sa.Column("contact_name", sa.String(length=120), nullable=True),
        sa.Column("contact_phone", sa.String(length=32), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint(
            "(contact_name IS NOT NULL AND length(btrim(contact_name)) > 0) OR "
            "(contact_phone IS NOT NULL AND length(btrim(contact_phone)) > 0)",
            name="ck_report_contacts_has_contact_detail",
        ),
        sa.ForeignKeyConstraint(
            ["report_id"],
            ["waste_reports.id"],
            name="fk_report_contacts_report_id_waste_reports",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("report_id", name="pk_report_contacts"),
    )


def downgrade() -> None:
    op.drop_table("report_contacts")
    op.drop_constraint(
        "uq_waste_reports_device_client_uuid", "waste_reports", type_="unique"
    )
    op.drop_constraint(
        "ck_waste_reports_idempotency_pair", "waste_reports", type_="check"
    )
    op.drop_column("waste_reports", "client_request_hash")
    op.drop_column("waste_reports", "client_report_uuid")
