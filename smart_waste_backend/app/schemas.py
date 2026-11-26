from datetime import datetime
from typing import Any
from uuid import UUID

from pydantic import BaseModel, ConfigDict


class ReportOut(BaseModel):
    id: UUID
    reference_code: str
    latitude: float
    longitude: float
    location_source: str
    gps_accuracy_m: float | None
    reported_at: datetime
    received_at: datetime
    place_name: str | None
    landmark: str | None
    description: str | None
    blocks_access: bool
    division_id: UUID | None
    ai_status: str
    collection_status: str
    waste_category: str | None
    ai_confidence: float | None
    coverage_ratio: float | None
    severity: str | None
    priority_score: int | None
    priority_level: str | None
    priority_breakdown: dict[str, Any] | None
    assigned_team_id: UUID | None


class ReportCreated(BaseModel):
    report: ReportOut
    citizen_token: str | None = None
    duplicate: bool = False


class CitizenSessionOut(BaseModel):
    citizen_token: str
    token_type: str = "bearer"


class ReportContactOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    report_id: UUID
    contact_name: str | None
    contact_phone: str | None
    created_at: datetime


class ReportPage(BaseModel):
    items: list[ReportOut]
    total: int
    limit: int
    offset: int


class AIAnalysisOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    report_id: UUID
    model_name: str | None
    model_version: str | None
    status: str
    waste_category: str | None
    confidence: float | None
    detections: list[dict[str, Any]] | dict[str, Any] | None
    coverage_ratio: float | None
    severity: str | None
    needs_review: bool
    processing_ms: int | None
    error_code: str | None
    processed_at: datetime | None
    created_at: datetime
    detection_count: int = 0
    coverage_percentage: float | None = None
    image_width: int | None = None
    image_height: int | None = None
    original_photo_url: str | None = None
    annotated_photo_url: str | None = None


class StatusHistoryOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    report_id: UUID
    from_status: str | None
    to_status: str
    actor_type: str
    actor_member_id: UUID | None
    changed_at: datetime
    note: str | None
