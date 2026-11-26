"""Team-scoped Collector endpoints."""

from __future__ import annotations

import hashlib
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, File, Form, Header, HTTPException, Query, UploadFile, status
from fastapi.responses import FileResponse
from geoalchemy2 import Geometry
from sqlalchemy import cast, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, joinedload, selectinload

from .collector_auth import CollectorPrincipal, get_authenticated_collector
from .collector_evidence import store_collection_photo
from .collector_logic import (
    CollectorRuleError,
    ai_requires_field_review,
    collection_claim_block_reason,
    confirmation_request_hash,
    hash_bearer_token,
    make_bearer_token,
    require_team_ownership,
    validate_collection_evidence,
    validate_collection_transition,
    validate_confirmation_replay,
    validate_field_verification_transition,
    validate_rejection_transition,
    validate_start_transition,
    verify_collector_password,
)
from .collector_schemas import (
    CollectorAnalysisOut,
    AvailableReportOut,
    AvailableReportPage,
    CollectorLoginRequest,
    CollectorOut,
    CollectorSessionOut,
    CollectorTaskOut,
    CollectorTaskPage,
    CollectorTeamOut,
    CollectorFieldVerificationRequest,
    CollectorRejectionRequest,
)
from .database import get_db
from .models import (
    AIAnalysis,
    CollectionTeam,
    CollectionTeamMember,
    CollectorSession,
    ReportAssignment,
    ReportStatusHistory,
    WasteReport,
)
from .reports import _read_valid_image, _upload_root


router = APIRouter(prefix="/v1/collector", tags=["collector"])
SESSION_TTL = timedelta(hours=12)
_DUMMY_PASSWORD_HASH = (
    "pbkdf2_sha256$600000$AAAAAAAAAAAAAAAAAAAAAA$"
    "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
)


def _team_out(team: CollectionTeam) -> CollectorTeamOut:
    division = team.division
    return CollectorTeamOut(
        id=team.id,
        name=team.name,
        division_id=team.division_id,
        division_name=division.name if division is not None else None,
    )


def _collector_out(member: CollectionTeamMember) -> CollectorOut:
    return CollectorOut(
        id=member.id,
        name=member.name,
        email=member.email,
        role="collector",
        team=_team_out(member.team),
    )


def _latest_analysis(report: WasteReport) -> AIAnalysis | None:
    if not report.analyses:
        return None
    return max(report.analyses, key=lambda item: item.created_at)


def _analysis_out(report: WasteReport) -> CollectorAnalysisOut:
    analysis = _latest_analysis(report)
    raw_detections = analysis.detections if analysis is not None else None
    if isinstance(raw_detections, dict):
        detections = raw_detections.get("items", [])
        detection_count = raw_detections.get("detection_count", len(detections))
    elif isinstance(raw_detections, list):
        detections = raw_detections
        detection_count = len(detections)
    else:
        detections = []
        detection_count = 0
    if not isinstance(detections, list):
        detections = []
    if not isinstance(detection_count, int) or detection_count < 0:
        detection_count = len(detections)

    status_value = analysis.status if analysis is not None else report.ai_status
    needs_review = (
        report.ai_status == "needs_review"
        or status_value == "needs_review"
        or (analysis.needs_review if analysis is not None else False)
    )
    return CollectorAnalysisOut(
        status=status_value,
        needs_review=needs_review,
        waste_category=(report.waste_category or (analysis.waste_category if analysis else None)),
        confidence=(report.ai_confidence if report.ai_confidence is not None else (analysis.confidence if analysis else None)),
        coverage_ratio=(report.coverage_ratio if report.coverage_ratio is not None else (analysis.coverage_ratio if analysis else None)),
        severity=(report.severity or (analysis.severity if analysis else None)),
        detection_count=detection_count,
        detections=[item for item in detections if isinstance(item, dict)],
        processed_at=analysis.processed_at if analysis is not None else None,
    )


def _priority_level(value: str | None) -> str | None:
    if value is None:
        return None
    normalized = value.strip().lower()
    return normalized if normalized in {"low", "medium", "high"} else None


