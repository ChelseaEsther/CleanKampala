"""Start the API only after confirming the derived test database identity."""

from __future__ import annotations

import os
import sys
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
    raise SystemExit("Refusing to start: configured source database is not cleankampala.")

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
    raise SystemExit("Refusing to start: connected database is not cleankampala_test.")

print("Verified API database: cleankampala_test", flush=True)

import tempfile  # noqa: E402
import uvicorn  # noqa: E402

upload_directory = Path(tempfile.gettempdir()) / "cleankampala-test-uploads"
upload_directory.mkdir(parents=True, exist_ok=True)
settings.upload_dir = str(upload_directory)
from app.main import app  # noqa: E402

uvicorn.run(app, host="0.0.0.0", port=8000, log_level="info")
