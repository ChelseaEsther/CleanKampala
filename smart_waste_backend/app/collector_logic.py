"""Pure Collector security and workflow rules, kept independent of the DB."""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import re
import secrets
from datetime import datetime, timezone


PASSWORD_HASH_SCHEME = "pbkdf2_sha256"
PASSWORD_HASH_ITERATIONS = 600_000
PASSWORD_HASH_LENGTH = 32


class CollectorRuleError(Exception):
    def __init__(self, status_code: int, detail: str) -> None:
        super().__init__(detail)
        self.status_code = status_code
        self.detail = detail


def hash_collector_password(password: str) -> str:
    """Hash a password for CollectionTeamMember.password_hash.

    The format is versioned by scheme name and parameters so it can be
    verified without storing plaintext or adding a package dependency.
    """
    if not isinstance(password, str) or not password:
        raise ValueError("password must be a non-empty string")
    salt = secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac(
        "sha256", password.encode("utf-8"), salt, PASSWORD_HASH_ITERATIONS,
        dklen=PASSWORD_HASH_LENGTH,
    )
    salt_text = base64.urlsafe_b64encode(salt).decode("ascii").rstrip("=")
    digest_text = base64.urlsafe_b64encode(digest).decode("ascii").rstrip("=")
    return f"{PASSWORD_HASH_SCHEME}${PASSWORD_HASH_ITERATIONS}${salt_text}${digest_text}"


def verify_collector_password(password: str, encoded_hash: str | None) -> bool:
    if not isinstance(password, str) or not isinstance(encoded_hash, str):
        return False
    try:
        scheme, iteration_text, salt_text, digest_text = encoded_hash.split("$", 3)
        iterations = int(iteration_text)
        if scheme != PASSWORD_HASH_SCHEME or not (
            PASSWORD_HASH_ITERATIONS <= iterations <= 1_200_000
        ):
            return False
        salt = _decode_urlsafe(salt_text)
        expected = _decode_urlsafe(digest_text)
        if len(salt) != 16 or len(expected) != PASSWORD_HASH_LENGTH:
            return False
        actual = hashlib.pbkdf2_hmac(
            "sha256", password.encode("utf-8"), salt, iterations,
            dklen=PASSWORD_HASH_LENGTH,
        )
        return hmac.compare_digest(actual, expected)
    except (ValueError, TypeError, UnicodeError):
        return False


def _decode_urlsafe(value: str) -> bytes:
    return base64.urlsafe_b64decode(value + "=" * (-len(value) % 4))


def make_bearer_token() -> str:
    return secrets.token_urlsafe(32)


def hash_bearer_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def parse_bearer_header(authorization: str | None) -> str:
    if not authorization:
        raise CollectorRuleError(401, "A Collector bearer token is required.")
    scheme, separator, raw_token = authorization.partition(" ")
    token = raw_token.strip()
    if scheme.lower() != "bearer" or not separator or not token:
        raise CollectorRuleError(401, "Use a Collector bearer token.")
    return token


def session_is_active(
    *, expires_at: datetime, revoked_at: datetime | None, now: datetime
) -> bool:
    if revoked_at is not None:
        return False
    expires = expires_at.replace(tzinfo=timezone.utc) if expires_at.tzinfo is None else expires_at.astimezone(timezone.utc)
    current = now.replace(tzinfo=timezone.utc) if now.tzinfo is None else now.astimezone(timezone.utc)
    return expires > current


def validate_collection_evidence(*, note: str | None, photo_sha256: str | None) -> None:
    if note is not None and len(note) > 200:
        raise CollectorRuleError(422, "Collection note must be 200 characters or fewer.")
    if photo_sha256 is not None and not re.fullmatch(r"[0-9a-f]{64}", photo_sha256):
        raise CollectorRuleError(422, "Collection photo digest is invalid.")


def require_collector_role(*, active: bool, role: str) -> None:
    if not active or role != "collector":
        raise CollectorRuleError(403, "An active collector account is required.")


def require_team_ownership(*, member_team_id: object, assignment_team_id: object) -> None:
    if member_team_id != assignment_team_id:
        # Do not disclose assignments belonging to a different team.
        raise CollectorRuleError(404, "Task not found.")


def ai_requires_field_review(
    *, report_ai_status: str, latest_analysis_status: str | None,
    latest_analysis_needs_review: bool | None,
) -> bool:
    return (
        report_ai_status == "needs_review"
        or latest_analysis_status == "needs_review"
        or latest_analysis_needs_review is True
    )


def collection_claim_block_reason(
    *,
    report_status: str,
    report_ai_status: str,
    latest_analysis_status: str | None,
    latest_analysis_needs_review: bool | None,
) -> str | None:
    """Return why a terminal-AI report cannot yet be claimed for inspection."""
    # AI review flags stay intact and claimable for the assigned team to inspect.
    if report_ai_status not in {"succeeded", "needs_review", "failed", "unavailable"}:
        return "ai_analysis_not_complete"
    if latest_analysis_status in {"queued", "processing"}:
        return "ai_analysis_not_complete"
    if report_status not in {"reported", "verified"}:
        return "report_not_claimable"
    return None


def validate_field_verification_transition(
    *, assignment_status: str, report_status: str, waste_found: bool
) -> None:
    if assignment_status != "assigned" or report_status != "assigned":
        raise CollectorRuleError(409, "Only an assigned report can be field-verified.")
    if not waste_found:
        raise CollectorRuleError(422, "Confirm that the waste is present at the location.")


def validate_rejection_transition(
    *, assignment_status: str, report_status: str, reason: str
) -> None:
    if assignment_status != "assigned" or report_status != "assigned":
        raise CollectorRuleError(409, "Only an assigned report can be rejected.")
    if not reason.strip():
        raise CollectorRuleError(422, "A rejection reason is required.")


def validate_start_transition(
    *,
    assignment_status: str,
    report_status: str,
    field_verification_recorded: bool,
) -> None:
    if not field_verification_recorded:
        raise CollectorRuleError(
            409, "Complete Collector field verification before starting collection."
        )
    if assignment_status != "assigned" or report_status != "verified":
        raise CollectorRuleError(
            409, "Complete field verification before starting collection."
        )


def validate_collection_transition(
    *,
    assignment_status: str,
    report_status: str,
    field_verification_recorded: bool,
) -> None:
    if not field_verification_recorded:
        raise CollectorRuleError(
            409, "Collector field verification is required before collection."
        )
    if assignment_status != "in_progress" or report_status != "in_progress":
        raise CollectorRuleError(409, "Only an in-progress task can be collected.")


def confirmation_request_hash(*, note: str | None, photo_sha256: str | None) -> str:
    canonical = json.dumps(
        {"note": note, "after_photo_sha256": photo_sha256},
        sort_keys=True, separators=(",", ":"), ensure_ascii=False,
    )
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()


def validate_confirmation_replay(
    *, stored_key: object | None, stored_hash: str | None,
    request_key: object, request_hash: str,
) -> bool:
    """Return True for an identical retry; reject mismatches/completed tasks."""
    if stored_key is None:
        return False
    if stored_key == request_key and stored_hash is not None and hmac.compare_digest(
        stored_hash, request_hash
    ):
        return True
    if stored_key == request_key:
        raise CollectorRuleError(409, "Idempotency key reused with a different request.")
    raise CollectorRuleError(409, "This assignment has already been completed.")