def _task_out(assignment: ReportAssignment, latitude: float, longitude: float) -> CollectorTaskOut:
    report = assignment.report
    team = assignment.team
    division = report.division or team.division
    return CollectorTaskOut(
        id=assignment.id,
        report_id=report.id,
        reference_code=report.reference_code,
        team_id=assignment.team_id,
        assignment_status=assignment.status,
        report_status=report.collection_status,
        latitude=latitude,
        longitude=longitude,
        location_source=report.location_source,
        gps_accuracy_m=report.gps_accuracy_m,
        place_name=report.place_name,
        landmark=report.landmark,
        division_id=report.division_id or team.division_id,
        division_name=division.name if division is not None else None,
        description=report.description,
        blocks_access=report.blocks_access,
        reported_at=report.reported_at,
        received_at=report.received_at,
        assigned_at=assignment.assigned_at,
        started_at=assignment.started_at,
        collected_at=assignment.completed_at,
        ai=_analysis_out(report),
        priority_score=report.priority_score,
        priority_level=_priority_level(report.priority_level),
        priority_breakdown=report.priority_breakdown,
        original_photo_url=f"/v1/collector/tasks/{assignment.id}/photos/original",
        after_photo_url=(
            f"/v1/collector/tasks/{assignment.id}/photos/collection"
            if assignment.completion_photo_path
            else None
        ),
        collection_note=assignment.completion_note,
    )


def _task_select(*, lock: bool = False):
    geometry = cast(WasteReport.location, Geometry(geometry_type="POINT", srid=4326))
    statement = (
        select(
            ReportAssignment,
            func.ST_Y(geometry).label("latitude"),
            func.ST_X(geometry).label("longitude"),
        )
        .join(WasteReport, WasteReport.id == ReportAssignment.report_id)
        .options(
            joinedload(ReportAssignment.report).joinedload(WasteReport.division),
            joinedload(ReportAssignment.report).selectinload(WasteReport.analyses),
            joinedload(ReportAssignment.team).joinedload(CollectionTeam.division),
        )
    )
    if lock:
        statement = statement.with_for_update(of=(ReportAssignment, WasteReport))
    return statement


def _available_report_select():
    geometry = cast(WasteReport.location, Geometry(geometry_type="POINT", srid=4326))
    return (
        select(
            WasteReport,
            func.ST_Y(geometry).label("latitude"),
            func.ST_X(geometry).label("longitude"),
        )
        .options(
            joinedload(WasteReport.division),
            selectinload(WasteReport.analyses),
        )
    )


def _claim_block_reason(report: WasteReport) -> str | None:
    analysis = _latest_analysis(report)
    return collection_claim_block_reason(
        report_status=report.collection_status,
        report_ai_status=report.ai_status,
        latest_analysis_status=analysis.status if analysis is not None else None,
        latest_analysis_needs_review=analysis.needs_review if analysis is not None else None,
    )


def _available_report_out(
    report: WasteReport, latitude: float, longitude: float
) -> AvailableReportOut:
    reason = _claim_block_reason(report)
    analysis = _latest_analysis(report)
    return AvailableReportOut(
        id=report.id,
        reference_code=report.reference_code,
        latitude=latitude,
        longitude=longitude,
        place_name=report.place_name,
        landmark=report.landmark,
        division_name=report.division.name if report.division is not None else None,
        description=report.description,
        blocks_access=report.blocks_access,
        reported_at=report.reported_at,
        received_at=report.received_at,
        ai_status=report.ai_status,
        ai_needs_review=ai_requires_field_review(
            report_ai_status=report.ai_status,
            latest_analysis_status=analysis.status if analysis is not None else None,
            latest_analysis_needs_review=(
                analysis.needs_review if analysis is not None else None
            ),
        ),
        field_verification_status="required",
        severity=report.severity,
        priority_score=report.priority_score,
        priority_level=_priority_level(report.priority_level),
        collection_status=report.collection_status,
        assignment_status="unassigned",
        claimable=reason is None,
        claim_block_reason=reason,
        original_photo_url=(
            f"/v1/collector/available-reports/{report.id}/photos/original"
        ),
    )


