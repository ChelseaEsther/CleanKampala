from __future__ import annotations

import uuid
from datetime import datetime

from geoalchemy2 import Geography, Geometry
from sqlalchemy import (
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    JSON,
    String,
    Text,
    UniqueConstraint,
    Uuid,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .database import Base


class CitizenDevice(Base):
    __tablename__ = "citizen_devices"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    token_hash: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )
    last_seen_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    reports: Mapped[list[WasteReport]] = relationship(back_populates="citizen_device")


class KampalaDivision(Base):
    __tablename__ = "kampala_divisions"
    __table_args__ = (
        CheckConstraint("name = btrim(name) AND length(name) > 0", name="ck_division_name"),
        Index("ix_kampala_divisions_geom", "geom", postgresql_using="gist"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    name: Mapped[str] = mapped_column(String(80), unique=True, nullable=False)
    geom: Mapped[object | None] = mapped_column(
        Geometry(geometry_type="MULTIPOLYGON", srid=4326, spatial_index=False)
    )
    active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True, server_default="true")

    reports: Mapped[list[WasteReport]] = relationship(back_populates="division")
    teams: Mapped[list[CollectionTeam]] = relationship(back_populates="division")


class CollectionTeam(Base):
    __tablename__ = "collection_teams"
    __table_args__ = (
        CheckConstraint("name = btrim(name) AND length(name) > 0", name="ck_team_name"),
        Index("ix_collection_teams_service_area", "service_area", postgresql_using="gist"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    name: Mapped[str] = mapped_column(String(120), unique=True, nullable=False)
    division_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("kampala_divisions.id", ondelete="SET NULL")
    )
    service_area: Mapped[object | None] = mapped_column(
        Geometry(geometry_type="MULTIPOLYGON", srid=4326, spatial_index=False)
    )
    active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True, server_default="true")
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )

    division: Mapped[KampalaDivision | None] = relationship(back_populates="teams")
    members: Mapped[list[CollectionTeamMember]] = relationship(back_populates="team")
    assignments: Mapped[list[ReportAssignment]] = relationship(back_populates="team")
    current_reports: Mapped[list[WasteReport]] = relationship(
        back_populates="assigned_team", foreign_keys="WasteReport.assigned_team_id"
    )


class CollectionTeamMember(Base):
    __tablename__ = "collection_team_members"
    __table_args__ = (
        CheckConstraint(
            "role IN ('collector', 'supervisor', 'admin')", name="ck_team_member_role"
        ),
        CheckConstraint("name = btrim(name) AND length(name) > 0", name="ck_team_member_name"),
        Index("ix_collection_team_members_team_active", "team_id", "active"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    team_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("collection_teams.id", ondelete="RESTRICT"), nullable=False
    )
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    email: Mapped[str] = mapped_column(String(254), unique=True, nullable=False)
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    role: Mapped[str] = mapped_column(String(20), nullable=False, default="collector")
    active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True, server_default="true")
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )

    team: Mapped[CollectionTeam] = relationship(back_populates="members")
    assignments_made: Mapped[list[ReportAssignment]] = relationship(
        back_populates="assigned_by_member", foreign_keys="ReportAssignment.assigned_by_member_id"
    )
    status_changes: Mapped[list[ReportStatusHistory]] = relationship(
        back_populates="actor_member", foreign_keys="ReportStatusHistory.actor_member_id"
    )


