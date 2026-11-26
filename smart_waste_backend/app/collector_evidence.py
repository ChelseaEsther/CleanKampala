"""Local filesystem storage for Collector completion photos."""

from __future__ import annotations

import uuid
from pathlib import Path


_ALLOWED_SUFFIXES = {".jpg", ".png", ".webp"}


def store_collection_photo(
    upload_root: Path,
    assignment_id: uuid.UUID,
    image: bytes,
    suffix: str,
) -> tuple[str, Path]:
    if suffix.lower() not in _ALLOWED_SUFFIXES:
        raise ValueError("unsupported collection photo suffix")
    root = upload_root.resolve()
    relative = Path("collections") / str(assignment_id) / f"{uuid.uuid4()}{suffix.lower()}"
    destination = (root / relative).resolve()
    if root not in destination.parents:
        raise ValueError("invalid collection photo path")
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_name(destination.name + ".part")
    try:
        with temporary.open("xb") as output:
            output.write(image)
        temporary.replace(destination)
    except Exception:
        temporary.unlink(missing_ok=True)
        destination.unlink(missing_ok=True)
        raise
    return relative.as_posix(), destination
