from __future__ import annotations

import hashlib
import hmac
import io
import json
import re
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Annotated, Literal

from fastapi import BackgroundTasks, APIRouter, Depends, File, Form, Header, HTTPException, Query, UploadFile, status
from fastapi.responses import FileResponse
from geoalchemy2 import Geography, Geometry, WKTElement
from PIL import Image, UnidentifiedImageError
from sqlalchemy import cast, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from .config import settings
from .database import get_db
from .ai_tasks import process_report_ai
from .models import AIAnalysis, CitizenDevice, ReportContact, ReportStatusHistory, WasteReport
from .schemas import (
    AIAnalysisOut,
    ReportContactOut,
    ReportCreated,
    ReportOut,
    ReportPage,
    StatusHistoryOut,
)
from .security import (
    get_citizen_device,
    hash_citizen_token,
    issue_citizen_token,
    require_citizen_device,
)

router = APIRouter(prefix="/v1/reports", tags=["reports"])
MAX_UPLOAD_BYTES = 10 * 1024 * 1024
MAX_IMAGE_PIXELS = 40_000_000
FORMAT_SUFFIX = {"JPEG": ".jpg", "PNG": ".png", "WEBP": ".webp"}


def _upload_root() -> Path:
    configured = Path(settings.upload_dir)
    if not configured.is_absolute():
        configured = Path(__file__).resolve().parents[1] / configured
    return configured.resolve()


async def _read_valid_image(photo: UploadFile) -> tuple[bytes, str]:
    data = bytearray()
    while True:
        chunk = await photo.read(64 * 1024)
        if not chunk:
            break
        data.extend(chunk)
        if len(data) > MAX_UPLOAD_BYTES:
            raise HTTPException(status_code=413, detail="Photo exceeds the 10 MB upload limit.")
    if not data:
        raise HTTPException(status_code=422, detail="The uploaded photo is empty.")
    try:
        with Image.open(io.BytesIO(data)) as image:
            image_format = image.format
            width, height = image.size
            if image_format not in FORMAT_SUFFIX:
                raise HTTPException(status_code=415, detail="Use a JPEG, PNG or WebP photo.")
            if width <= 0 or height <= 0 or width * height > MAX_IMAGE_PIXELS:
                raise HTTPException(status_code=413, detail="Photo dimensions are not supported.")
            image.verify()
    except HTTPException:
        raise
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError) as exc:
        raise HTTPException(status_code=422, detail="The uploaded file is not a valid image.") from exc
    return bytes(data), FORMAT_SUFFIX[image_format]


def _report_query():
    geom = cast(WasteReport.location, Geometry(geometry_type="POINT", srid=4326))
    return select(
        WasteReport,
        func.ST_Y(geom).label("latitude"),
        func.ST_X(geom).label("longitude"),
    )


def _to_report_out(report: WasteReport, latitude: float, longitude: float) -> ReportOut:
    return ReportOut(
        id=report.id,
        reference_code=report.reference_code,
        latitude=latitude,
        longitude=longitude,
        location_source=report.location_source,
        gps_accuracy_m=report.gps_accuracy_m,
        reported_at=report.reported_at,
        received_at=report.received_at,
        place_name=report.place_name,
        landmark=report.landmark,
        description=report.description,
        blocks_access=report.blocks_access,
        division_id=report.division_id,
        ai_status=report.ai_status,
        collection_status=report.collection_status,
        waste_category=report.waste_category,
        ai_confidence=report.ai_confidence,
        coverage_ratio=report.coverage_ratio,
        severity=report.severity,
        priority_score=report.priority_score,
        priority_level=report.priority_level,
        priority_breakdown=report.priority_breakdown,
        assigned_team_id=report.assigned_team_id,
    )


def _owned_report(db: Session, device_id: uuid.UUID, reference_code: str):
    row = db.execute(
        _report_query().where(
            WasteReport.citizen_device_id == device_id,
            WasteReport.reference_code == reference_code,
        )
    ).first()
    if row is None:
        # Do not reveal whether a reference exists for another citizen.
        raise HTTPException(status_code=404, detail="Report not found.")
    return row


def _clean_optional(value: str | None) -> str | None:
    cleaned = value.strip() if value is not None else ""
    return cleaned or None