class CollectorSession(Base):
    __tablename__ = "collector_sessions"
    __table_args__ = (
        Index("ix_collector_sessions_member_expiry", "member_id", "expires_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    member_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("collection_team_members.id", ondelete="CASCADE"), nullable=False
    )
    token_hash: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    last_seen_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    member: Mapped[CollectionTeamMember] = relationship()


class WasteReport(Base):
    __tablename__ = "waste_reports"
    __table_args__ = (
        CheckConstraint(
            "ai_status IN ('queued', 'processing', 'succeeded', 'needs_review', 'failed', 'unavailable')",
            name="ck_waste_reports_ai_status",
        ),
        CheckConstraint(
            "collection_status IN ('reported', 'verified', 'assigned', 'in_progress', 'collected', 'resolved', 'rejected')",
            name="ck_waste_reports_collection_status",
        ),
        CheckConstraint(
            "location_source IN ('gps', 'last_known', 'manual_pin')",
            name="ck_waste_reports_location_source",
        ),
        CheckConstraint(
            "gps_accuracy_m IS NULL OR gps_accuracy_m >= 0", name="ck_waste_reports_gps_accuracy"
        ),
        CheckConstraint(
            "ai_confidence IS NULL OR (ai_confidence >= 0 AND ai_confidence <= 1)",
            name="ck_waste_reports_ai_confidence",
        ),
        CheckConstraint(
            "coverage_ratio IS NULL OR (coverage_ratio >= 0 AND coverage_ratio <= 1)",
            name="ck_waste_reports_coverage_ratio",
        ),
        CheckConstraint(
            "(client_report_uuid IS NULL AND client_request_hash IS NULL) OR "
            "(client_report_uuid IS NOT NULL AND client_request_hash IS NOT NULL)",
            name="ck_waste_reports_idempotency_pair",
        ),
        UniqueConstraint(
            "citizen_device_id",
            "client_report_uuid",
            name="uq_waste_reports_device_client_uuid",
        ),
        Index("ix_waste_reports_location", "location", postgresql_using="gist"),
        Index("ix_waste_reports_status_received", "collection_status", "received_at"),
        Index("ix_waste_reports_ai_status_received", "ai_status", "received_at"),
        Index("ix_waste_reports_division_status", "division_id", "collection_status"),
        Index("ix_waste_reports_device_received", "citizen_device_id", "received_at"),
        Index(
            "ix_waste_reports_open_priority",
            "priority_score",
            postgresql_where="collection_status NOT IN ('resolved', 'rejected')",
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    reference_code: Mapped[str] = mapped_column(String(24), unique=True, nullable=False)
    citizen_device_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("citizen_devices.id", ondelete="RESTRICT"), nullable=False
    )
    client_report_uuid: Mapped[uuid.UUID | None] = mapped_column(Uuid)
    client_request_hash: Mapped[str | None] = mapped_column(String(128))
    photo_path: Mapped[str] = mapped_column(Text, nullable=False)
    photo_sha256: Mapped[str | None] = mapped_column(String(64))
    location: Mapped[object] = mapped_column(Geography(geometry_type="POINT", srid=4326), nullable=False)
    location_source: Mapped[str] = mapped_column(String(16), nullable=False, default="gps")
    gps_accuracy_m: Mapped[float | None] = mapped_column()
    reported_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    received_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )
    place_name: Mapped[str | None] = mapped_column(String(240))
    landmark: Mapped[str | None] = mapped_column(String(240))
    description: Mapped[str | None] = mapped_column(String(1000))
    blocks_access: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False, server_default="false")
    division_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("kampala_divisions.id", ondelete="SET NULL")
    )
    ai_status: Mapped[str] = mapped_column(String(20), nullable=False, default="queued", server_default="queued")
    collection_status: Mapped[str] = mapped_column(
        String(20), nullable=False, default="reported", server_default="reported"
    )
    waste_category: Mapped[str | None] = mapped_column(String(80))
    ai_confidence: Mapped[float | None] = mapped_column()
    coverage_ratio: Mapped[float | None] = mapped_column()
    severity: Mapped[str | None] = mapped_column(String(20))
    priority_score: Mapped[int | None] = mapped_column(Integer)
    priority_level: Mapped[str | None] = mapped_column(String(20))
    priority_breakdown: Mapped[dict | None] = mapped_column(JSON)
    assigned_team_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("collection_teams.id", ondelete="SET NULL")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False
    )

    citizen_device: Mapped[CitizenDevice] = relationship(back_populates="reports")
    division: Mapped[KampalaDivision | None] = relationship(back_populates="reports")
    assigned_team: Mapped[CollectionTeam | None] = relationship(
        back_populates="current_reports", foreign_keys=[assigned_team_id]
    )
    analyses: Mapped[list[AIAnalysis]] = relationship(
        back_populates="report", cascade="all, delete-orphan"
    )
    assignments: Mapped[list[ReportAssignment]] = relationship(back_populates="report")
    status_history: Mapped[list[ReportStatusHistory]] = relationship(
        back_populates="report", cascade="all, delete-orphan"
    )
    contact: Mapped[ReportContact | None] = relationship(
        back_populates="report", cascade="all, delete-orphan", uselist=False
    )


class ReportContact(Base):
    __tablename__ = "report_contacts"
    __table_args__ = (
        CheckConstraint(
            "(contact_name IS NOT NULL AND length(btrim(contact_name)) > 0) OR "
            "(contact_phone IS NOT NULL AND length(btrim(contact_phone)) > 0)",
            name="ck_report_contacts_has_contact_detail",
        ),
    )

    report_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("waste_reports.id", ondelete="CASCADE"), primary_key=True
    )
    contact_name: Mapped[str | None] = mapped_column(String(120))
    contact_phone: Mapped[str | None] = mapped_column(String(32))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )

    report: Mapped[WasteReport] = relationship(back_populates="contact")


