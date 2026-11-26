r"""Interactively create the first Collector account.

Run from the backend root:
    .\.venv\Scripts\python.exe -m scripts.provision_collector

This bootstrap command refuses to run once any Collector member exists. It has
no HTTP route and accepts no password through command-line arguments.
"""

from __future__ import annotations

import getpass
import sys
import warnings

from sqlalchemy import select

from app.collector_provisioning import (
    ProvisioningError,
    load_active_teams,
    provision_first_collector,
    validate_member_details,
    validate_team_choice,
)


def _read_password(prompt: str) -> str:
    # Fail closed if the terminal cannot disable echo; getpass otherwise warns
    # and may fall back to an echoing stdin prompt.
    with warnings.catch_warnings():
        warnings.simplefilter("error", getpass.GetPassWarning)
        return getpass.getpass(prompt)


def run(
    *,
    session_factory,
    team_model,
    member_model,
    input_fn=input,
    password_fn=_read_password,
    output=print,
) -> bool:
    try:
        with session_factory() as db:
            teams = load_active_teams(db, team_model)
        if not teams:
            raise ProvisioningError("No active teams are available; ask an administrator to configure a team.")

        output("Active teams:")
        for team in teams:
            output(f"  {team.name} — {team.id}")

        name = input_fn("Collector full name: ")
        email = input_fn("Collector email: ")
        team_id = validate_team_choice(input_fn("Active team ID: "), teams)
        password = password_fn("Password (input hidden): ")
        confirmation = password_fn("Confirm password (input hidden): ")
        if password != confirmation:
            raise ProvisioningError("The passwords did not match.")
        clean_name, clean_email = validate_member_details(name, email, password)

        collector = provision_first_collector(
            session_factory,
            team_model=team_model,
            member_model=member_model,
            name=clean_name,
            email=clean_email,
            team_id=team_id,
            password=password,
        )
        # Drop references as soon as possible; plaintext is never displayed or
        # included in an exception or SQL statement.
        del password, confirmation
        output(f"Created the first Collector account for {collector.email}.")
        return True
    except (ProvisioningError, EOFError, KeyboardInterrupt) as exc:
        if isinstance(exc, KeyboardInterrupt):
            output("Provisioning cancelled; no account was saved.")
        elif isinstance(exc, EOFError):
            output("Input ended; no account was saved.")
        else:
            output(str(exc))
        return False


def main() -> int:
    # Import application settings/database only when the operator explicitly
    # runs the command. Module import by unit tests never opens DB configuration.
    try:
        from app.database import SessionLocal
        from app.models import CollectionTeam, CollectionTeamMember

        succeeded = run(
            session_factory=SessionLocal,
            team_model=CollectionTeam,
            member_model=CollectionTeamMember,
        )
    except Exception:
        # Avoid printing SQLAlchemy exception strings, which can contain
        # connection details or bound values. The transaction context rolls back.
        print("Provisioning failed due to a database or runtime error; no account was saved.", file=sys.stderr)
        return 1
    return 0 if succeeded else 1


if __name__ == "__main__":
    raise SystemExit(main())
