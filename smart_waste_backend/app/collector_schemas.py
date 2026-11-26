"""Pydantic request and response models for the Collector API."""

from __future__ import annotations

from datetime import datetime
from typing import Any, Literal
from uuid import UUID

from pydantic import BaseModel, Field


AssignmentStatusValue = Literal[
    "assigned", "accepted", "in_progress", "completed", "cancelled"
]
ReportStatusValue = Literal[
    "reported", "verified", "assigned", "in_progress", "collected", "resolved", "rejected"
]
AIStatusValue = Literal[
    "queued", "processing", "succeeded", "needs_review", "failed", "unavailable"
]


class CollectorLoginRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=1, max_length=1024)


class CollectorFieldVerificationRequest(BaseModel):
    waste_found: Literal[True]


class CollectorRejectionRequest(BaseModel):
    reason: str = Field(min_length=1, max_length=900)


class CollectorTeamOut(BaseModel):
    id: UUID
    name: str
    division_id: UUID | None
    division_name: str | None


class CollectorOut(BaseModel):
    id: UUID
    name: str
    email: str
    role: Literal["collector"]
    team: CollectorTeamOut


class CollectorSessionOut(BaseModel):
    access_token: str
    token_type: Literal["bearer"] = "bearer"
    expires_at: datetime
    collector: CollectorOut


class CollectorAnalysisOut(BaseModel):
    status: AIStatusValue
    needs_review: bool
    waste_category: str | None
    confidence: float | None
    coverage_ratio: float | None
    severity: str | None
    detection_count: int
    detections: list[dict[str, Any]]
    processed_at: datetime | None


class CollectorTaskOut(BaseModel):
    # id is the assignment ID; report_id identifies the associated waste report.
    id: UUID
    report_id: UUID
    reference_code: str
    team_id: UUID
    assignment_status: AssignmentStatusValue
    report_status: ReportStatusValue
    latitude: float
    longitude: float
    location_source: Literal["gps", "last_known", "manual_pin"]
    gps_accuracy_m: float | None
    place_name: str | None
    landmark: str | None
    division_id: UUID | None
    division_name: str | None
    description: str | None
    blocks_access: bool
    reported_at: datetime
    received_at: datetime
    assigned_at: datetime
    started_at: datetime | None
    collected_at: datetime | None
    ai: CollectorAnalysisOut
    priority_score: int | None
    priority_level: Literal["low", "medium", "high"] | None
    priority_breakdown: dict[str, Any] | None
    original_photo_url: str
    after_photo_url: str | None
    collection_note: str | None


class CollectorTaskPage(BaseModel):
    items: list[CollectorTaskOut]
    total: int
    limit: int
    offset: int


class AvailableReportOut(BaseModel):
    id: UUID
    reference_code: str
    latitude: float
    longitude: float
    place_name: str | None
    landmark: str | None
    division_name: str | None
    description: str | None
    blocks_access: bool
    reported_at: datetime
    received_at: datetime
    ai_status: AIStatusValue
    ai_needs_review: bool
    field_verification_status: Literal["required"]
    severity: str | None
    priority_score: int | None
    priority_level: Literal["low", "medium", "high"] | None
    collection_status: Literal["reported", "verified"]
    assignment_status: Literal["unassigned"]
    claimable: bool
    claim_block_reason: Literal[
        "ai_analysis_not_complete", "report_not_claimable"
    ] | None
    original_photo_url: str


class AvailableReportPage(BaseModel):
    items: list[AvailableReportOut]
    total: int
    limit: int
    offset: int