class AIAnalysis(Base):
    __tablename__ = "ai_analysis"
    __table_args__ = (
        CheckConstraint(
            "status IN ('queued', 'processing', 'succeeded', 'needs_review', 'failed', 'unavailable')",
            name="ck_ai_analysis_status",
        ),
        CheckConstraint(
            "confidence IS NULL OR (confidence >= 0 AND confidence <= 1)",
            name="ck_ai_analysis_confidence",
        ),
        CheckConstraint(
            "coverage_ratio IS NULL OR (coverage_ratio >= 0 AND coverage_ratio <= 1)",
            name="ck_ai_analysis_coverage_ratio",
        ),
        Index("ix_ai_analysis_report_created", "report_id", "created_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    report_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("waste_reports.id", ondelete="CASCADE"), nullable=False
    )
    model_name: Mapped[str | None] = mapped_column(String(120))
    model_version: Mapped[str | None] = mapped_column(String(120))
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="queued")
    waste_category: Mapped[str | None] = mapped_column(String(80))
    confidence: Mapped[float | None] = mapped_column()
    detections: Mapped[list | dict | None] = mapped_column(JSON)
    coverage_ratio: Mapped[float | None] = mapped_column()
    severity: Mapped[str | None] = mapped_column(String(20))
    needs_review: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False, server_default="false")
    processing_ms: Mapped[int | None] = mapped_column(Integer)
    error_code: Mapped[str | None] = mapped_column(String(80))
    processed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )

    report: Mapped[WasteReport] = relationship(back_populates="analyses")


class ReportAssignment(Base):
    __tablename__ = "report_assignments"
    __table_args__ = (
        CheckConstraint(
            "status IN ('assigned', 'accepted', 'in_progress', 'completed', 'cancelled')",
            name="ck_report_assignments_status",
        ),
        CheckConstraint(
            "(completion_request_key IS NULL AND completion_request_hash IS NULL) OR "
            "(completion_request_key IS NOT NULL AND completion_request_hash IS NOT NULL)",
            name="ck_report_assignments_completion_idempotency_pair",
        ),
        CheckConstraint(
            "(completion_photo_path IS NULL AND completion_photo_sha256 IS NULL) OR "
            "(completion_photo_path IS NOT NULL AND completion_photo_sha256 IS NOT NULL)",
            name="ck_report_assignments_completion_photo_pair",
        ),
        UniqueConstraint(
            "completion_request_key",
            name="uq_report_assignments_completion_request_key",
        ),
        Index("ix_report_assignments_team_status", "team_id", "status", "assigned_at"),
        Index(
            "uq_report_assignments_one_active_per_report",
            "report_id",
            unique=True,
            postgresql_where="status IN ('assigned', 'accepted', 'in_progress')",
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    report_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("waste_reports.id", ondelete="RESTRICT"), nullable=False
    )
    team_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("collection_teams.id", ondelete="RESTRICT"), nullable=False
    )
    assigned_by_member_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("collection_team_members.id", ondelete="SET NULL")
    )
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="assigned")
    assigned_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )
    accepted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    started_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    note: Mapped[str | None] = mapped_column(String(1000))
    completion_note: Mapped[str | None] = mapped_column(String(200))
    completion_photo_path: Mapped[str | None] = mapped_column(Text)
    completion_photo_sha256: Mapped[str | None] = mapped_column(String(64))
    completion_request_key: Mapped[uuid.UUID | None] = mapped_column(Uuid)
    completion_request_hash: Mapped[str | None] = mapped_column(String(64))

    report: Mapped[WasteReport] = relationship(back_populates="assignments")
    team: Mapped[CollectionTeam] = relationship(back_populates="assignments")
    assigned_by_member: Mapped[CollectionTeamMember | None] = relationship(
        back_populates="assignments_made", foreign_keys=[assigned_by_member_id]
    )


class ReportStatusHistory(Base):
    __tablename__ = "report_status_history"
    __table_args__ = (
        CheckConstraint(
            "to_status IN ('reported', 'verified', 'assigned', 'in_progress', 'collected', 'resolved', 'rejected')",
            name="ck_report_status_history_to_status",
        ),
        CheckConstraint(
            "from_status IS NULL OR from_status IN ('reported', 'verified', 'assigned', 'in_progress', 'collected', 'resolved', 'rejected')",
            name="ck_report_status_history_from_status",
        ),
        CheckConstraint(
            "actor_type IN ('citizen', 'ai', 'team_member', 'system')",
            name="ck_report_status_history_actor_type",
        ),
        Index("ix_report_status_history_report_changed", "report_id", "changed_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    report_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("waste_reports.id", ondelete="CASCADE"), nullable=False
    )
    from_status: Mapped[str | None] = mapped_column(String(20))
    to_status: Mapped[str] = mapped_column(String(20), nullable=False)
    actor_type: Mapped[str] = mapped_column(String(20), nullable=False)
    actor_member_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("collection_team_members.id", ondelete="SET NULL")
    )
    changed_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )
    note: Mapped[str | None] = mapped_column(String(1000))

    report: Mapped[WasteReport] = relationship(back_populates="status_history")
    actor_member: Mapped[CollectionTeamMember | None] = relationship(
        back_populates="status_changes", foreign_keys=[actor_member_id]
    )
