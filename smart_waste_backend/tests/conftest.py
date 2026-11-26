"""Fail-closed setup for integration tests against cleankampala_test only."""

from __future__ import annotations

import json
import os
import secrets
import shutil
import uuid

import pytest
from pydantic import SecretStr
from sqlalchemy import delete, select, text
from sqlalchemy.engine import make_url


_TEST_DATABASE_NAME = "cleankampala_test"
_test_database_url = os.environ.get("TEST_DATABASE_URL", "").strip()
if not _test_database_url:
    raise pytest.UsageError(
        "TEST_DATABASE_URL is required for integration tests; no database fallback is allowed."
    )

try:
    _parsed_test_url = make_url(_test_database_url)
except Exception as exc:
    raise pytest.UsageError("TEST_DATABASE_URL is not a valid SQLAlchemy database URL.") from exc

if _parsed_test_url.database != _TEST_DATABASE_NAME:
    raise pytest.UsageError(
        f"TEST_DATABASE_URL must target {_TEST_DATABASE_NAME}; refusing to start tests."
    )

# The existing application creates its engine from DATABASE_URL at import time.
# Override it only in the test process, using the required test URL as the source.
os.environ["DATABASE_URL"] = _test_database_url

# Use a fresh in-memory test secret; never store a test HMAC secret in project files.
_test_fingerprint_key = secrets.token_urlsafe(48)
os.environ["REPORT_FINGERPRINT_HMAC_KEY"] = _test_fingerprint_key
os.environ["REPORT_FINGERPRINT_HMAC_KEY_ID"] = "pytest-ephemeral-v1"
os.environ["REPORT_FINGERPRINT_HMAC_KEYRING"] = "{}"
from app.config import settings as _settings  # noqa: E402

_settings.report_fingerprint_hmac_key = SecretStr(_test_fingerprint_key)
_settings.report_fingerprint_hmac_key_id = "pytest-ephemeral-v1"
_settings.report_fingerprint_hmac_keyring = SecretStr("{}")


@pytest.fixture
def settings_with_test_hmac():
    from app.config import settings

    previous = (
        settings.report_fingerprint_hmac_key,
        settings.report_fingerprint_hmac_key_id,
        settings.report_fingerprint_hmac_keyring,
    )
    old_key = secrets.token_urlsafe(48)
    settings.report_fingerprint_hmac_key = SecretStr(secrets.token_urlsafe(48))
    settings.report_fingerprint_hmac_key_id = "pytest-active-v1"
    settings.report_fingerprint_hmac_keyring = SecretStr(
        json.dumps({"pytest-old-v1": old_key})
    )
    try:
        yield settings
    finally:
        (
            settings.report_fingerprint_hmac_key,
            settings.report_fingerprint_hmac_key_id,
            settings.report_fingerprint_hmac_keyring,
        ) = previous


@pytest.fixture(scope="session", autouse=True)
def isolated_test_environment(tmp_path_factory: pytest.TempPathFactory):
    # Import only after DATABASE_URL has been forced to TEST_DATABASE_URL.
    from app.config import settings
    from app.database import SessionLocal, engine
    from app.models import CitizenDevice, ReportAssignment, WasteReport

    if make_url(str(engine.url)).database != _TEST_DATABASE_NAME:
        raise pytest.UsageError("Application engine is not configured for cleankampala_test.")

    # Confirm identity on the actual connection before tests or cleanup can run.
    with engine.connect() as connection:
        actual_name = connection.execute(text("SELECT current_database()")).scalar_one()
    if actual_name != _TEST_DATABASE_NAME:
        raise pytest.UsageError(
            f"Connected to {actual_name!r}, expected {_TEST_DATABASE_NAME!r}; refusing to run."
        )

    upload_dir = tmp_path_factory.mktemp("cleankampala-test-uploads")
    previous_upload_dir = settings.upload_dir
    settings.upload_dir = str(upload_dir)
    created_report_ids: set[uuid.UUID] = set()
    try:
        yield created_report_ids
    finally:
        try:
            # Recheck identity at cleanup time. Only explicitly registered report IDs are deleted.
            with engine.connect() as connection:
                cleanup_database = connection.execute(text("SELECT current_database()")).scalar_one()
            if cleanup_database != _TEST_DATABASE_NAME:
                raise RuntimeError("Refusing test cleanup: database is not cleankampala_test.")
            if created_report_ids:
                with SessionLocal.begin() as session:
                    test_device_ids = set(
                        session.scalars(
                            select(WasteReport.citizen_device_id).where(
                                WasteReport.id.in_(created_report_ids)
                            )
                        ).all()
                    )
                    session.execute(
                        delete(ReportAssignment).where(
                            ReportAssignment.report_id.in_(created_report_ids)
                        )
                    )
                    session.execute(
                        delete(WasteReport).where(WasteReport.id.in_(created_report_ids))
                    )
                    if test_device_ids:
                        # Remove only devices associated with these reports and left unreferenced.
                        remaining_report = (
                            select(WasteReport.id)
                            .where(WasteReport.citizen_device_id == CitizenDevice.id)
                            .exists()
                        )
                        session.execute(
                            delete(CitizenDevice).where(
                                CitizenDevice.id.in_(test_device_ids), ~remaining_report
                            )
                        )
        finally:
            settings.upload_dir = previous_upload_dir
            shutil.rmtree(upload_dir, ignore_errors=True)
