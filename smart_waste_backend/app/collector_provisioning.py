"""One-time, operator-only bootstrap for the first Collector account."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError

from .collector_logic import hash_collector_password


# A transaction-scoped PostgreSQL advisory lock serializes simultaneous runs.
_BOOTSTRAP_LOCK_ID = 7_314_202_611_260_001


class ProvisioningError(ValueError):
    """Safe, operator-displayable validation error."""


@dataclass(frozen=True)
class TeamChoice:
    id: UUID
    name: str


@dataclass(frozen=True)
class ProvisionedCollector:
    """Detached-safe values needed after the insert transaction closes."""

    id: UUID
    email: str


def validate_member_details(name: str, email: str, password: str) -> tuple[str, str]:
    clean_name = name.strip()
    clean_email = email.strip().lower()
    if not clean_name or len(clean_name) > 120:
        raise ProvisioningError("Name must contain 1 to 120 characters.")
    if (
        len(clean_email) < 3
        or len(clean_email) > 254
        or "@" not in clean_email
        or any(character.isspace() for character in clean_email)
    ):
        raise ProvisioningError("Enter a valid email address.")
    if len(password) < 12 or len(password) > 1024:
        raise ProvisioningError("Use a password with 12 to 1024 characters.")
    return clean_name, clean_email


def validate_team_choice(selection: str, teams: list[TeamChoice]) -> UUID:
    try:
        team_id = UUID(selection.strip())
    except (AttributeError, ValueError):
        raise ProvisioningError("Select a team using one of the listed IDs.") from None
    if not any(team.id == team_id for team in teams):
        raise ProvisioningError("That team is not in the active team list.")
    return team_id


def load_active_teams(db: Any, team_model: Any) -> list[TeamChoice]:
    rows = db.scalars(
        select(team_model).where(team_model.active.is_(True)).order_by(team_model.name)
    ).all()
    return [TeamChoice(id=row.id, name=row.name) for row in rows]


def create_first_collector(
    db: Any,
    *,
    team_model: Any,
    member_model: Any,
    name: str,
    email: str,
    team_id: UUID,
    password: str,
) -> Any:
    """Insert the first collector into the caller's active transaction."""
    clean_name, clean_email = validate_member_details(name, email, password)

    # This is a PostgreSQL project (PostGIS); the transaction-level lock makes
    # the one-time check safe when two operators invoke the command together.
    from sqlalchemy import text

    db.execute(text("SELECT pg_advisory_xact_lock(:lock_id)"), {"lock_id": _BOOTSTRAP_LOCK_ID})

    team = db.scalar(
        select(team_model).where(team_model.id == team_id, team_model.active.is_(True))
    )
    if team is None or not team.active:
        raise ProvisioningError("The selected team does not exist or is inactive.")

    existing_collector = db.scalar(
        select(member_model.id)
        .where(member_model.role == "collector")
        .limit(1)
    )
    if existing_collector is not None:
        raise ProvisioningError(
            "A Collector account already exists; this bootstrap command can only run once."
        )

    duplicate_email = db.scalar(
        select(member_model.id)
        .where(func.lower(member_model.email) == clean_email)
        .limit(1)
    )
    if duplicate_email is not None:
        raise ProvisioningError("An account with that email already exists.")

    member = member_model(
        team_id=team.id,
        name=clean_name,
        email=clean_email,
        password_hash=hash_collector_password(password),
        role="collector",
        active=True,
    )
    db.add(member)
    # Flush inside the transaction to detect unique/FK conflicts before success
    # is reported. Any failure causes the surrounding begin() context to roll back.
    db.flush()
    return member


def provision_first_collector(
    session_factory: Any,
    *,
    team_model: Any,
    member_model: Any,
    name: str,
    email: str,
    team_id: UUID,
    password: str,
) -> ProvisionedCollector:
    """Create an account atomically using SQLAlchemy's begin() convention."""
    try:
        with session_factory.begin() as db:
            member = create_first_collector(
                db,
                team_model=team_model,
                member_model=member_model,
                name=name,
                email=email,
                team_id=team_id,
                password=password,
            )
            # Capture values before commit expires ORM state and the context
            # closes the session.
            result = ProvisionedCollector(id=member.id, email=member.email)
        return result
    except IntegrityError:
        # Covers concurrent duplicate emails and integrity conflicts without
        # exposing SQL, bound parameters, or database details to the terminal.
        raise ProvisioningError(
            "Account creation conflicted with existing data; no account was saved."
        ) from None
