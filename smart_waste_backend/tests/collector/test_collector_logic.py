from uuid import uuid4
from pathlib import Path

import pytest

from app.collector_logic import (
    ai_requires_field_review,
    CollectorRuleError,
    collection_claim_block_reason,
    confirmation_request_hash,
    hash_collector_password,
    hash_bearer_token,
    make_bearer_token,
    parse_bearer_header,
    require_collector_role,
    require_team_ownership,
    validate_collection_transition,
    validate_confirmation_replay,
    validate_collection_evidence,
    validate_start_transition,
    validate_field_verification_transition,
    validate_rejection_transition,
    session_is_active,
    verify_collector_password,
)
from app.collector_evidence import store_collection_photo


def test_collector_password_hash_is_salted_and_verifiable():
    first = hash_collector_password("example-passphrase")
    second = hash_collector_password("example-passphrase")

    assert first != second
    assert verify_collector_password("example-passphrase", first)
    assert not verify_collector_password("wrong-passphrase", first)
    assert not verify_collector_password("example-passphrase", "unknown$hash")


def test_bearer_tokens_are_random_and_only_hashed_for_storage():
    first = make_bearer_token()
    second = make_bearer_token()
    assert first != second
    assert hash_bearer_token(first) != first
    assert len(hash_bearer_token(first)) == 64
    assert parse_bearer_header(f"Bearer {first}") == first
    for malformed in (None, "", "Basic token", "Bearer "):
        with pytest.raises(CollectorRuleError) as error:
            parse_bearer_header(malformed)
        assert error.value.status_code == 401


def test_session_expiry_and_revocation_are_enforced():
    from datetime import datetime, timedelta, timezone

    now = datetime.now(timezone.utc)
    assert session_is_active(expires_at=now + timedelta(minutes=1), revoked_at=None, now=now)
    assert not session_is_active(expires_at=now, revoked_at=None, now=now)
    assert not session_is_active(
        expires_at=now + timedelta(minutes=1), revoked_at=now, now=now
    )


def test_only_active_collector_role_is_accepted():
    require_collector_role(active=True, role="collector")

    for active, role in ((False, "collector"), (True, "supervisor"), (True, "admin")):
        with pytest.raises(CollectorRuleError) as error:
            require_collector_role(active=active, role=role)
        assert error.value.status_code == 403


def test_team_ownership_fails_closed():
    team_id = uuid4()
    require_team_ownership(member_team_id=team_id, assignment_team_id=team_id)

    with pytest.raises(CollectorRuleError) as error:
        require_team_ownership(member_team_id=team_id, assignment_team_id=uuid4())
    assert error.value.status_code == 404


def test_terminal_ai_reports_can_be_claimed_for_collector_field_verification():
    assert collection_claim_block_reason(
        report_status="reported",
        report_ai_status="needs_review",
        latest_analysis_status="needs_review",
        latest_analysis_needs_review=True,
    ) is None
    assert collection_claim_block_reason(
        report_status="verified",
        report_ai_status="failed",
        latest_analysis_status="failed",
        latest_analysis_needs_review=False,
    ) is None
    assert collection_claim_block_reason(
        report_status="reported",
        report_ai_status="processing",
        latest_analysis_status="processing",
        latest_analysis_needs_review=False,
    ) == "ai_analysis_not_complete"
    assert collection_claim_block_reason(
        report_status="rejected",
        report_ai_status="succeeded",
        latest_analysis_status="succeeded",
        latest_analysis_needs_review=False,
    ) == "report_not_claimable"
    assert ai_requires_field_review(
        report_ai_status="succeeded",
        latest_analysis_status="needs_review",
        latest_analysis_needs_review=True,
    )


def test_field_verification_requires_assigned_report_and_confirmation():
    validate_field_verification_transition(
        assignment_status="assigned", report_status="assigned", waste_found=True
    )
    for assignment_status, report_status, waste_found in (
        ("in_progress", "in_progress", True),
        ("assigned", "assigned", False),
    ):
        with pytest.raises(CollectorRuleError):
            validate_field_verification_transition(
                assignment_status=assignment_status,
                report_status=report_status,
                waste_found=waste_found,
            )


