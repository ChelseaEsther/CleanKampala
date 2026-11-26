"""Opaque-token authentication for Collector routes."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Annotated

from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session, joinedload

from .collector_logic import (
    CollectorRuleError,
    hash_bearer_token,
    parse_bearer_header,
    require_collector_role,
    session_is_active,
)
from .database import get_db
from .models import CollectionTeam, CollectionTeamMember, CollectorSession


collector_bearer = HTTPBearer(auto_error=False)


@dataclass(frozen=True)
class CollectorPrincipal:
    session: CollectorSession
    member: CollectionTeamMember


def get_authenticated_collector(
    credentials: Annotated[
        HTTPAuthorizationCredentials | None, Depends(collector_bearer)
    ] = None,
    db: Session = Depends(get_db),
) -> CollectorPrincipal:
    authorization = (
        f"{credentials.scheme} {credentials.credentials}"
        if credentials is not None
        else None
    )
    try:
        token = parse_bearer_header(authorization)
    except CollectorRuleError as exc:
        raise HTTPException(
            status_code=exc.status_code,
            detail=exc.detail,
            headers={"WWW-Authenticate": "Bearer"},
        ) from exc

    now = datetime.now(timezone.utc)
    session = db.scalar(
        select(CollectorSession)
        .where(
            CollectorSession.token_hash == hash_bearer_token(token),
            CollectorSession.revoked_at.is_(None),
            CollectorSession.expires_at > now,
        )
        .options(
            joinedload(CollectorSession.member)
            .joinedload(CollectionTeamMember.team)
            .joinedload(CollectionTeam.division)
        )
    )
    if session is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="The Collector session is invalid or expired.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    if not session_is_active(
        expires_at=session.expires_at,
        revoked_at=session.revoked_at,
        now=now,
    ):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="The Collector session is invalid or expired.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    member = session.member
    try:
        require_collector_role(active=member.active, role=member.role)
    except CollectorRuleError as exc:
        raise HTTPException(status_code=exc.status_code, detail=exc.detail) from exc
    if not member.team.active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="The assigned collection team is inactive.",
        )
    return CollectorPrincipal(session=session, member=member)
