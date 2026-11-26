from __future__ import annotations

import io
import hashlib
import json
import secrets
import uuid
from concurrent.futures import ThreadPoolExecutor

import pytest
from fastapi.testclient import TestClient
from PIL import Image
from pydantic import SecretStr

from app.config import settings
from app.database import SessionLocal
from app.main import app
from app.models import WasteReport
from app.reports import _canonical_request_content, _legacy_request_fingerprint


def _png_bytes(color: tuple[int, int, int] = (40, 120, 40)) -> bytes:
    image = Image.new("RGB", (16, 16), color)
    output = io.BytesIO()
    image.save(output, format="PNG")
    return output.getvalue()


def _submit(
    client: TestClient,
    *,
    latitude: float = 0,
    longitude: float = 0,
    token: str | None = None,
    image: bytes | None = None,
    idempotency_key: str | None = None,
    contact_name: str | None = None,
    contact_phone: str | None = None,
    description: str = "Integration test report",
):
    headers = {"Authorization": f"Bearer {token}"} if token else {}
    if idempotency_key is not None:
        headers["Idempotency-Key"] = idempotency_key
    data = {
        "latitude": str(latitude),
        "longitude": str(longitude),
        "location_source": "manual_pin",
        "description": description,
    }
    if contact_name is not None:
        data["contact_name"] = contact_name
    if contact_phone is not None:
        data["contact_phone"] = contact_phone
    return client.post(
        "/v1/reports",
        headers=headers,
        data=data,
        files={"photo": ("waste.png", image or _png_bytes(), "image/png")},
    )


def _register_report(isolated_test_environment, response) -> dict:
    assert response.status_code == 201, response.text
    report = response.json()["report"]
    isolated_test_environment.add(uuid.UUID(report["id"]))
    return report


def _default_submission_content(
    *,
    contact_name=None,
    contact_phone=None,
    description="Integration test report",
    image=None,
):
    photo_bytes = image or _png_bytes()
    return _canonical_request_content(
        image_sha256=hashlib.sha256(photo_bytes).hexdigest(),
        latitude=0.0,
        longitude=0.0,
        location_source="manual_pin",
        gps_accuracy_m=None,
        reported_at=None,
        place_name=None,
        landmark=None,
        description=description,
        blocks_access=False,
        contact_name=contact_name,
        contact_phone=contact_phone,
    )


def _replace_stored_fingerprint(report_id: str, value: str) -> None:
    with SessionLocal.begin() as session:
        report = session.get(WasteReport, uuid.UUID(report_id))
        assert report is not None
        report.client_request_hash = value


@pytest.fixture
def client(isolated_test_environment):
    with TestClient(app) as test_client:
        yield test_client


def test_report_creation_auth_photo_ai_and_status_history(
    client, isolated_test_environment, monkeypatch
):
    monkeypatch.setattr("app.reports.process_report_ai", lambda report_id: None)
    created = _submit(client)
    report = _register_report(isolated_test_environment, created)
    token = created.json()["citizen_token"]
    assert token
    headers = {"Authorization": f"Bearer {token}"}

    assert client.get(f"/v1/reports/{report['reference_code']}").status_code == 401
    fetched = client.get(f"/v1/reports/{report['reference_code']}", headers=headers)
    assert fetched.status_code == 200
    assert fetched.json()["ai_status"] == "queued"

    photo = client.get(f"/v1/reports/{report['reference_code']}/photo", headers=headers)
    assert photo.status_code == 200
    assert photo.content == _png_bytes()

    ai = client.get(f"/v1/reports/{report['reference_code']}/ai-analysis", headers=headers)
    assert ai.status_code == 200
    assert len(ai.json()) == 1
    assert ai.json()[0]["status"] == "queued"

    history = client.get(
        f"/v1/reports/{report['reference_code']}/status-history", headers=headers
    )
    assert history.status_code == 200
    assert [entry["to_status"] for entry in history.json()] == ["reported"]


def test_spatial_radius_filter(client, isolated_test_environment):
    first_response = _submit(client, latitude=0, longitude=0)
    first = _register_report(isolated_test_environment, first_response)
    token = first_response.json()["citizen_token"]
    second = _register_report(
        isolated_test_environment,
        _submit(client, latitude=0.1, longitude=0.1, token=token),
    )

    nearby = client.get(
        "/v1/reports",
        headers={"Authorization": f"Bearer {token}"},
        params={"latitude": 0, "longitude": 0, "radius_m": 500},
    )
    assert nearby.status_code == 200, nearby.text
    returned_ids = {item["id"] for item in nearby.json()["items"]}
    assert first["id"] in returned_ids
    assert second["id"] not in returned_ids


def test_invalid_image_is_rejected(client):
    response = _submit(client, image=b"not an image")
    assert response.status_code == 422


def test_repeated_submissions_create_distinct_reports(client, isolated_test_environment):
    first = _register_report(isolated_test_environment, _submit(client))
    second = _register_report(isolated_test_environment, _submit(client))

    assert first["id"] != second["id"]
    assert first["reference_code"] != second["reference_code"]