def _canonical_request_content(
    *,
    image_sha256: str,
    latitude: float,
    longitude: float,
    location_source: str,
    gps_accuracy_m: float | None,
    reported_at: datetime | None,
    place_name: str | None,
    landmark: str | None,
    description: str | None,
    blocks_access: bool,
    contact_name: str | None,
    contact_phone: str | None,
) -> bytes:
    timestamp = None
    if reported_at is not None:
        timestamp = reported_at
        if timestamp.tzinfo is None:
            timestamp = timestamp.replace(tzinfo=timezone.utc)
        timestamp = timestamp.astimezone(timezone.utc).isoformat()
    content = {
        "photo_sha256": image_sha256,
        "latitude": latitude,
        "longitude": longitude,
        "location_source": location_source,
        "gps_accuracy_m": gps_accuracy_m,
        "reported_at": timestamp,
        "place_name": place_name,
        "landmark": landmark,
        "description": description,
        "blocks_access": blocks_access,
        "contact_name": contact_name,
        "contact_phone": contact_phone,
    }
    canonical = json.dumps(content, sort_keys=True, separators=(",", ":"), allow_nan=False)
    return canonical.encode("utf-8")


def _legacy_request_fingerprint(canonical_content: bytes) -> str:
    """Recreate the persisted pre-HMAC SHA-256 value for backward verification."""
    return hashlib.sha256(canonical_content).hexdigest()


def _request_fingerprint(
    *,
    canonical_content: bytes,
    device_id: uuid.UUID,
    client_report_uuid: uuid.UUID,
    key_id: str,
    key: bytes,
) -> str:
    """Create a versioned, citizen- and report-scoped HMAC-SHA256 fingerprint."""
    message = (
        b"cleankampala:report-idempotency:h1\x00"
        + device_id.bytes
        + client_report_uuid.bytes
        + canonical_content
    )
    digest = hmac.new(key, message, hashlib.sha256).hexdigest()
    return f"h1:{key_id}:{digest}"


def _fingerprint_matches(
    stored_fingerprint: str,
    *,
    canonical_content: bytes,
    legacy_fingerprint: str,
    device_id: uuid.UUID,
    client_report_uuid: uuid.UUID,
) -> bool:
    if not isinstance(stored_fingerprint, str):
        raise HTTPException(
            status_code=503,
            detail="Idempotency verification is temporarily unavailable.",
        )
    if re.fullmatch(r"[0-9a-f]{64}", stored_fingerprint):
        return hmac.compare_digest(stored_fingerprint, legacy_fingerprint)

    tagged = re.fullmatch(r"h1:([A-Za-z0-9_-]{1,32}):([0-9a-f]{64})", stored_fingerprint)
    if tagged is None:
        raise HTTPException(
            status_code=503,
            detail="Idempotency verification is temporarily unavailable.",
        )
    key_id, _stored_digest = tagged.groups()
    key = settings.report_fingerprint_hmac_keys().get(key_id)
    if key is None:
        raise HTTPException(
            status_code=503,
            detail="Idempotency verification is temporarily unavailable.",
        )
    expected = _request_fingerprint(
        canonical_content=canonical_content,
        device_id=device_id,
        client_report_uuid=client_report_uuid,
        key_id=key_id,
        key=key,
    )
    return hmac.compare_digest(stored_fingerprint, expected)


def _active_request_fingerprint(
    *,
    canonical_content: bytes,
    device_id: uuid.UUID,
    client_report_uuid: uuid.UUID,
) -> str:
    key_id = settings.report_fingerprint_hmac_key_id
    active_key = settings.report_fingerprint_hmac_key
    if key_id is None or active_key is None:
        raise HTTPException(
            status_code=503,
            detail="Idempotent report submission is not configured.",
        )
    return _request_fingerprint(
        canonical_content=canonical_content,
        device_id=device_id,
        client_report_uuid=client_report_uuid,
        key_id=key_id,
        key=active_key.get_secret_value().encode("utf-8"),
    )


def _idempotent_replay(
    db: Session,
    *,
    device_id: uuid.UUID,
    client_report_uuid: uuid.UUID,
    canonical_content: bytes,
    legacy_fingerprint: str,
) -> ReportCreated | None:
    row = db.execute(
        _report_query().where(
            WasteReport.citizen_device_id == device_id,
            WasteReport.client_report_uuid == client_report_uuid,
        )
    ).first()
    if row is None:
        return None
    if not _fingerprint_matches(
        row[0].client_request_hash,
        canonical_content=canonical_content,
        legacy_fingerprint=legacy_fingerprint,
        device_id=device_id,
        client_report_uuid=client_report_uuid,
    ):
        raise HTTPException(
            status_code=409,
            detail="Idempotency key was already used with different report content.",
        )
    return ReportCreated(
        report=_to_report_out(row[0], row.latitude, row.longitude),
        citizen_token=None,
        duplicate=True,
    )