def test_rejection_requires_assigned_report_and_nonempty_reason():
    validate_rejection_transition(
        assignment_status="assigned", report_status="assigned", reason="Not present"
    )
    with pytest.raises(CollectorRuleError):
        validate_rejection_transition(
            assignment_status="assigned", report_status="assigned", reason="  "
        )


def test_start_transition_requires_field_verification():
    validate_start_transition(
        assignment_status="assigned",
        report_status="verified",
        field_verification_recorded=True,
    )
    with pytest.raises(CollectorRuleError) as error:
        validate_start_transition(
            assignment_status="completed",
            report_status="collected",
            field_verification_recorded=True,
        )
    assert error.value.status_code == 409
    with pytest.raises(CollectorRuleError) as unrecorded:
        validate_start_transition(
            assignment_status="assigned",
            report_status="verified",
            field_verification_recorded=False,
        )
    assert "field verification" in unrecorded.value.detail.lower()


def test_collection_transition_requires_both_in_progress_states():
    validate_collection_transition(
        assignment_status="in_progress",
        report_status="in_progress",
        field_verification_recorded=True,
    )
    with pytest.raises(CollectorRuleError) as error:
        validate_collection_transition(
            assignment_status="assigned",
            report_status="assigned",
            field_verification_recorded=True,
        )
    assert error.value.status_code == 409
    with pytest.raises(CollectorRuleError) as unverified:
        validate_collection_transition(
            assignment_status="in_progress",
            report_status="in_progress",
            field_verification_recorded=False,
        )
    assert "field verification" in unverified.value.detail.lower()


def test_collection_confirmation_replay_is_payload_bound():
    key = uuid4()
    first_hash = confirmation_request_hash(note="done", photo_sha256="a" * 64)
    assert not validate_confirmation_replay(
        stored_key=None,
        stored_hash=None,
        request_key=key,
        request_hash=first_hash,
    )
    assert validate_confirmation_replay(
        stored_key=key,
        stored_hash=first_hash,
        request_key=key,
        request_hash=first_hash,
    )

    with pytest.raises(CollectorRuleError) as changed_payload:
        validate_confirmation_replay(
            stored_key=key,
            stored_hash=first_hash,
            request_key=key,
            request_hash=confirmation_request_hash(note="changed", photo_sha256="a" * 64),
        )
    assert changed_payload.value.status_code == 409

    with pytest.raises(CollectorRuleError) as different_key:
        validate_confirmation_replay(
            stored_key=key,
            stored_hash=first_hash,
            request_key=uuid4(),
            request_hash=first_hash,
        )
    assert different_key.value.status_code == 409


def test_optional_collection_evidence_is_validated():
    validate_collection_evidence(note="Collected safely", photo_sha256="b" * 64)
    validate_collection_evidence(note=None, photo_sha256=None)
    with pytest.raises(CollectorRuleError) as note_error:
        validate_collection_evidence(note="x" * 201, photo_sha256=None)
    assert note_error.value.status_code == 422
    with pytest.raises(CollectorRuleError) as digest_error:
        validate_collection_evidence(note=None, photo_sha256="bad-digest")
    assert digest_error.value.status_code == 422


def test_collection_photo_storage_is_separate_and_atomic(tmp_path: Path):
    assignment_id = uuid4()
    original = tmp_path / "reports" / "original.jpg"
    original.parent.mkdir()
    original.write_bytes(b"citizen-photo")

    relative_path, stored = store_collection_photo(
        tmp_path, assignment_id, b"after-photo-bytes", ".jpg"
    )

    assert relative_path.startswith(f"collections/{assignment_id}/")
    assert stored.read_bytes() == b"after-photo-bytes"
    assert original.read_bytes() == b"citizen-photo"
    assert not stored.with_name(stored.name + ".part").exists()
    with pytest.raises(ValueError):
        store_collection_photo(tmp_path, assignment_id, b"data", ".exe")
