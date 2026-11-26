"""Run pytest only after deriving and verifying cleankampala_test."""

from __future__ import annotations

import os
import shutil
import sys
import tempfile
from pathlib import Path

from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url


PROJECT_ROOT = Path(__file__).resolve().parents[1]
os.chdir(PROJECT_ROOT)
sys.path.insert(0, str(PROJECT_ROOT))

from app.config import settings  # noqa: E402


TARGET_DATABASE = "cleankampala_test"
source_url = make_url(settings.database_url)
if source_url.database != "cleankampala":
    raise SystemExit("Refusing to run tests: configured source database is not cleankampala.")

test_url = source_url.set(database=TARGET_DATABASE)
test_url_text = test_url.render_as_string(hide_password=False)
settings.database_url = test_url_text
os.environ["DATABASE_URL"] = test_url_text
os.environ["TEST_DATABASE_URL"] = test_url_text

engine = create_engine(test_url)
try:
    with engine.connect() as connection:
        actual_database = connection.execute(text("SELECT current_database()")).scalar_one()
finally:
    engine.dispose()

if actual_database != TARGET_DATABASE:
    raise SystemExit("Refusing to run tests: connected database is not cleankampala_test.")

print("Verified test database: cleankampala_test", flush=True)

import pytest  # noqa: E402

test_temp_parent = Path(r"D:\CleanKampala\CleanKampala_TestTemp").resolve()
if not test_temp_parent.is_dir():
    raise SystemExit("Refusing pytest run: the approved test temp parent does not exist.")
temporary_root = Path(
    tempfile.mkdtemp(prefix="cleankampala-pytest-", dir=test_temp_parent)
).resolve()
write_probe = temporary_root / ".write-probe"
result = 1
try:
    if temporary_root.parent != test_temp_parent:
        raise SystemExit("Refusing pytest temp directory outside the approved test temp parent.")
    with write_probe.open("x", encoding="ascii") as probe:
        probe.write("ok")
    write_probe.unlink()
    result = pytest.main(
        [
            "-q",
            "-p",
            "no:cacheprovider",
            "--basetemp",
            str(temporary_root),
        ]
    )
finally:
    try:
        shutil.rmtree(temporary_root)
    except OSError as exc:
        print(
            f"WARNING: could not clean this run's temporary directory: "
            f"{type(exc).__name__}: {exc}",
            file=sys.stderr,
        )

raise SystemExit(result)