def _create_session(client: TestClient) -> str:
    response = client.post("/v1/citizen/session")
    assert response.status_code == 201, response.text
    token = response.json()["citizen_token"]
    assert response.json()["token_type"] == "bearer"
    assert token
    return token


def test_citizen_session_token_can_submit_and_retrieve_report(client, isolated_test_environment):
    token = _create_session(client)
    response = _submit(
        client,
        token=token,
        idempotency_key=str(uuid.uuid4()),
    )
    report = _register_report(isolated_test_environment, response)

    assert response.json()["citizen_token"] is None
    fetched = client.get(
        f"/v1/reports/{report['reference_code']}",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert fetched.status_code == 200
    assert fetched.json()["reference_code"] == report["reference_code"]


def test_same_idempotency_key_returns_original_report(client, isolated_test_environment):
    token = _create_session(client)
    key = str(uuid.uuid4())
    first_response = _submit(client, token=token, idempotency_key=key)
    first = _register_report(isolated_test_environment, first_response)
    replay_response = _submit(client, token=token, idempotency_key=key)
    replay = _register_report(isolated_test_environment, replay_response)

    assert first_response.json()["duplicate"] is False
    assert replay_response.json()["duplicate"] is True
    assert replay["id"] == first["id"]
    assert replay["reference_code"] == first["reference_code"]
    with SessionLocal() as session:
        stored = session.get(WasteReport, uuid.UUID(first["id"])).client_request_hash
    assert stored.startswith("h1:pytest-ephemeral-v1:")
    assert len(stored.rsplit(":", 1)[1]) == 64


def test_same_idempotency_key_with_different_content_returns_conflict(client, isolated_test_environment):
    token = _create_session(client)
    key = str(uuid.uuid4())
    first = _submit(client, token=token, idempotency_key=key)
    _register_report(isolated_test_environment, first)

    conflict = _submit(
        client,
        token=token,
        idempotency_key=key,
        description="Different report content",
    )
    assert conflict.status_code == 409


def test_new_hmac_key_replay_with_changed_contact_returns_conflict(client, isolated_test_environment):
    token = _create_session(client)
    key = str(uuid.uuid4())
    first = _submit(
        client,
        token=token,
        idempotency_key=key,
        contact_name="Citizen One",
        contact_phone="+256772123456",
    )
    _register_report(isolated_test_environment, first)

    changed_contact = _submit(
        client,
        token=token,
        idempotency_key=key,
        contact_name="Citizen One",
        contact_phone="+256700000000",
    )
    assert changed_contact.status_code == 409


def test_new_hmac_key_replay_with_changed_image_returns_conflict(client, isolated_test_environment):
    token = _create_session(client)
    key = str(uuid.uuid4())
    first = _submit(client, token=token, idempotency_key=key)
    _register_report(isolated_test_environment, first)

    changed_image = _submit(
        client,
        token=token,
        idempotency_key=key,
        image=_png_bytes((120, 40, 40)),
    )
    assert changed_image.status_code == 409


def test_legacy_sha_fingerprint_retry_and_changed_payload(client, isolated_test_environment):
    token = _create_session(client)
    key = str(uuid.uuid4())
    first = _submit(
        client,
        token=token,
        idempotency_key=key,
        contact_name="Legacy Citizen",
        contact_phone="+256772123456",
    )
    report = _register_report(isolated_test_environment, first)
    legacy = _legacy_request_fingerprint(
        _default_submission_content(
            contact_name="Legacy Citizen",
            contact_phone="+256772123456",
        )
    )
    _replace_stored_fingerprint(report["id"], legacy)

    replay = _submit(
        client,
        token=token,
        idempotency_key=key,
        contact_name="Legacy Citizen",
        contact_phone="+256772123456",
    )
    assert replay.status_code == 201
    assert replay.json()["duplicate"] is True
    assert replay.json()["report"]["id"] == report["id"]

    changed = _submit(
        client,
        token=token,
        idempotency_key=key,
        contact_name="Legacy Citizen",
        contact_phone="+256700000000",
    )
    assert changed.status_code == 409


def test_previous_hmac_key_version_verifies_existing_record(client, isolated_test_environment):
    token = _create_session(client)
    key = str(uuid.uuid4())
    first = _submit(client, token=token, idempotency_key=key)
    report = _register_report(isolated_test_environment, first)

    previous = (
        settings.report_fingerprint_hmac_key,
        settings.report_fingerprint_hmac_key_id,
        settings.report_fingerprint_hmac_keyring,
    )
    old_value = settings.report_fingerprint_hmac_key.get_secret_value()
    settings.report_fingerprint_hmac_key = SecretStr(secrets.token_urlsafe(48))
    settings.report_fingerprint_hmac_key_id = "pytest-next-v2"
    settings.report_fingerprint_hmac_keyring = SecretStr(
        json.dumps({"pytest-ephemeral-v1": old_value})
    )
    try:
        replay = _submit(client, token=token, idempotency_key=key)
        assert replay.status_code == 201
        assert replay.json()["duplicate"] is True
        assert replay.json()["report"]["id"] == report["id"]
    finally:
        (
            settings.report_fingerprint_hmac_key,
            settings.report_fingerprint_hmac_key_id,
            settings.report_fingerprint_hmac_keyring,
        ) = previous


def test_unknown_key_id_returns_safe_service_error(client, isolated_test_environment):
    token = _create_session(client)
    key = str(uuid.uuid4())
    first = _submit(client, token=token, idempotency_key=key)
    report = _register_report(isolated_test_environment, first)
    _replace_stored_fingerprint(report["id"], "h1:unknown-retired-v9:" + "0" * 64)

    response = _submit(client, token=token, idempotency_key=key)
    assert response.status_code == 503
    assert "unknown-retired-v9" not in response.text
    assert "pytest-ephemeral-v1" not in response.text


def test_missing_hmac_secret_rejects_new_idempotent_report(client, isolated_test_environment):
    token = _create_session(client)
    previous = (
        settings.report_fingerprint_hmac_key,
        settings.report_fingerprint_hmac_key_id,
    )
    settings.report_fingerprint_hmac_key = None
    settings.report_fingerprint_hmac_key_id = None
    try:
        response = _submit(client, token=token, idempotency_key=str(uuid.uuid4()))
    finally:
        (
            settings.report_fingerprint_hmac_key,
            settings.report_fingerprint_hmac_key_id,
        ) = previous
    assert response.status_code == 503
    assert "pytest-ephemeral-v1" not in response.text


def test_concurrent_same_key_requests_create_one_report_and_contact(client, isolated_test_environment):
    token = _create_session(client)
    key = str(uuid.uuid4())

    def submit_once():
        with TestClient(app) as concurrent_client:
            return _submit(
                concurrent_client,
                token=token,
                idempotency_key=key,
                contact_name="Concurrent Citizen",
                contact_phone="+256772123456",
            )

    with ThreadPoolExecutor(max_workers=4) as executor:
        responses = list(executor.map(lambda _index: submit_once(), range(4)))
    reports = [_register_report(isolated_test_environment, response) for response in responses]
    assert all(response.status_code == 201 for response in responses)
    assert len({report["id"] for report in reports}) == 1
    assert sum(response.json()["duplicate"] is False for response in responses) == 1
    reference_code = reports[0]["reference_code"]
    contact = client.get(
        f"/v1/reports/{reference_code}/contact",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert contact.status_code == 200
    assert contact.json()["contact_name"] == "Concurrent Citizen"


def test_different_idempotency_keys_create_distinct_reports(client, isolated_test_environment):
    token = _create_session(client)
    first = _register_report(
        isolated_test_environment,
        _submit(client, token=token, idempotency_key=str(uuid.uuid4())),
    )
    second = _register_report(
        isolated_test_environment,
        _submit(client, token=token, idempotency_key=str(uuid.uuid4())),
    )

    assert first["id"] != second["id"]
    assert first["reference_code"] != second["reference_code"]


def test_report_contact_is_separate_and_owner_authorized(client, isolated_test_environment):
    owner_token = _create_session(client)
    created = _submit(
        client,
        token=owner_token,
        idempotency_key=str(uuid.uuid4()),
        contact_name="Kampala Citizen",
        contact_phone="+256772123456",
    )
    report = _register_report(isolated_test_environment, created)
    headers = {"Authorization": f"Bearer {owner_token}"}

    detail = client.get(f"/v1/reports/{report['reference_code']}", headers=headers)
    assert detail.status_code == 200
    assert "contact_name" not in detail.json()
    assert "contact_phone" not in detail.json()

    contact_path = f"/v1/reports/{report['reference_code']}/contact"
    assert client.get(contact_path).status_code == 401
    contact = client.get(contact_path, headers=headers)
    assert contact.status_code == 200
    assert contact.json()["contact_name"] == "Kampala Citizen"
    assert contact.json()["contact_phone"] == "+256772123456"

    other_token = _create_session(client)
    other_report = _register_report(
        isolated_test_environment,
        _submit(client, token=other_token, idempotency_key=str(uuid.uuid4())),
    )
    assert other_report["id"] != report["id"]
    denied = client.get(
        contact_path,
        headers={"Authorization": f"Bearer {other_token}"},
    )
    assert denied.status_code == 404

    analysis = client.get(
        f"/v1/reports/{report['reference_code']}/ai-analysis", headers=headers
    )
    assert analysis.status_code == 200
    assert all("contact_name" not in row and "contact_phone" not in row for row in analysis.json())


def test_blank_contact_fields_are_rejected(client):
    response = _submit(client, contact_name="  ", contact_phone="")
    assert response.status_code == 422
