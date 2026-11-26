from __future__ import annotations

import secrets
import uuid

import pytest
from fastapi import HTTPException

from app.reports import (
    _active_request_fingerprint,
    _canonical_request_content,
    _fingerprint_matches,
    _legacy_request_fingerprint,
    _request_fingerprint,
)


def _canonical(**overrides) -> bytes:
    values = {
        "image_sha256": "a" * 64,
        "latitude": 0.31,
        "longitude": 32.58,
        "location_source": "gps",
        "gps_accuracy_m": 8.0,
        "reported_at": None,
        "place_name": None,
        "landmark": None,
        "description": "Waste collection needed",
        "blocks_access": False,
        "contact_name": None,
        "contact_phone": None,
    }
    values.update(overrides)
    return _canonical_request_content(**values)


def test_hmac_fingerprint_is_stable_and_scoped_to_citizen_and_uuid():
    content = _canonical()
    device_id = uuid.UUID("cfbdbdc9-f623-4bf6-b624-0f2554a53fbc")
    report_uuid = uuid.UUID("7631fc65-d061-4b74-b15a-5b31863a9c58")
    args = {
        "canonical_content": content,
        "device_id": device_id,
        "client_report_uuid": report_uuid,
        "key_id": "unit-v1",
        "key": secrets.token_bytes(48),
    }

    fingerprint = _request_fingerprint(**args)
    assert fingerprint == _request_fingerprint(**args)
    assert fingerprint.startswith("h1:unit-v1:")
    assert len(fingerprint.rsplit(":", 1)[1]) == 64
    assert _request_fingerprint(**{**args, "device_id": uuid.uuid4()}) != fingerprint
    assert _request_fingerprint(**{**args, "client_report_uuid": uuid.uuid4()}) != fingerprint


@pytest.mark.parametrize(
    "changes",
    [
        {"contact_name": "Different citizen"},
        {"contact_phone": "+256700000000"},
        {"image_sha256": "b" * 64},
        {"description": "Different report"},
        {"latitude": 0.32},
    ],
)
def test_contact_image_and_report_changes_change_hmac(changes):
    device_id = uuid.uuid4()
    report_uuid = uuid.uuid4()
    common = {
        "device_id": device_id,
        "client_report_uuid": report_uuid,
        "key_id": "unit-v1",
        "key": secrets.token_bytes(48),
    }
    original = _request_fingerprint(canonical_content=_canonical(), **common)
    changed = _request_fingerprint(canonical_content=_canonical(**changes), **common)
    assert changed != original


def test_legacy_sha_fingerprint_remains_verifiable():
    content = _canonical(contact_phone="+256772123456")
    legacy = _legacy_request_fingerprint(content)
    assert _fingerprint_matches(
        legacy,
        canonical_content=content,
        legacy_fingerprint=legacy,
        device_id=uuid.uuid4(),
        client_report_uuid=uuid.uuid4(),
    )
    assert not _fingerprint_matches(
        legacy,
        canonical_content=_canonical(contact_phone="+256700000000"),
        legacy_fingerprint=_legacy_request_fingerprint(
            _canonical(contact_phone="+256700000000")
        ),
        device_id=uuid.uuid4(),
        client_report_uuid=uuid.uuid4(),
    )


def test_unknown_hmac_key_id_fails_safely(settings_with_test_hmac):
    settings_with_test_hmac.report_fingerprint_hmac_keyring = None
    with pytest.raises(HTTPException) as error:
        _fingerprint_matches(
            "h1:retired-v9:" + "0" * 64,
            canonical_content=_canonical(),
            legacy_fingerprint="0" * 64,
            device_id=uuid.uuid4(),
            client_report_uuid=uuid.uuid4(),
        )
    assert error.value.status_code == 503
    assert "retired-v9" not in error.value.detail


def test_previous_key_version_remains_verifiable(settings_with_test_hmac):
    keyring = settings_with_test_hmac.report_fingerprint_hmac_keys()
    content = _canonical(contact_name="Older report")
    device_id = uuid.uuid4()
    report_uuid = uuid.uuid4()
    old_fingerprint = _request_fingerprint(
        canonical_content=content,
        device_id=device_id,
        client_report_uuid=report_uuid,
        key_id="pytest-old-v1",
        key=keyring["pytest-old-v1"],
    )
    assert _fingerprint_matches(
        old_fingerprint,
        canonical_content=content,
        legacy_fingerprint=_legacy_request_fingerprint(content),
        device_id=device_id,
        client_report_uuid=report_uuid,
    )


def test_missing_active_hmac_secret_fails_safely(settings_with_test_hmac):
    settings_with_test_hmac.report_fingerprint_hmac_key = None
    settings_with_test_hmac.report_fingerprint_hmac_key_id = None
    with pytest.raises(HTTPException) as error:
        _active_request_fingerprint(
            canonical_content=_canonical(),
            device_id=uuid.uuid4(),
            client_report_uuid=uuid.uuid4(),
        )
    assert error.value.status_code == 503
    assert "secret" not in error.value.detail.lower()
