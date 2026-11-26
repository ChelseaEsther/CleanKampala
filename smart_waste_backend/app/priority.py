"""Severity and explainable collection-priority calculations."""

from __future__ import annotations

import math
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Any


AGE_BONUS_AFTER = timedelta(hours=72)

_SEVERITY_POINTS = {"Low": 1, "Medium": 2, "High": 3}


@dataclass(frozen=True)
class PriorityAssessment:
    severity: str
    priority_score: int
    priority_level: str
    priority_breakdown: dict[str, Any]


def severity_for_coverage(coverage_ratio: float) -> str:
    """Map an image-coverage ratio to a severity label."""
    ratio = _validated_coverage(coverage_ratio)
    if ratio < 0.20:
        return "Low"
    if ratio < 0.50:
        return "Medium"
    return "High"


def calculate_priority(
    *,
    coverage_ratio: float,
    blocks_access: bool,
    reported_at: datetime,
    now: datetime | None = None,
) -> PriorityAssessment:
    """Calculate severity and a one-time report-age priority bonus."""
    ratio = _validated_coverage(coverage_ratio)
    if not isinstance(blocks_access, bool):
        raise ValueError("blocks_access must be a boolean")

    report_time = _as_utc(reported_at)
    evaluated_at = _as_utc(now or datetime.now(timezone.utc))
    elapsed_hours = (evaluated_at - report_time).total_seconds() / 3600
    severity = severity_for_coverage(ratio)
    severity_points = _SEVERITY_POINTS[severity]
    access_points = 2 if blocks_access else 0
    age_points = 1 if evaluated_at - report_time > AGE_BONUS_AFTER else 0
    score = severity_points + access_points + age_points
    level = "Low" if score <= 3 else "Medium" if score <= 5 else "High"

    breakdown = {
        "coverage_ratio": ratio,
        "severity": severity,
        "severity_points": severity_points,
        "blocks_access": blocks_access,
        "blocks_access_points": access_points,
        "reported_at": report_time.isoformat(),
        "reported_age_hours": round(max(0.0, elapsed_hours), 2),
        "age_bonus_threshold_hours": AGE_BONUS_AFTER.total_seconds() / 3600,
        "age_bonus_applied": age_points == 1,
        "age_bonus_points": age_points,
        "priority_score": score,
        "priority_level": level,
    }
    return PriorityAssessment(severity, score, level, breakdown)


def apply_priority(report: Any, assessment: PriorityAssessment, analysis: Any = None) -> None:
    """Copy a calculated assessment onto existing ORM model fields."""
    report.severity = assessment.severity
    report.priority_score = assessment.priority_score
    report.priority_level = assessment.priority_level
    report.priority_breakdown = assessment.priority_breakdown
    if analysis is not None:
        analysis.severity = assessment.severity


def clear_priority(report: Any, analysis: Any = None) -> None:
    """Leave final severity and priority unset when evidence is not approved."""
    report.severity = None
    report.priority_score = None
    report.priority_level = None
    report.priority_breakdown = None
    if analysis is not None:
        analysis.severity = None


def recalculate_priority_for_collection(
    report: Any,
    analysis: Any = None,
    *,
    now: datetime | None = None,
) -> PriorityAssessment | None:
    """Recalculate an eligible report when it is evaluated for collection.

    A successful AI result is eligible. A needs-review result is eligible only
    after the collection workflow has marked it verified by a human.
    """
    ai_status = report.ai_status
    analysis_status = getattr(analysis, "status", None)
    is_successful = ai_status == "succeeded" and analysis_status in {
        None,
        "succeeded",
    }
    is_human_verified = (
        ai_status == "needs_review"
        and report.collection_status == "verified"
        and analysis_status in {None, "needs_review"}
    )
    if not (is_successful or is_human_verified):
        return None
    if report.coverage_ratio is None:
        return None

    assessment = calculate_priority(
        coverage_ratio=report.coverage_ratio,
        blocks_access=report.blocks_access,
        reported_at=report.reported_at,
        now=now,
    )
    apply_priority(report, assessment, analysis)
    return assessment


def _validated_coverage(value: float) -> float:
    try:
        ratio = float(value)
    except (TypeError, ValueError) as exc:
        raise ValueError("coverage_ratio must be a number between 0 and 1") from exc
    if not math.isfinite(ratio) or not 0.0 <= ratio <= 1.0:
        raise ValueError("coverage_ratio must be a number between 0 and 1")
    return ratio


def _as_utc(value: datetime) -> datetime:
    if not isinstance(value, datetime):
        raise ValueError("report timestamps must be datetimes")
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)