def _assignment_row(
    db: Session, assignment_id: uuid.UUID, team_id: uuid.UUID, *, lock: bool = False
):
    row = db.execute(
        _task_select(lock=lock).where(
            ReportAssignment.id == assignment_id,
            ReportAssignment.team_id == team_id,
        )
    ).first()
    if row is None:
        raise HTTPException(status_code=404, detail="Task not found.")
    return row


def _handle_rule_error(error: CollectorRuleError) -> HTTPException:
    return HTTPException(status_code=error.status_code, detail=error.detail)


def _require_assignment_owner(assignment: ReportAssignment, principal: CollectorPrincipal) -> None:
    try:
        require_team_ownership(
            member_team_id=principal.member.team_id,
            assignment_team_id=assignment.team_id,
        )
    except CollectorRuleError as exc:
        raise _handle_rule_error(exc) from exc


def _require_current_team_assignment(
    assignment: ReportAssignment, principal: CollectorPrincipal
) -> None:
    _require_assignment_owner(assignment, principal)
    if assignment.report.assigned_team_id != principal.member.team_id:
        raise HTTPException(status_code=404, detail="Task not found.")


def _field_verification_note(assignment: ReportAssignment) -> str:
    return (
        "Collector field verification confirmed. Verification key: "
        f"{assignment.id}:{assignment.team_id}"
    )


def _has_field_verification(db: Session, assignment: ReportAssignment) -> bool:
    return (
        db.scalar(
            select(ReportStatusHistory.id)
            .where(
                ReportStatusHistory.report_id == assignment.report_id,
                ReportStatusHistory.to_status == "verified",
                ReportStatusHistory.actor_type == "team_member",
                ReportStatusHistory.note == _field_verification_note(assignment),
            )
            .limit(1)
        )
        is not None
    )


def _clean_note(value: str | None) -> str | None:
    note = value.strip() if value is not None else ""
    try:
        validate_collection_evidence(note=note or None, photo_sha256=None)
    except CollectorRuleError as exc:
        raise _handle_rule_error(exc) from exc
    return note or None


def _request_hash(note: str | None, photo_sha256: str | None) -> str:
    return confirmation_request_hash(note=note, photo_sha256=photo_sha256)


def _safe_media_path(relative_path: str) -> Path:
    root = _upload_root()
    path = (root / relative_path).resolve()
    if root not in path.parents or not path.is_file():
        raise HTTPException(status_code=404, detail="Photo is unavailable.")
    return path


