from __future__ import annotations

import io
import secrets
import uuid
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field

import pytest
from fastapi.testclient import TestClient
from PIL import Image
from sqlalchemy import delete, select

from app.collector_logic import hash_collector_password
from app.database import SessionLocal
from app.main import app
from app.models import (
    AIAnalysis,
    CollectionTeam,
    CollectionTeamMember,
    CollectorSession,
    ReportAssignment,
    ReportStatusHistory,
    WasteReport,
)


@dataclass(frozen=True)
class _CollectorAccount:
    team_id: uuid.UUID
    member_id: uuid.UUID
    email: str
    password: str = field(repr=False)
    team_name: str


def _image_bytes() -> bytes:
    image = Image.new("RGB", (12, 12), (24, 90, 40))
    output = io.BytesIO()
    image.save(output, format="PNG")
    return output.getvalue()


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setattr("app.reports.process_report_ai", lambda report_id: None)
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture(scope="module")
def collector_accounts():
    suffix = uuid.uuid4().hex[:12]
    password = secrets.token_urlsafe(24)
    team_ids = [uuid.uuid4(), uuid.uuid4()]
    member_ids = [uuid.uuid4(), uuid.uuid4()]
    account_rows = [
        _CollectorAccount(
            team_id=team_ids[index],
            member_id=member_ids[index],
            email=f"collector-queue-{suffix}-{index}@example.test",
            password=password,
            team_name=f"Queue Test Team {suffix}-{index}",
        )
        for index in range(2)
    ]
    with SessionLocal.begin() as session:
        for account in account_rows:
            session.add(
                CollectionTeam(
                    id=account.team_id,
                    name=account.team_name,
                    active=True,
                )
            )
            session.add(
                CollectionTeamMember(
                    id=account.member_id,
                    team_id=account.team_id,
                    name=f"Queue Collector {account.team_name[-1]}",
                    email=account.email,
                    password_hash=hash_collector_password(password),
                    role="collector",
                    active=True,
                )
            )
    yield account_rows

    with SessionLocal.begin() as session:
        session.execute(
            delete(ReportAssignment).where(ReportAssignment.team_id.in_(team_ids))
        )
        session.execute(
            delete(CollectorSession).where(CollectorSession.member_id.in_(member_ids))
        )
        session.execute(
            delete(CollectionTeamMember).where(CollectionTeamMember.id.in_(member_ids))
        )
        session.execute(delete(CollectionTeam).where(CollectionTeam.id.in_(team_ids)))


def _login(client: TestClient, account: _CollectorAccount) -> str:
    response = client.post(
        "/v1/collector/session",
        json={"email": account.email, "password": account.password},
    )
    assert response.status_code == 200, response.text
    return response.json()["access_token"]


def _submit_report(client: TestClient, isolated_test_environment) -> dict:
    session = client.post("/v1/citizen/session")
    assert session.status_code == 201, session.text
    citizen_token = session.json()["citizen_token"]
    response = client.post(
        "/v1/reports",
        headers={
            "Authorization": f"Bearer {citizen_token}",
            "Idempotency-Key": str(uuid.uuid4()),
        },
        data={
            "latitude": "0.313",
            "longitude": "32.582",
            "location_source": "manual_pin",
            "description": "Collector queue integration report",
        },
        files={"photo": ("waste.png", _image_bytes(), "image/png")},
    )
    assert response.status_code == 201, response.text
    report = response.json()["report"]
    isolated_test_environment.add(uuid.UUID(report["id"]))
    return report


def _set_report_state(
    report_id: str,
    *,
    collection_status: str,
    ai_status: str,
    needs_review: bool,
    score: int | None,
    priority_level: str | None,
) -> None:
    with SessionLocal.begin() as session:
        report = session.get(WasteReport, uuid.UUID(report_id))
        assert report is not None
        report.collection_status = collection_status
        report.ai_status = ai_status
        report.priority_score = score
        report.priority_level = priority_level
        report.severity = "High" if score is not None else None
        analysis = session.scalar(
            select(AIAnalysis)
            .where(AIAnalysis.report_id == report.id)
            .order_by(AIAnalysis.created_at.desc())
            .limit(1)
        )
        if analysis is None:
            analysis = AIAnalysis(report_id=report.id, status=ai_status)
            session.add(analysis)
        analysis.status = ai_status
        analysis.needs_review = needs_review


