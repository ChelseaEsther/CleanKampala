from datetime import datetime, timedelta, timezone
from types import SimpleNamespace

import pytest

from app.priority import (
    calculate_priority,
    recalculate_priority_for_collection,
    severity_for_coverage,
)


NOW = datetime(2026, 11, 24, 12, 0, tzinfo=timezone.utc)


@pytest.mark.parametrize(
    ("coverage", "expected"),
    [
        (0.0, "Low"),
        (0.199999, "Low"),
        (0.20, "Medium"),
        (0.499999, "Medium"),
        (0.50, "High"),
        (1.0, "High"),
    ],
)
def test_severity_coverage_thresholds_and_boundaries(coverage, expected):
    assert severity_for_coverage(coverage) == expected


@pytest.mark.parametrize(
    ("coverage", "expected_severity", "expected_points"),
    [(0.10, "Low", 1), (0.30, "Medium", 2), (0.80, "High", 3)],
)
def test_each_severity_contributes_approved_points(
    coverage, expected_severity, expected_points
):
    result = calculate_priority(
        coverage_ratio=coverage,
        blocks_access=False,
        reported_at=NOW,
        now=NOW,
    )
    assert result.severity == expected_severity
    assert result.priority_score == expected_points


def test_access_obstruction_adds_two_points():
    without_obstruction = calculate_priority(
        coverage_ratio=0.10,
        blocks_access=False,
        reported_at=NOW,
        now=NOW,
    )
    with_obstruction = calculate_priority(
        coverage_ratio=0.10,
        blocks_access=True,
        reported_at=NOW,
        now=NOW,
    )
    assert with_obstruction.priority_score == without_obstruction.priority_score + 2
    assert with_obstruction.priority_breakdown["blocks_access_points"] == 2


@pytest.mark.parametrize(
    ("elapsed", "expected_bonus"),
    [
        (timedelta(hours=71, minutes=59), 0),
        (timedelta(hours=72), 0),
        (timedelta(hours=72, seconds=1), 1),
    ],
)
def test_age_bonus_only_applies_after_72_elapsed_hours(elapsed, expected_bonus):
    result = calculate_priority(
        coverage_ratio=0.10,
        blocks_access=False,
        reported_at=NOW - elapsed,
        now=NOW,
    )
    assert result.priority_breakdown["age_bonus_points"] == expected_bonus
    assert result.priority_score == 1 + expected_bonus


@pytest.mark.parametrize(
    ("coverage", "blocks_access", "age", "expected_score", "expected_level"),
    [
        (0.10, True, timedelta(0), 3, "Low"),
        (0.20, True, timedelta(0), 4, "Medium"),
        (0.50, True, timedelta(0), 5, "Medium"),
        (0.50, True, timedelta(hours=72, seconds=1), 6, "High"),
    ],
)
def test_priority_level_boundaries(
    coverage, blocks_access, age, expected_score, expected_level
):
    result = calculate_priority(
        coverage_ratio=coverage,
        blocks_access=blocks_access,
        reported_at=NOW - age,
        now=NOW,
    )
    assert result.priority_score == expected_score
    assert result.priority_level == expected_level


def test_breakdown_explains_each_contribution():
    result = calculate_priority(
        coverage_ratio=0.30,
        blocks_access=True,
        reported_at=NOW - timedelta(hours=73),
        now=NOW,
    )
    assert result.priority_breakdown == {
        "coverage_ratio": 0.3,
        "severity": "Medium",
        "severity_points": 2,
        "blocks_access": True,
        "blocks_access_points": 2,
        "reported_at": (NOW - timedelta(hours=73)).isoformat(),
        "reported_age_hours": 73.0,
        "age_bonus_threshold_hours": 72.0,
        "age_bonus_applied": True,
        "age_bonus_points": 1,
        "priority_score": 5,
        "priority_level": "Medium",
    }


def _report(ai_status, collection_status="reported", **values):
    defaults = {
        "ai_status": ai_status,
        "collection_status": collection_status,
        "coverage_ratio": 0.30,
        "blocks_access": False,
        "reported_at": NOW,
        "severity": None,
        "priority_score": None,
        "priority_level": None,
        "priority_breakdown": None,
    }
    defaults.update(values)
    return SimpleNamespace(**defaults)


def test_needs_review_is_excluded_until_human_verifies():
    report = _report("needs_review")
    analysis = SimpleNamespace(severity=None)
    assert recalculate_priority_for_collection(report, analysis, now=NOW) is None
    assert report.severity is None
    assert report.priority_score is None
    assert report.priority_level is None
    assert report.priority_breakdown is None
    assert analysis.severity is None

    report.collection_status = "verified"
    result = recalculate_priority_for_collection(report, analysis, now=NOW)
    assert result is not None
    assert report.severity == "Medium"
    assert report.priority_score == 2
    assert analysis.severity == "Medium"


def test_failed_results_remain_unassigned():
    report = _report("failed")
    assert recalculate_priority_for_collection(report, now=NOW) is None
    assert report.severity is None
    assert report.priority_score is None
    assert report.priority_level is None
    assert report.priority_breakdown is None


@pytest.mark.parametrize("status", ["queued", "processing"])
def test_queued_and_processing_reports_wait_without_calculation(status):
    report = _report(status)
    assert recalculate_priority_for_collection(report, now=NOW) is None
    assert report.severity is None
    assert report.priority_score is None


def test_successful_report_priority_recalculates_as_age_crosses_threshold():
    report = _report("succeeded", reported_at=NOW - timedelta(hours=71))
    before = recalculate_priority_for_collection(report, now=NOW)
    assert before is not None
    assert before.priority_score == 2

    after = recalculate_priority_for_collection(
        report, now=NOW + timedelta(hours=2, seconds=1)
    )
    much_later = recalculate_priority_for_collection(
        report, now=NOW + timedelta(days=10)
    )
    assert after is not None and after.priority_score == 3
    assert much_later is not None and much_later.priority_score == 3
    assert report.priority_breakdown["age_bonus_points"] == 1


@pytest.mark.parametrize("coverage", [-0.01, 1.01, float("nan"), float("inf")])
def test_invalid_coverage_is_rejected(coverage):
    with pytest.raises(ValueError):
        severity_for_coverage(coverage)