@router.post("", response_model=ReportCreated, status_code=status.HTTP_201_CREATED)
async def submit_report(
    background_tasks: BackgroundTasks,
    photo: Annotated[UploadFile, File(description="Waste photo (JPEG, PNG or WebP; max 10 MB)")],
    latitude: Annotated[float, Form(ge=-90, le=90)],
    longitude: Annotated[float, Form(ge=-180, le=180)],
    location_source: Annotated[str, Form(pattern="^(gps|last_known|manual_pin)$")] = "gps",
    gps_accuracy_m: Annotated[float | None, Form(ge=0, le=100_000)] = None,
    reported_at: Annotated[datetime | None, Form()] = None,
    place_name: Annotated[str | None, Form(max_length=240)] = None,
    landmark: Annotated[str | None, Form(max_length=240)] = None,
    description: Annotated[str | None, Form(max_length=1000)] = None,
    blocks_access: Annotated[bool, Form()] = False,
    contact_name: Annotated[str | None, Form(max_length=120)] = None,
    contact_phone: Annotated[str | None, Form(max_length=32)] = None,
    idempotency_key: Annotated[uuid.UUID | None, Header(alias="Idempotency-Key")] = None,
    authorization: Annotated[str | None, Header()] = None,
    db: Session = Depends(get_db),
) -> ReportCreated:
    token: str | None = None
    device: CitizenDevice | None = None
    cleaned_contact_name = _clean_optional(contact_name)
    cleaned_contact_phone = _clean_optional(contact_phone)
    if (contact_name is not None or contact_phone is not None) and not (
        cleaned_contact_name or cleaned_contact_phone
    ):
        raise HTTPException(status_code=422, detail="Provide a non-empty contact name or phone.")
    if authorization:
        device = get_citizen_device(db, authorization)
    elif authorization is not None:
        raise HTTPException(status_code=401, detail="Citizen retrieval token is invalid.")
    if idempotency_key is not None and device is None:
        raise HTTPException(
            status_code=401,
            detail="A citizen session is required when using an idempotency key.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    image_bytes, suffix = await _read_valid_image(photo)
    image_sha256 = hashlib.sha256(image_bytes).hexdigest()
    canonical_content = _canonical_request_content(
        image_sha256=image_sha256,
        latitude=latitude,
        longitude=longitude,
        location_source=location_source,
        gps_accuracy_m=gps_accuracy_m,
        reported_at=reported_at,
        place_name=_clean_optional(place_name),
        landmark=_clean_optional(landmark),
        description=_clean_optional(description),
        blocks_access=blocks_access,
        contact_name=cleaned_contact_name,
        contact_phone=cleaned_contact_phone,
    )
    request_hash: str | None = None
    if idempotency_key is not None and device is not None:
        legacy_fingerprint = _legacy_request_fingerprint(canonical_content)
        replay = _idempotent_replay(
            db,
            device_id=device.id,
            client_report_uuid=idempotency_key,
            canonical_content=canonical_content,
            legacy_fingerprint=legacy_fingerprint,
        )
        if replay is not None:
            return replay
        request_hash = _active_request_fingerprint(
            canonical_content=canonical_content,
            device_id=device.id,
            client_report_uuid=idempotency_key,
        )

    if device is None:
        token = issue_citizen_token()
        device = CitizenDevice(token_hash=hash_citizen_token(token))
        db.add(device)
        db.flush()
    else:
        device.last_seen_at = datetime.now(timezone.utc)
    device_id = device.id

    report_id = uuid.uuid4()
    received_at = datetime.now(timezone.utc)
    client_time = reported_at or received_at
    if client_time.tzinfo is None:
        client_time = client_time.replace(tzinfo=timezone.utc)
    reference_code = f"KMP-{received_at.year}-{report_id.hex[:10].upper()}"
    relative_photo_path = Path("reports") / f"{report_id}{suffix}"
    upload_root = _upload_root()
    destination = upload_root / relative_photo_path
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_name(destination.name + ".part")
    try:
        temporary.write_bytes(image_bytes)
        temporary.replace(destination)
        report = WasteReport(
            id=report_id,
            reference_code=reference_code,
            citizen_device_id=device_id,
            client_report_uuid=idempotency_key,
            client_request_hash=request_hash if idempotency_key is not None else None,
            photo_path=relative_photo_path.as_posix(),
            photo_sha256=image_sha256,
            location=WKTElement(f"POINT({longitude} {latitude})", srid=4326),
            location_source=location_source,
            gps_accuracy_m=gps_accuracy_m,
            reported_at=client_time,
            place_name=place_name.strip() if place_name and place_name.strip() else None,
            landmark=landmark.strip() if landmark and landmark.strip() else None,
            description=description.strip() if description and description.strip() else None,
            blocks_access=blocks_access,
            ai_status="queued",
            collection_status="reported",
        )
        db.add(report)
        if cleaned_contact_name or cleaned_contact_phone:
            report.contact = ReportContact(
                contact_name=cleaned_contact_name,
                contact_phone=cleaned_contact_phone,
            )
        db.add(AIAnalysis(report_id=report_id, status="queued"))
        db.add(
            ReportStatusHistory(
                report_id=report_id,
                from_status=None,
                to_status="reported",
                actor_type="citizen",
                note="Report safely received by the backend.",
            )
        )
        db.commit()
        db.refresh(report)
    except IntegrityError as exc:
        db.rollback()
        destination.unlink(missing_ok=True)
        temporary.unlink(missing_ok=True)
        if idempotency_key is not None:
            replay = _idempotent_replay(
                db,
                device_id=device_id,
                client_report_uuid=idempotency_key,
                canonical_content=canonical_content,
                legacy_fingerprint=_legacy_request_fingerprint(canonical_content),
            )
            if replay is not None:
                return replay
        raise HTTPException(status_code=409, detail="Report reference already exists.") from exc
    except Exception:
        db.rollback()
        destination.unlink(missing_ok=True)
        temporary.unlink(missing_ok=True)
        raise

    row = _owned_report(db, device_id, reference_code)
    background_tasks.add_task(process_report_ai, report_id)
    return ReportCreated(report=_to_report_out(row[0], row.latitude, row.longitude), citizen_token=token)


@router.get("", response_model=ReportPage)
def list_reports(
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
    offset: Annotated[int, Query(ge=0)] = 0,
    collection_status: Annotated[
        Literal["reported", "verified", "assigned", "in_progress", "collected", "resolved", "rejected"] | None,
        Query(),
    ] = None,
    ai_status: Annotated[
        Literal["queued", "processing", "succeeded", "needs_review", "failed", "unavailable"] | None,
        Query(),
    ] = None,
    waste_category: Annotated[str | None, Query(max_length=80)] = None,
    division_id: uuid.UUID | None = None,
    latitude: Annotated[float | None, Query(ge=-90, le=90)] = None,
    longitude: Annotated[float | None, Query(ge=-180, le=180)] = None,
    radius_m: Annotated[float | None, Query(gt=0, le=50_000)] = None,
    min_lon: Annotated[float | None, Query(ge=-180, le=180)] = None,
    min_lat: Annotated[float | None, Query(ge=-90, le=90)] = None,
    max_lon: Annotated[float | None, Query(ge=-180, le=180)] = None,
    max_lat: Annotated[float | None, Query(ge=-90, le=90)] = None,
    device: CitizenDevice = Depends(require_citizen_device),
    db: Session = Depends(get_db),
) -> ReportPage:
    filters = [WasteReport.citizen_device_id == device.id]
    if collection_status:
        filters.append(WasteReport.collection_status == collection_status)
    if ai_status:
        filters.append(WasteReport.ai_status == ai_status)
    if waste_category:
        filters.append(WasteReport.waste_category == waste_category)
    if division_id:
        filters.append(WasteReport.division_id == division_id)
    if (latitude is None) != (longitude is None) or ((latitude is not None or longitude is not None) != (radius_m is not None)):
        raise HTTPException(status_code=422, detail="Provide latitude, longitude and radius_m together.")
    if latitude is not None and longitude is not None and radius_m is not None:
        point = func.ST_SetSRID(func.ST_MakePoint(longitude, latitude), 4326)
        filters.append(
            func.ST_DWithin(
                WasteReport.location,
                cast(point, Geography(geometry_type="POINT", srid=4326)),
                radius_m,
            )
        )
    bbox_values = (min_lon, min_lat, max_lon, max_lat)
    if any(value is not None for value in bbox_values):
        if any(value is None for value in bbox_values):
            raise HTTPException(status_code=422, detail="Provide all four bounding-box coordinates.")
        if min_lon >= max_lon or min_lat >= max_lat:
            raise HTTPException(status_code=422, detail="Bounding-box minimums must be below maximums.")
        envelope = func.ST_MakeEnvelope(min_lon, min_lat, max_lon, max_lat, 4326)
        geom = cast(WasteReport.location, Geometry(geometry_type="POINT", srid=4326))
        filters.append(func.ST_Intersects(geom, envelope))

    total = db.scalar(select(func.count()).select_from(WasteReport).where(*filters)) or 0
    rows = db.execute(
        _report_query().where(*filters).order_by(WasteReport.received_at.desc()).limit(limit).offset(offset)
    ).all()
    return ReportPage(
        items=[_to_report_out(row[0], row.latitude, row.longitude) for row in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.get("/{reference_code}", response_model=ReportOut)
def get_report(
    reference_code: str,
    device: CitizenDevice = Depends(require_citizen_device),
    db: Session = Depends(get_db),
) -> ReportOut:
    row = _owned_report(db, device.id, reference_code)
    return _to_report_out(row[0], row.latitude, row.longitude)


@router.get("/{reference_code}/photo")
def get_report_photo(
    reference_code: str,
    device: CitizenDevice = Depends(require_citizen_device),
    db: Session = Depends(get_db),
) -> FileResponse:
    row = _owned_report(db, device.id, reference_code)
    root = _upload_root()
    path = (root / row[0].photo_path).resolve()
    if root not in path.parents or not path.is_file():
        raise HTTPException(status_code=404, detail="Report photo is unavailable.")
    suffix = path.suffix.lower()
    media_type = {".jpg": "image/jpeg", ".png": "image/png", ".webp": "image/webp"}.get(suffix)
    if media_type is None:
        raise HTTPException(status_code=415, detail="Stored photo format is unsupported.")
    return FileResponse(path, media_type=media_type, filename=path.name)


@router.get("/{reference_code}/annotated-photo")
def get_annotated_report_photo(
    reference_code: str,
    device: CitizenDevice = Depends(require_citizen_device),
    db: Session = Depends(get_db),
) -> FileResponse:
    row = _owned_report(db, device.id, reference_code)
    root = _upload_root()
    original = Path(row[0].photo_path)
    annotated = (root / original.with_name(f"{original.stem}_annotated.jpg")).resolve()
    if root not in annotated.parents or not annotated.is_file():
        raise HTTPException(status_code=404, detail="Annotated report photo is not available yet.")
    return FileResponse(annotated, media_type="image/jpeg", filename=annotated.name)


@router.get("/{reference_code}/contact", response_model=ReportContactOut)
def get_report_contact(
    reference_code: str,
    device: CitizenDevice = Depends(require_citizen_device),
    db: Session = Depends(get_db),
) -> ReportContact:
    row = _owned_report(db, device.id, reference_code)
    contact = db.get(ReportContact, row[0].id)
    if contact is None:
        raise HTTPException(status_code=404, detail="Report contact information not found.")
    return contact


@router.get("/{reference_code}/ai-analysis", response_model=list[AIAnalysisOut])
def get_ai_analysis(
    reference_code: str,
    device: CitizenDevice = Depends(require_citizen_device),
    db: Session = Depends(get_db),
) -> list[dict]:
    row = _owned_report(db, device.id, reference_code)
    analyses = list(
        db.scalars(
            select(AIAnalysis).where(AIAnalysis.report_id == row[0].id).order_by(AIAnalysis.created_at)
        )
    )
    original = Path(row[0].photo_path)
    annotated = (original.parent / f"{original.stem}_annotated.jpg").as_posix()
    root = _upload_root()
    annotated_file = (root / annotated).resolve()
    annotated_available = root in annotated_file.parents and annotated_file.is_file()
    results = []
    for analysis in analyses:
        payload = AIAnalysisOut.model_validate(analysis).model_dump(mode="json")
        detections = analysis.detections
        if isinstance(detections, dict):
            payload["detection_count"] = detections.get("detection_count", 0)
            payload["coverage_percentage"] = detections.get("coverage_percentage")
            payload["image_width"] = detections.get("image_width")
            payload["image_height"] = detections.get("image_height")
            payload["detections"] = detections.get("items", [])
        else:
            payload["detection_count"] = 0
            payload["coverage_percentage"] = None
            payload["image_width"] = None
            payload["image_height"] = None
            payload["detections"] = []
        payload["original_photo_url"] = f"/v1/reports/{reference_code}/photo"
        payload["annotated_photo_url"] = (
            f"/v1/reports/{reference_code}/annotated-photo" if annotated_available else None
        )
        results.append(payload)
    return results


@router.get("/{reference_code}/status-history", response_model=list[StatusHistoryOut])
def get_status_history(
    reference_code: str,
    device: CitizenDevice = Depends(require_citizen_device),
    db: Session = Depends(get_db),
) -> list[ReportStatusHistory]:
    row = _owned_report(db, device.id, reference_code)
    return list(
        db.scalars(
            select(ReportStatusHistory)
            .where(ReportStatusHistory.report_id == row[0].id)
            .order_by(ReportStatusHistory.changed_at)
        )
    )