def _media_type(path: Path) -> str:
    media_type = {".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".png": "image/png", ".webp": "image/webp"}.get(path.suffix.lower())
    if media_type is None:
        raise HTTPException(status_code=415, detail="Stored photo format is unsupported.")
    return media_type


def _remove_file(path: Path | None) -> None:
    if path is not None:
        path.unlink(missing_ok=True)


def _utc(value: datetime) -> datetime:
    return value.replace(tzinfo=timezone.utc) if value.tzinfo is None else value.astimezone(timezone.utc)


@router.post(
    "/session", response_model=CollectorSessionOut, status_code=status.HTTP_200_OK
)
def create_collector_session(
    body: CollectorLoginRequest,
    db: Session = Depends(get_db),
) -> CollectorSessionOut:
    email = body.email.strip().lower()
    if "@" not in email or any(ch.isspace() for ch in email):
        raise HTTPException(status_code=422, detail="Provide a valid email address.")
    member = db.scalar(
        select(CollectionTeamMember)
        .where(func.lower(CollectionTeamMember.email) == email)
        .options(
            joinedload(CollectionTeamMember.team).joinedload(CollectionTeam.division)
        )
    )
    password_hash = member.password_hash if member is not None else _DUMMY_PASSWORD_HASH
    password_valid = verify_collector_password(body.password, password_hash)
    if (
        member is None
        or not password_valid
        or not member.active
        or member.role != "collector"
        or not member.team.active
    ):
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Email or password is incorrect.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    token = make_bearer_token()
    now = datetime.now(timezone.utc)
    expires_at = now + SESSION_TTL
    db.add(
        CollectorSession(
            member_id=member.id,
            token_hash=hash_bearer_token(token),
            created_at=now,
            expires_at=expires_at,
        )
    )
    try:
        db.commit()
    except Exception:
        db.rollback()
        raise
    return CollectorSessionOut(
        access_token=token,
        expires_at=expires_at,
        collector=_collector_out(member),
    )


@router.get("/me", response_model=CollectorOut)
def current_collector(
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
) -> CollectorOut:
    return _collector_out(principal.member)


@router.delete("/session", status_code=status.HTTP_204_NO_CONTENT)
def revoke_collector_session(
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> None:
    principal.session.revoked_at = datetime.now(timezone.utc)
    try:
        db.commit()
    except Exception:
        db.rollback()
        raise


@router.get("/available-reports", response_model=AvailableReportPage)
def list_available_reports(
    limit: Annotated[int, Query(ge=1, le=100)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> AvailableReportPage:
    # The queue is shared across active teams. Only reports in the existing
    # pre-assignment lifecycle are shown; completed and rejected reports stay out.
    active_assignment = select(ReportAssignment.id).where(
        ReportAssignment.report_id == WasteReport.id,
        ReportAssignment.status.in_(("assigned", "accepted", "in_progress")),
    ).exists()
    filters = (
        WasteReport.assigned_team_id.is_(None),
        WasteReport.collection_status.in_(("reported", "verified")),
        WasteReport.ai_status.in_(
            ("succeeded", "needs_review", "failed", "unavailable")
        ),
        ~active_assignment,
    )
    total = db.scalar(
        select(func.count()).select_from(WasteReport).where(*filters)
    ) or 0
    rows = db.execute(
        _available_report_select()
        .where(*filters)
        .order_by(
            WasteReport.priority_score.desc().nullslast(),
            WasteReport.reported_at.asc(),
            WasteReport.received_at.asc(),
        )
        .limit(limit)
        .offset(offset)
    ).all()
    return AvailableReportPage(
        items=[_available_report_out(row[0], row.latitude, row.longitude) for row in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post(
    "/available-reports/{report_id}/claim", response_model=CollectorTaskOut
)
def claim_available_report(
    report_id: uuid.UUID,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> CollectorTaskOut:
    report = db.scalar(
        select(WasteReport)
        .where(WasteReport.id == report_id)
        .options(selectinload(WasteReport.analyses))
        .with_for_update(of=WasteReport)
    )
    if report is None:
        raise HTTPException(status_code=404, detail="Report not found.")
    if report.assigned_team_id is not None:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="This report has already been claimed by a team.",
        )
    if report.collection_status not in {"reported", "verified"}:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="This report is no longer available to claim.",
        )

    reason = _claim_block_reason(report)
    if reason is not None:
        db.rollback()
        detail = {
            "ai_analysis_not_complete": "AI analysis must complete before this report can be claimed.",
            "report_not_claimable": "This report is no longer available to claim.",
        }[reason]
        raise HTTPException(status_code=409, detail=detail)

    now = datetime.now(timezone.utc)
    assignment = ReportAssignment(
        report_id=report.id,
        team_id=principal.member.team_id,
        assigned_by_member_id=principal.member.id,
        status="assigned",
        assigned_at=now,
    )
    previous_status = report.collection_status
    report.assigned_team_id = principal.member.team_id
    report.collection_status = "assigned"
    db.add(assignment)
    db.add(
        ReportStatusHistory(
            report_id=report.id,
            from_status=previous_status,
            to_status="assigned",
            actor_type="team_member",
            actor_member_id=principal.member.id,
        )
    )
    try:
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="Another team has already claimed this report.",
        ) from exc
    except Exception:
        db.rollback()
        raise

    row = _assignment_row(db, assignment.id, principal.member.team_id)
    return _task_out(row[0], row.latitude, row.longitude)


@router.get("/tasks", response_model=CollectorTaskPage)
def list_collector_tasks(
    assignment_status: Annotated[Literal["assigned", "in_progress"] | None, Query()] = None,
    priority: Annotated[Literal["low", "medium", "high"] | None, Query()] = None,
    q: Annotated[str | None, Query(max_length=120)] = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> CollectorTaskPage:
    team_id = principal.member.team_id
    filters = [
        ReportAssignment.team_id == team_id,
        ReportAssignment.status.in_(("assigned", "in_progress")),
        WasteReport.assigned_team_id == team_id,
        (
            (ReportAssignment.status == "assigned")
            & (WasteReport.collection_status.in_(("assigned", "verified")))
        )
        | (
            (ReportAssignment.status == "in_progress")
            & (WasteReport.collection_status == "in_progress")
        ),
    ]
    if assignment_status is not None:
        filters.append(ReportAssignment.status == assignment_status)
    if priority is not None:
        filters.append(func.lower(WasteReport.priority_level) == priority)
    if q and q.strip():
        escaped = q.strip().replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        pattern = f"%{escaped}%"
        filters.append(
            ReportAssignment.report.has(
                (WasteReport.reference_code.ilike(pattern, escape="\\"))
                | (WasteReport.place_name.ilike(pattern, escape="\\"))
                | (WasteReport.landmark.ilike(pattern, escape="\\"))
            )
        )
    total = db.scalar(
        select(func.count()).select_from(ReportAssignment)
        .join(WasteReport, WasteReport.id == ReportAssignment.report_id)
        .where(*filters)
    ) or 0
    rows = db.execute(
        _task_select()
        .where(*filters)
        .order_by(WasteReport.priority_score.desc().nullslast(), ReportAssignment.assigned_at.asc())
        .limit(limit)
        .offset(offset)
    ).all()
    return CollectorTaskPage(
        items=[_task_out(row[0], row.latitude, row.longitude) for row in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.get("/tasks/{assignment_id}", response_model=CollectorTaskOut)
def get_collector_task(
    assignment_id: uuid.UUID,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> CollectorTaskOut:
    row = _assignment_row(db, assignment_id, principal.member.team_id)
    assignment = row[0]
    _require_assignment_owner(assignment, principal)
    if assignment.status in {"assigned", "in_progress"}:
        _require_current_team_assignment(assignment, principal)
    return _task_out(assignment, row.latitude, row.longitude)


@router.post("/tasks/{assignment_id}/verify", response_model=CollectorTaskOut)
def verify_assigned_report(
    assignment_id: uuid.UUID,
    body: CollectorFieldVerificationRequest,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> CollectorTaskOut:
    row = _assignment_row(db, assignment_id, principal.member.team_id, lock=True)
    assignment = row[0]
    _require_current_team_assignment(assignment, principal)
    try:
        validate_field_verification_transition(
            assignment_status=assignment.status,
            report_status=assignment.report.collection_status,
            waste_found=body.waste_found,
        )
    except CollectorRuleError as exc:
        db.rollback()
        raise _handle_rule_error(exc) from exc

    previous_status = assignment.report.collection_status
    assignment.report.collection_status = "verified"
    db.add(
        ReportStatusHistory(
            report_id=assignment.report_id,
            from_status=previous_status,
            to_status="verified",
            actor_type="team_member",
            actor_member_id=principal.member.id,
            note=_field_verification_note(assignment),
        )
    )
    try:
        db.commit()
    except Exception:
        db.rollback()
        raise
    return get_collector_task(assignment_id, principal, db)


@router.post("/tasks/{assignment_id}/reject", response_model=CollectorTaskOut)
def reject_assigned_report(
    assignment_id: uuid.UUID,
    body: CollectorRejectionRequest,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> CollectorTaskOut:
    row = _assignment_row(db, assignment_id, principal.member.team_id, lock=True)
    assignment = row[0]
    _require_current_team_assignment(assignment, principal)
    reason = body.reason.strip()
    try:
        validate_rejection_transition(
            assignment_status=assignment.status,
            report_status=assignment.report.collection_status,
            reason=reason,
        )
    except CollectorRuleError as exc:
        db.rollback()
        raise _handle_rule_error(exc) from exc

    previous_status = assignment.report.collection_status
    note = f"Team {assignment.team_id}: {reason}"
    assignment.status = "cancelled"
    assignment.note = note
    assignment.report.collection_status = "rejected"
    db.add(
        ReportStatusHistory(
            report_id=assignment.report_id,
            from_status=previous_status,
            to_status="rejected",
            actor_type="team_member",
            actor_member_id=principal.member.id,
            note=note,
        )
    )
    try:
        db.commit()
    except Exception:
        db.rollback()
        raise
    return get_collector_task(assignment_id, principal, db)


@router.post("/tasks/{assignment_id}/start", response_model=CollectorTaskOut)
def start_collection(
    assignment_id: uuid.UUID,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> CollectorTaskOut:
    row = _assignment_row(db, assignment_id, principal.member.team_id, lock=True)
    assignment = row[0]
    _require_current_team_assignment(assignment, principal)
    try:
        validate_start_transition(
            assignment_status=assignment.status,
            report_status=assignment.report.collection_status,
            field_verification_recorded=_has_field_verification(db, assignment),
        )
    except CollectorRuleError as exc:
        db.rollback()
        raise _handle_rule_error(exc) from exc

    now = datetime.now(timezone.utc)
    previous_status = assignment.report.collection_status
    assignment.status = "in_progress"
    assignment.started_at = now
    assignment.report.collection_status = "in_progress"
    db.add(
        ReportStatusHistory(
            report_id=assignment.report_id,
            from_status=previous_status,
            to_status="in_progress",
            actor_type="team_member",
            actor_member_id=principal.member.id,
        )
    )
    try:
        db.commit()
    except Exception:
        db.rollback()
        raise
    return get_collector_task(assignment_id, principal, db)


@router.post("/tasks/{assignment_id}/collection", response_model=CollectorTaskOut)
async def confirm_collection(
    assignment_id: uuid.UUID,
    idempotency_key: Annotated[uuid.UUID, Header(alias="Idempotency-Key")],
    note: Annotated[str | None, Form(max_length=200)] = None,
    after_photo: Annotated[UploadFile | None, File()] = None,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> CollectorTaskOut:
    cleaned_note = _clean_note(note)
    image: bytes | None = None
    suffix: str | None = None
    if after_photo is not None:
        image, suffix = await _read_valid_image(after_photo)
    photo_sha256 = hashlib.sha256(image).hexdigest() if image is not None else None
    try:
        validate_collection_evidence(note=cleaned_note, photo_sha256=photo_sha256)
    except CollectorRuleError as exc:
        raise _handle_rule_error(exc) from exc
    request_hash = _request_hash(cleaned_note, photo_sha256)

    row = _assignment_row(db, assignment_id, principal.member.team_id, lock=True)
    assignment = row[0]
    _require_current_team_assignment(assignment, principal)
    try:
        if validate_confirmation_replay(
            stored_key=assignment.completion_request_key,
            stored_hash=assignment.completion_request_hash,
            request_key=idempotency_key,
            request_hash=request_hash,
        ):
            return _task_out(assignment, row.latitude, row.longitude)
    except CollectorRuleError as exc:
        db.rollback()
        raise _handle_rule_error(exc) from exc

    try:
        validate_collection_transition(
            assignment_status=assignment.status,
            report_status=assignment.report.collection_status,
            field_verification_recorded=_has_field_verification(db, assignment),
        )
    except CollectorRuleError as exc:
        db.rollback()
        raise _handle_rule_error(exc) from exc

    destination: Path | None = None
    relative_photo_path: str | None = None
    try:
        if image is not None and suffix is not None:
            relative_photo_path, destination = store_collection_photo(
                _upload_root(), assignment.id, image, suffix
            )
        now = datetime.now(timezone.utc)
        assignment.status = "completed"
        assignment.completed_at = now
        assignment.completion_note = cleaned_note
        assignment.completion_photo_path = relative_photo_path
        assignment.completion_photo_sha256 = photo_sha256
        assignment.completion_request_key = idempotency_key
        assignment.completion_request_hash = request_hash
        assignment.report.collection_status = "collected"
        db.add(
            ReportStatusHistory(
                report_id=assignment.report_id,
                from_status="in_progress",
                to_status="collected",
                actor_type="team_member",
                actor_member_id=principal.member.id,
                note=cleaned_note,
            )
        )
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        _remove_file(destination)
        raise HTTPException(
            status_code=409,
            detail="This collection confirmation conflicts with an existing request.",
        ) from exc
    except Exception:
        db.rollback()
        _remove_file(destination)
        raise
    return get_collector_task(assignment_id, principal, db)


@router.get("/history", response_model=CollectorTaskPage)
def collection_history(
    date_from: Annotated[datetime | None, Query(alias="from")] = None,
    date_to: Annotated[datetime | None, Query(alias="to")] = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> CollectorTaskPage:
    start = _utc(date_from) if date_from is not None else None
    end = _utc(date_to) if date_to is not None else None
    if start is not None and end is not None and start > end:
        raise HTTPException(status_code=422, detail="The from value must not be after to.")
    filters = [
        ReportAssignment.team_id == principal.member.team_id,
        ReportAssignment.status == "completed",
        WasteReport.collection_status.in_(("collected", "resolved")),
    ]
    if start is not None:
        filters.append(ReportAssignment.completed_at >= start)
    if end is not None:
        filters.append(ReportAssignment.completed_at <= end)
    total = db.scalar(
        select(func.count()).select_from(ReportAssignment)
        .join(WasteReport, WasteReport.id == ReportAssignment.report_id)
        .where(*filters)
    ) or 0
    rows = db.execute(
        _task_select()
        .where(*filters)
        .order_by(ReportAssignment.completed_at.desc())
        .limit(limit)
        .offset(offset)
    ).all()
    return CollectorTaskPage(
        items=[_task_out(row[0], row.latitude, row.longitude) for row in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


def _task_photo(
    assignment_id: uuid.UUID,
    *,
    principal: CollectorPrincipal,
    db: Session,
    collection_photo: bool,
) -> FileResponse:
    assignment = db.scalar(
        select(ReportAssignment)
        .where(
            ReportAssignment.id == assignment_id,
            ReportAssignment.team_id == principal.member.team_id,
        )
        .options(joinedload(ReportAssignment.report))
    )
    if assignment is None:
        raise HTTPException(status_code=404, detail="Task not found.")
    _require_assignment_owner(assignment, principal)
    relative_path = (
        assignment.completion_photo_path
        if collection_photo
        else assignment.report.photo_path
    )
    if not relative_path:
        raise HTTPException(status_code=404, detail="Photo is unavailable.")
    path = _safe_media_path(relative_path)
    return FileResponse(path, media_type=_media_type(path), filename=path.name)


@router.get("/tasks/{assignment_id}/photos/original")
def get_original_report_photo(
    assignment_id: uuid.UUID,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> FileResponse:
    return _task_photo(
        assignment_id, principal=principal, db=db, collection_photo=False
    )


@router.get("/tasks/{assignment_id}/photos/collection")
def get_collection_photo(
    assignment_id: uuid.UUID,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> FileResponse:
    return _task_photo(
        assignment_id, principal=principal, db=db, collection_photo=True
    )


@router.get("/available-reports/{report_id}/photos/original")
def get_available_report_photo(
    report_id: uuid.UUID,
    principal: CollectorPrincipal = Depends(get_authenticated_collector),
    db: Session = Depends(get_db),
) -> FileResponse:
    report = db.scalar(
        select(WasteReport).where(
            WasteReport.id == report_id,
            WasteReport.assigned_team_id.is_(None),
            WasteReport.collection_status.in_(("reported", "verified")),
        )
    )
    if report is None:
        raise HTTPException(status_code=404, detail="Report not found.")
    path = _safe_media_path(report.photo_path)
    return FileResponse(path, media_type=_media_type(path), filename=path.name)
