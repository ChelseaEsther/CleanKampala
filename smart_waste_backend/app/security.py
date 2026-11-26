import hashlib
import secrets

from fastapi import Depends, Header, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from .database import get_db
from .models import CitizenDevice


def hash_citizen_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def issue_citizen_token() -> str:
    return secrets.token_urlsafe(32)


def get_citizen_device(
    db: Session,
    authorization: str | None,
) -> CitizenDevice:
    if not authorization:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="A citizen retrieval token is required.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    scheme, _, token = authorization.partition(" ")
    if scheme.lower() != "bearer" or not token.strip():
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Use a Bearer citizen retrieval token.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    device = db.scalar(
        select(CitizenDevice).where(CitizenDevice.token_hash == hash_citizen_token(token.strip()))
    )
    if device is None or device.revoked_at is not None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="The citizen retrieval token is invalid or revoked.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return device


def require_citizen_device(
    authorization: str | None = Header(default=None),
    db: Session = Depends(get_db),
) -> CitizenDevice:
    return get_citizen_device(db, authorization)
