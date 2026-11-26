"""Persistence and lifecycle handling for in-process report AI tasks."""

from __future__ import annotations

import logging
import uuid
from datetime import datetime, timezone
from pathlib import Path

from sqlalchemy import select

from .ai_inference import InferenceError, requires_manual_review, run_inference
from .config import settings
from .database import SessionLocal
from .models import AIAnalysis, WasteReport
from .priority import clear_priority, recalculate_priority_for_collection

logger = logging.getLogger(__name__)


def process_report_ai(report_id: uuid.UUID) -> None:
    """Process one queued report; the report is committed before this is called."""
    with SessionLocal() as db:
        report = db.scalar(
            select(WasteReport)
            .where(WasteReport.id == report_id, WasteReport.ai_status == "queued")
            .with_for_update(skip_locked=True)
        )
        if report is None:
            return
        analysis = db.scalar(
            select(AIAnalysis)
            .where(AIAnalysis.report_id == report_id, AIAnalysis.status == "queued")
            .order_by(AIAnalysis.created_at)
            .with_for_update(skip_locked=True)
        )
        if analysis is None:
            report.ai_status = "unavailable"
            db.commit()
            logger.error("Queued report %s has no queued AI analysis row.", report_id)
            return

        stored_photo_path = report.photo_path
        report.ai_status = "processing"
        analysis.status = "processing"
        db.commit()

        upload_root = Path(settings.upload_dir)
        if not upload_root.is_absolute():
            upload_root = Path(__file__).resolve().parents[1] / upload_root
        upload_root = upload_root.resolve()
        original_path = (upload_root / stored_photo_path).resolve()
        if upload_root not in original_path.parents:
            _finish_failure(db, report, analysis, "invalid_image", "Report image path is invalid.")
            return
        annotated_relative = Path(stored_photo_path).with_name(
            f"{Path(stored_photo_path).stem}_annotated.jpg"
        )
        annotated_path = (upload_root / annotated_relative).resolve()
        if upload_root not in annotated_path.parents:
            _finish_failure(db, report, analysis, "invalid_image", "Report image path is invalid.")
            return

        try:
            result = run_inference(
                original_path,
                annotated_path,
                model_path=settings.ai_model_path,
                candidate_confidence_threshold=settings.ai_candidate_confidence_threshold,
                image_size=settings.ai_image_size,
            )
        except InferenceError as exc:
            _finish_failure(db, report, analysis, exc.error_code, str(exc))
            return
        except Exception:
            logger.exception("Unexpected error processing report %s with AI.", report_id)
            _finish_failure(
                db, report, analysis, "inference_failed", "Waste detection could not be completed."
            )
            return

        low_confidence = requires_manual_review(
            result.detections, settings.ai_manual_review_threshold
        )
        analysis.status = (
            "needs_review"
            if result.detection_count == 0 or low_confidence
            else "succeeded"
        )
        analysis.model_name = "YOLOv11 Nano waste detector"
        analysis.model_version = "ultralytics-8.4.216"
        analysis.waste_category = (
            result.detections[0]["class_name"] if result.detection_count else None
        )
        analysis.confidence = max(
            (item["confidence"] for item in result.detections), default=None
        )
        analysis.detections = {
            "items": result.detections,
            "detection_count": result.detection_count,
            "coverage_ratio": result.coverage_ratio,
            "coverage_percentage": result.coverage_percentage,
            "image_width": result.image_width,
            "image_height": result.image_height,
        }
        analysis.coverage_ratio = result.coverage_ratio
        analysis.needs_review = result.detection_count == 0 or low_confidence
        analysis.processing_ms = result.processing_ms
        analysis.error_code = None
        analysis.processed_at = datetime.now(timezone.utc)
        report.ai_status = analysis.status
        report.waste_category = analysis.waste_category
        report.ai_confidence = analysis.confidence
        report.coverage_ratio = result.coverage_ratio
        if analysis.status == "succeeded":
            recalculate_priority_for_collection(
                report, analysis, now=analysis.processed_at
            )
        else:
            clear_priority(report, analysis)
        try:
            db.commit()
        except Exception:
            logger.exception("Could not persist AI results for report %s.", report_id)
            _record_persistence_failure(db, report_id)


def _finish_failure(
    db,
    report: WasteReport,
    analysis: AIAnalysis,
    error_code: str,
    safe_message: str,
) -> None:
    logger.warning("AI analysis for report %s failed (%s): %s", report.id, error_code, safe_message)
    analysis.status = "failed"
    analysis.error_code = error_code[:80]
    analysis.needs_review = True
    analysis.processed_at = datetime.now(timezone.utc)
    report.ai_status = "failed"
    clear_priority(report, analysis)
    try:
        db.commit()
    except Exception:
        logger.exception("Could not persist the failed AI status for report %s.", report.id)
        db.rollback()


def _record_persistence_failure(db, report_id: uuid.UUID) -> None:
    """Best-effort failure state if saving the successful inference result failed."""
    db.rollback()
    try:
        report = db.get(WasteReport, report_id)
        analysis = db.scalar(
            select(AIAnalysis)
            .where(AIAnalysis.report_id == report_id)
            .order_by(AIAnalysis.created_at.desc())
        )
        if report is None or analysis is None:
            return
        report.ai_status = "failed"
        analysis.status = "failed"
        analysis.error_code = "result_persistence_failed"
        analysis.needs_review = True
        analysis.processed_at = datetime.now(timezone.utc)
        db.commit()
    except Exception:
        logger.exception("Could not record AI persistence failure for report %s.", report_id)
        db.rollback()