def _report_json(client: TestClient, report: dict, token: str) -> dict:
    response = client.get(
        "/v1/collector/available-reports",
        headers={"Authorization": f"Bearer {token}"},
        params={"limit": "100"},
    )
    assert response.status_code == 200, response.text
    return next(
        item for item in response.json()["items"] if item["id"] == report["id"]
    )


def test_needs_review_report_is_claimable_and_requires_collector_verification(
    client,
    collector_accounts,
    isolated_test_environment,
):
    report = _submit_report(client, isolated_test_environment)
    _set_report_state(
        report["id"],
        collection_status="reported",
        ai_status="needs_review",
        needs_review=True,
        score=None,
        priority_level=None,
    )
    token = _login(client, collector_accounts[0])

    available = _report_json(client, report, token)
    assert available["reference_code"] == report["reference_code"]
    assert available["ai_status"] == "needs_review"
    assert available["ai_needs_review"] is True
    assert available["field_verification_status"] == "required"
    assert available["assignment_status"] == "unassigned"
    assert available["claimable"] is True
    assert available["claim_block_reason"] is None
    assert available["severity"] is None
    assert available["priority_score"] is None
    assert available["priority_level"] is None
    assert available["original_photo_url"].endswith(
        f"/available-reports/{report['id']}/photos/original"
    )

    photo = client.get(
        available["original_photo_url"],
        headers={"Authorization": f"Bearer {token}"},
    )
    assert photo.status_code == 200
    assert photo.headers["content-type"] == "image/png"
    assert photo.content == _image_bytes()

    claim = client.post(
        f"/v1/collector/available-reports/{report['id']}/claim",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert claim.status_code == 200, claim.text
    task = claim.json()
    assignment_id = task["id"]
    assert task["report_status"] == "assigned"
    assert task["ai"]["status"] == "needs_review"
    assert task["ai"]["needs_review"] is True

    premature_start = client.post(
        f"/v1/collector/tasks/{assignment_id}/start",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert premature_start.status_code == 409

    other_team_token = _login(client, collector_accounts[1])
    unauthorized_verify = client.post(
        f"/v1/collector/tasks/{assignment_id}/verify",
        headers={"Authorization": f"Bearer {other_team_token}"},
        json={"waste_found": True},
    )
    assert unauthorized_verify.status_code == 404

    verified = client.post(
        f"/v1/collector/tasks/{assignment_id}/verify",
        headers={"Authorization": f"Bearer {token}"},
        json={"waste_found": True},
    )
    assert verified.status_code == 200, verified.text
    assert verified.json()["report_status"] == "verified"
    assert verified.json()["ai"]["status"] == "needs_review"
    assert verified.json()["ai"]["needs_review"] is True
    duplicate_verify = client.post(
        f"/v1/collector/tasks/{assignment_id}/verify",
        headers={"Authorization": f"Bearer {token}"},
        json={"waste_found": True},
    )
    assert duplicate_verify.status_code == 409

    with SessionLocal() as session:
        history = session.scalar(
            select(ReportStatusHistory).where(
                ReportStatusHistory.report_id == uuid.UUID(report["id"]),
                ReportStatusHistory.to_status == "verified",
            )
        )
        stored_report = session.get(WasteReport, uuid.UUID(report["id"]))
        assert history is not None
        assert history.actor_member_id == collector_accounts[0].member_id
        assert str(collector_accounts[0].team_id) in (history.note or "")
        assert stored_report is not None
        assert stored_report.ai_status == "needs_review"

    started = client.post(
        f"/v1/collector/tasks/{assignment_id}/start",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert started.status_code == 200, started.text
    assert started.json()["report_status"] == "in_progress"
    collected = client.post(
        f"/v1/collector/tasks/{assignment_id}/collection",
        headers={
            "Authorization": f"Bearer {token}",
            "Idempotency-Key": str(uuid.uuid4()),
        },
    )
    assert collected.status_code == 200, collected.text
    assert collected.json()["report_status"] == "collected"
    assert collected.json()["ai"]["status"] == "needs_review"


def test_successful_ai_report_also_requires_field_verification_before_collection(
    client, collector_accounts, isolated_test_environment
):
    report = _submit_report(client, isolated_test_environment)
    _set_report_state(
        report["id"], collection_status="reported", ai_status="succeeded",
        needs_review=False, score=25, priority_level="medium",
    )
    token = _login(client, collector_accounts[0])
    available = _report_json(client, report, token)
    assert available["claimable"] is True
    assert available["field_verification_status"] == "required"
    claimed = client.post(
        f"/v1/collector/available-reports/{report['id']}/claim",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert claimed.status_code == 200, claimed.text
    assignment_id = claimed.json()["id"]
    blocked_start = client.post(
        f"/v1/collector/tasks/{assignment_id}/start",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert blocked_start.status_code == 409
    verified = client.post(
        f"/v1/collector/tasks/{assignment_id}/verify",
        headers={"Authorization": f"Bearer {token}"},
        json={"waste_found": True},
    )
    assert verified.status_code == 200, verified.text
    started = client.post(
        f"/v1/collector/tasks/{assignment_id}/start",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert started.status_code == 200, started.text


def test_rejection_requires_reason_and_cannot_be_claimed_or_collected_again(
    client, collector_accounts, isolated_test_environment
):
    report = _submit_report(client, isolated_test_environment)
    _set_report_state(
        report["id"], collection_status="reported", ai_status="needs_review",
        needs_review=True, score=None, priority_level=None,
    )
    token = _login(client, collector_accounts[0])
    claimed = client.post(
        f"/v1/collector/available-reports/{report['id']}/claim",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert claimed.status_code == 200, claimed.text
    assignment_id = claimed.json()["id"]
    missing_reason = client.post(
        f"/v1/collector/tasks/{assignment_id}/reject",
        headers={"Authorization": f"Bearer {token}"},
        json={"reason": "  "},
    )
    assert missing_reason.status_code == 422
    rejected = client.post(
        f"/v1/collector/tasks/{assignment_id}/reject",
        headers={"Authorization": f"Bearer {token}"},
        json={"reason": "Waste heap was not present at the reported location."},
    )
    assert rejected.status_code == 200, rejected.text
    assert rejected.json()["report_status"] == "rejected"
    assert rejected.json()["assignment_status"] == "cancelled"
    assert rejected.json()["ai"]["status"] == "needs_review"
    queue = client.get(
        "/v1/collector/available-reports",
        headers={"Authorization": f"Bearer {token}"},
    ).json()
    assert all(item["id"] != report["id"] for item in queue["items"])
    reclaim = client.post(
        f"/v1/collector/available-reports/{report['id']}/claim",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert reclaim.status_code == 409
    start = client.post(
        f"/v1/collector/tasks/{assignment_id}/start",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert start.status_code == 409
    collect = client.post(
        f"/v1/collector/tasks/{assignment_id}/collection",
        headers={
            "Authorization": f"Bearer {token}",
            "Idempotency-Key": str(uuid.uuid4()),
        },
    )
    assert collect.status_code == 409
    with SessionLocal() as session:
        history = session.scalar(
            select(ReportStatusHistory).where(
                ReportStatusHistory.report_id == uuid.UUID(report["id"]),
                ReportStatusHistory.to_status == "rejected",
            )
        )
        assert history is not None
        assert history.actor_member_id == collector_accounts[0].member_id
        assert "not present" in (history.note or "")


def test_unassigned_report_cannot_be_field_verified(
    client, collector_accounts, isolated_test_environment
):
    report = _submit_report(client, isolated_test_environment)
    _set_report_state(
        report["id"], collection_status="reported", ai_status="succeeded",
        needs_review=False, score=10, priority_level="low",
    )
    token = _login(client, collector_accounts[0])
    response = client.post(
        f"/v1/collector/tasks/{report['id']}/verify",
        headers={"Authorization": f"Bearer {token}"},
        json={"waste_found": True},
    )
    assert response.status_code == 404


def test_queue_orders_by_priority_then_submission_time(
    client,
    collector_accounts,
    isolated_test_environment,
):
    token = _login(client, collector_accounts[0])
    low = _submit_report(client, isolated_test_environment)
    high = _submit_report(client, isolated_test_environment)
    medium = _submit_report(client, isolated_test_environment)
    for report, score, level in (
        (low, 1, "low"),
        (high, 100, "high"),
        (medium, 50, "medium"),
    ):
        _set_report_state(
            report["id"],
            collection_status="verified",
            ai_status="succeeded",
            needs_review=False,
            score=score,
            priority_level=level,
        )

    response = client.get(
        "/v1/collector/available-reports",
        headers={"Authorization": f"Bearer {token}"},
        params={"limit": "100"},
    )
    assert response.status_code == 200, response.text
    ids = [item["id"] for item in response.json()["items"]]
    assert ids.index(high["id"]) < ids.index(medium["id"]) < ids.index(low["id"])


def test_claim_assigns_to_authenticated_team_and_removes_queue_item(
    client,
    collector_accounts,
    isolated_test_environment,
):
    report = _submit_report(client, isolated_test_environment)
    _set_report_state(
        report["id"],
        collection_status="verified",
        ai_status="succeeded",
        needs_review=False,
        score=25,
        priority_level="high",
    )
    account = collector_accounts[0]
    token = _login(client, account)
    before = _report_json(client, report, token)
    assert before["claimable"] is True
    assert before["field_verification_status"] == "required"

    claimed = client.post(
        f"/v1/collector/available-reports/{report['id']}/claim",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert claimed.status_code == 200, claimed.text
    task = claimed.json()
    assert task["report_id"] == report["id"]
    assert task["team_id"] == str(account.team_id)
    assert task["assignment_status"] == "assigned"
    assert task["report_status"] == "assigned"

    tasks = client.get(
        "/v1/collector/tasks",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert tasks.status_code == 200, tasks.text
    assert any(item["report_id"] == report["id"] for item in tasks.json()["items"])

    queue = client.get(
        "/v1/collector/available-reports",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert all(item["id"] != report["id"] for item in queue.json()["items"])

    with SessionLocal() as session:
        assignments = session.scalars(
            select(ReportAssignment).where(
                ReportAssignment.report_id == uuid.UUID(report["id"]),
                ReportAssignment.status.in_(("assigned", "accepted", "in_progress")),
            )
        ).all()
        histories = session.scalars(
            select(ReportStatusHistory).where(
                ReportStatusHistory.report_id == uuid.UUID(report["id"]),
                ReportStatusHistory.to_status == "assigned",
            )
        ).all()
        stored_report = session.get(WasteReport, uuid.UUID(report["id"]))
        assert len(assignments) == 1
        assert len(histories) == 1
        assert histories[0].actor_member_id == account.member_id
        assert stored_report is not None
        assert stored_report.assigned_team_id == account.team_id


def test_another_team_cannot_claim_the_same_report(
    client,
    collector_accounts,
    isolated_test_environment,
):
    report = _submit_report(client, isolated_test_environment)
    _set_report_state(
        report["id"],
        collection_status="verified",
        ai_status="succeeded",
        needs_review=False,
        score=10,
        priority_level="medium",
    )
    first_token = _login(client, collector_accounts[0])
    second_token = _login(client, collector_accounts[1])

    def claim(token: str):
        with TestClient(app) as concurrent_client:
            return concurrent_client.post(
                f"/v1/collector/available-reports/{report['id']}/claim",
                headers={"Authorization": f"Bearer {token}"},
            )

    with ThreadPoolExecutor(max_workers=2) as executor:
        responses = list(executor.map(claim, (first_token, second_token)))

    assert sorted(response.status_code for response in responses) == [200, 409]
    winning_response = next(response for response in responses if response.status_code == 200)
    losing_response = next(response for response in responses if response.status_code == 409)
    assert "claimed by a team" in losing_response.json()["detail"].lower()
    winning_team_id = winning_response.json()["team_id"]
    assert winning_team_id in {
        str(collector_accounts[0].team_id),
        str(collector_accounts[1].team_id),
    }
    with SessionLocal() as session:
        assignments = session.scalars(
            select(ReportAssignment).where(
                ReportAssignment.report_id == uuid.UUID(report["id"]),
                ReportAssignment.status.in_(("assigned", "accepted", "in_progress")),
            )
        ).all()
        assert len(assignments) == 1
        assert str(assignments[0].team_id) == winning_team_id


def test_queue_and_claim_require_collector_authentication(
    client,
    isolated_test_environment,
):
    report = _submit_report(client, isolated_test_environment)
    queue = client.get("/v1/collector/available-reports")
    claim = client.post(f"/v1/collector/available-reports/{report['id']}/claim")
    assert queue.status_code == 401
    assert claim.status_code == 401
