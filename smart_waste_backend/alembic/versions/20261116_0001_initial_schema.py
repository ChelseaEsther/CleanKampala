"""Create the initial CleanKampala relational and spatial schema.

Revision ID: 20261116_0001
Revises:
Create Date: 2026-11-16
"""
from alembic import op
import geoalchemy2
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision = "20261116_0001"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute("CREATE EXTENSION IF NOT EXISTS postgis")

    op.create_table(
        "citizen_devices",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("token_hash", sa.String(length=64), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("last_seen_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.PrimaryKeyConstraint("id", name="pk_citizen_devices"),
        sa.UniqueConstraint("token_hash", name="uq_citizen_devices_token_hash"),
    )

    op.create_table(
        "kampala_divisions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("name", sa.String(length=80), nullable=False),
        sa.Column("geom", geoalchemy2.Geometry(geometry_type="MULTIPOLYGON", srid=4326, spatial_index=False), nullable=True),
        sa.Column("active", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.CheckConstraint("name = btrim(name) AND length(name) > 0", name="ck_division_name"),
        sa.PrimaryKeyConstraint("id", name="pk_kampala_divisions"),
        sa.UniqueConstraint("name", name="uq_kampala_divisions_name"),
    )
    op.create_index("ix_kampala_divisions_geom", "kampala_divisions", ["geom"], postgresql_using="gist")

    op.create_table(
        "collection_teams",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("name", sa.String(length=120), nullable=False),
        sa.Column("division_id", sa.Uuid(), nullable=True),
        sa.Column("service_area", geoalchemy2.Geometry(geometry_type="MULTIPOLYGON", srid=4326, spatial_index=False), nullable=True),
        sa.Column("active", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint("name = btrim(name) AND length(name) > 0", name="ck_team_name"),
        sa.ForeignKeyConstraint(["division_id"], ["kampala_divisions.id"], name="fk_collection_teams_division_id_kampala_divisions", ondelete="SET NULL"),
        sa.PrimaryKeyConstraint("id", name="pk_collection_teams"),
        sa.UniqueConstraint("name", name="uq_collection_teams_name"),
    )
    op.create_index("ix_collection_teams_service_area", "collection_teams", ["service_area"], postgresql_using="gist")

    op.create_table(
        "collection_team_members",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("team_id", sa.Uuid(), nullable=False),
        sa.Column("name", sa.String(length=120), nullable=False),
        sa.Column("email", sa.String(length=254), nullable=False),
        sa.Column("password_hash", sa.String(length=255), nullable=False),
        sa.Column("role", sa.String(length=20), nullable=False),
        sa.Column("active", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint("role IN ('collector', 'supervisor', 'admin')", name="ck_team_member_role"),
        sa.CheckConstraint("name = btrim(name) AND length(name) > 0", name="ck_team_member_name"),
        sa.ForeignKeyConstraint(["team_id"], ["collection_teams.id"], name="fk_collection_team_members_team_id_collection_teams", ondelete="RESTRICT"),
        sa.PrimaryKeyConstraint("id", name="pk_collection_team_members"),
        sa.UniqueConstraint("email", name="uq_collection_team_members_email"),
    )
    op.create_index("ix_collection_team_members_team_active", "collection_team_members", ["team_id", "active"])

    op.create_table(
        "waste_reports",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("reference_code", sa.String(length=24), nullable=False),
        sa.Column("citizen_device_id", sa.Uuid(), nullable=False),
        sa.Column("photo_path", sa.Text(), nullable=False),
        sa.Column("photo_sha256", sa.String(length=64), nullable=True),
        sa.Column("location", geoalchemy2.Geography(geometry_type="POINT", srid=4326), nullable=False),
        sa.Column("location_source", sa.String(length=16), nullable=False),
        sa.Column("gps_accuracy_m", sa.Float(), nullable=True),
        sa.Column("reported_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("received_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("place_name", sa.String(length=240), nullable=True),
        sa.Column("landmark", sa.String(length=240), nullable=True),
        sa.Column("description", sa.String(length=1000), nullable=True),
        sa.Column("blocks_access", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.Column("division_id", sa.Uuid(), nullable=True),
        sa.Column("ai_status", sa.String(length=20), server_default="queued", nullable=False),
        sa.Column("collection_status", sa.String(length=20), server_default="reported", nullable=False),
        sa.Column("waste_category", sa.String(length=80), nullable=True),
        sa.Column("ai_confidence", sa.Float(), nullable=True),
        sa.Column("coverage_ratio", sa.Float(), nullable=True),
        sa.Column("severity", sa.String(length=20), nullable=True),
        sa.Column("priority_score", sa.Integer(), nullable=True),
        sa.Column("priority_level", sa.String(length=20), nullable=True),
        sa.Column("priority_breakdown", sa.JSON(), nullable=True),
        sa.Column("assigned_team_id", sa.Uuid(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint("ai_status IN ('queued', 'processing', 'succeeded', 'needs_review', 'failed', 'unavailable')", name="ck_waste_reports_ai_status"),
        sa.CheckConstraint("collection_status IN ('reported', 'verified', 'assigned', 'in_progress', 'collected', 'resolved', 'rejected')", name="ck_waste_reports_collection_status"),
        sa.CheckConstraint("location_source IN ('gps', 'last_known', 'manual_pin')", name="ck_waste_reports_location_source"),
        sa.CheckConstraint("gps_accuracy_m IS NULL OR gps_accuracy_m >= 0", name="ck_waste_reports_gps_accuracy"),
        sa.CheckConstraint("ai_confidence IS NULL OR (ai_confidence >= 0 AND ai_confidence <= 1)", name="ck_waste_reports_ai_confidence"),
        sa.CheckConstraint("coverage_ratio IS NULL OR (coverage_ratio >= 0 AND coverage_ratio <= 1)", name="ck_waste_reports_coverage_ratio"),
        sa.ForeignKeyConstraint(["citizen_device_id"], ["citizen_devices.id"], name="fk_waste_reports_citizen_device_id_citizen_devices", ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["division_id"], ["kampala_divisions.id"], name="fk_waste_reports_division_id_kampala_divisions", ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["assigned_team_id"], ["collection_teams.id"], name="fk_waste_reports_assigned_team_id_collection_teams", ondelete="SET NULL"),
        sa.PrimaryKeyConstraint("id", name="pk_waste_reports"),
        sa.UniqueConstraint("reference_code", name="uq_waste_reports_reference_code"),
    )
    op.create_index("ix_waste_reports_location", "waste_reports", ["location"], postgresql_using="gist")
    op.create_index("ix_waste_reports_status_received", "waste_reports", ["collection_status", "received_at"])
    op.create_index("ix_waste_reports_ai_status_received", "waste_reports", ["ai_status", "received_at"])
    op.create_index("ix_waste_reports_division_status", "waste_reports", ["division_id", "collection_status"])
    op.create_index("ix_waste_reports_device_received", "waste_reports", ["citizen_device_id", "received_at"])
    op.create_index("ix_waste_reports_open_priority", "waste_reports", ["priority_score"], postgresql_where=sa.text("collection_status NOT IN ('resolved', 'rejected')"))

    op.create_table(
        "ai_analysis",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("report_id", sa.Uuid(), nullable=False),
        sa.Column("model_name", sa.String(length=120), nullable=True),
        sa.Column("model_version", sa.String(length=120), nullable=True),
        sa.Column("status", sa.String(length=20), nullable=False),
        sa.Column("waste_category", sa.String(length=80), nullable=True),
        sa.Column("confidence", sa.Float(), nullable=True),
        sa.Column("detections", sa.JSON(), nullable=True),
        sa.Column("coverage_ratio", sa.Float(), nullable=True),
        sa.Column("severity", sa.String(length=20), nullable=True),
        sa.Column("needs_review", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.Column("processing_ms", sa.Integer(), nullable=True),
        sa.Column("error_code", sa.String(length=80), nullable=True),
        sa.Column("processed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint("status IN ('queued', 'processing', 'succeeded', 'needs_review', 'failed', 'unavailable')", name="ck_ai_analysis_status"),
        sa.CheckConstraint("confidence IS NULL OR (confidence >= 0 AND confidence <= 1)", name="ck_ai_analysis_confidence"),
        sa.CheckConstraint("coverage_ratio IS NULL OR (coverage_ratio >= 0 AND coverage_ratio <= 1)", name="ck_ai_analysis_coverage_ratio"),
        sa.ForeignKeyConstraint(["report_id"], ["waste_reports.id"], name="fk_ai_analysis_report_id_waste_reports", ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id", name="pk_ai_analysis"),
    )
    op.create_index("ix_ai_analysis_report_created", "ai_analysis", ["report_id", "created_at"])

    op.create_table(
        "report_assignments",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("report_id", sa.Uuid(), nullable=False),
        sa.Column("team_id", sa.Uuid(), nullable=False),
        sa.Column("assigned_by_member_id", sa.Uuid(), nullable=True),
        sa.Column("status", sa.String(length=20), nullable=False),
        sa.Column("assigned_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("accepted_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("started_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("completed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("note", sa.String(length=1000), nullable=True),
        sa.CheckConstraint("status IN ('assigned', 'accepted', 'in_progress', 'completed', 'cancelled')", name="ck_report_assignments_status"),
        sa.ForeignKeyConstraint(["report_id"], ["waste_reports.id"], name="fk_report_assignments_report_id_waste_reports", ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["team_id"], ["collection_teams.id"], name="fk_report_assignments_team_id_collection_teams", ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["assigned_by_member_id"], ["collection_team_members.id"], name="fk_assignment_assigner", ondelete="SET NULL"),
        sa.PrimaryKeyConstraint("id", name="pk_report_assignments"),
    )
    op.create_index("ix_report_assignments_team_status", "report_assignments", ["team_id", "status", "assigned_at"])
    op.create_index("uq_report_assignments_one_active_per_report", "report_assignments", ["report_id"], unique=True, postgresql_where=sa.text("status IN ('assigned', 'accepted', 'in_progress')"))

    op.create_table(
        "report_status_history",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("report_id", sa.Uuid(), nullable=False),
        sa.Column("from_status", sa.String(length=20), nullable=True),
        sa.Column("to_status", sa.String(length=20), nullable=False),
        sa.Column("actor_type", sa.String(length=20), nullable=False),
        sa.Column("actor_member_id", sa.Uuid(), nullable=True),
        sa.Column("changed_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("note", sa.String(length=1000), nullable=True),
        sa.CheckConstraint("to_status IN ('reported', 'verified', 'assigned', 'in_progress', 'collected', 'resolved', 'rejected')", name="ck_report_status_history_to_status"),
        sa.CheckConstraint("from_status IS NULL OR from_status IN ('reported', 'verified', 'assigned', 'in_progress', 'collected', 'resolved', 'rejected')", name="ck_report_status_history_from_status"),
        sa.CheckConstraint("actor_type IN ('citizen', 'ai', 'team_member', 'system')", name="ck_report_status_history_actor_type"),
        sa.ForeignKeyConstraint(["report_id"], ["waste_reports.id"], name="fk_report_status_history_report_id_waste_reports", ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["actor_member_id"], ["collection_team_members.id"], name="fk_status_history_actor", ondelete="SET NULL"),
        sa.PrimaryKeyConstraint("id", name="pk_report_status_history"),
    )
    op.create_index("ix_report_status_history_report_changed", "report_status_history", ["report_id", "changed_at"])


def downgrade() -> None:
    op.drop_index("ix_report_status_history_report_changed", table_name="report_status_history")
    op.drop_table("report_status_history")
    op.drop_index("uq_report_assignments_one_active_per_report", table_name="report_assignments")
    op.drop_index("ix_report_assignments_team_status", table_name="report_assignments")
    op.drop_table("report_assignments")
    op.drop_index("ix_ai_analysis_report_created", table_name="ai_analysis")
    op.drop_table("ai_analysis")
    op.drop_index("ix_waste_reports_open_priority", table_name="waste_reports")
    op.drop_index("ix_waste_reports_device_received", table_name="waste_reports")
    op.drop_index("ix_waste_reports_division_status", table_name="waste_reports")
    op.drop_index("ix_waste_reports_ai_status_received", table_name="waste_reports")
    op.drop_index("ix_waste_reports_status_received", table_name="waste_reports")
    op.drop_index("ix_waste_reports_location", table_name="waste_reports")
    op.drop_table("waste_reports")
    op.drop_index("ix_collection_team_members_team_active", table_name="collection_team_members")
    op.drop_table("collection_team_members")
    op.drop_index("ix_collection_teams_service_area", table_name="collection_teams")
    op.drop_table("collection_teams")
    op.drop_index("ix_kampala_divisions_geom", table_name="kampala_divisions")
    op.drop_table("kampala_divisions")
    op.drop_table("citizen_devices")
