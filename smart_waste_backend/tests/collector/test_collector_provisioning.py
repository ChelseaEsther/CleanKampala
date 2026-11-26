from uuid import uuid4

import pytest
from sqlalchemy import Boolean, String, Uuid
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column
from sqlalchemy.orm.exc import DetachedInstanceError

from app.collector_logic import verify_collector_password
from app.collector_provisioning import (
    ProvisioningError,
    TeamChoice,
    create_first_collector,
    provision_first_collector,
    validate_member_details,
    validate_team_choice,
)
from scripts.provision_collector import run as run_provision_command


class _TestBase(DeclarativeBase):
    pass


class FakeTeam(_TestBase):
    __tablename__ = "provisioning_test_teams"
    id: Mapped[object] = mapped_column(Uuid, primary_key=True)
    name: Mapped[str] = mapped_column(String(120))
    active: Mapped[bool] = mapped_column(Boolean)


class FakeMember(_TestBase):
    __tablename__ = "provisioning_test_members"
    id: Mapped[object] = mapped_column(Uuid, primary_key=True, default=uuid4)
    team_id: Mapped[object] = mapped_column(Uuid)
    name: Mapped[str] = mapped_column(String(120))
    email: Mapped[str] = mapped_column(String(254))
    password_hash: Mapped[str] = mapped_column(String(255))
    role: Mapped[str] = mapped_column(String(20))
    active: Mapped[bool] = mapped_column(Boolean)

    def __getattribute__(self, name):
        if name in {"id", "team_id", "name", "email", "password_hash", "role", "active"}:
            state = object.__getattribute__(self, "__dict__")
            if state.get("_detached_expired", False):
                raise DetachedInstanceError("ORM object is detached and expired")
        return super().__getattribute__(name)


class FakeSession:
    def __init__(
        self, *, team=None, existing_collector=None, duplicate_email=None, flush_error=None
    ):
        self.team = team
        self.existing_collector = existing_collector
        self.duplicate_email = duplicate_email
        self.flush_error = flush_error
        self.added = []
        self.flushed = False

    def __enter__(self):
        return self

    def __exit__(self, error_type, error, traceback):
        return False

    class _Rows:
        def __init__(self, rows):
            self.rows = rows

        def all(self):
            return self.rows

    def scalars(self, statement):
        return self._Rows([self.team] if self.team is not None and self.team.active else [])

    def execute(self, statement, params=None):
        assert "pg_advisory_xact_lock" in str(statement)

    def scalar(self, statement):
        sql = str(statement)
        if "provisioning_test_teams" in sql:
            return self.team
        if "provisioning_test_members" in sql and "role" in sql:
            return self.existing_collector
        if "provisioning_test_members" in sql and "email" in sql:
            return self.duplicate_email
        raise AssertionError(f"Unexpected query: {sql}")

    def add(self, value):
        self.added.append(value)

    def flush(self):
        if self.flush_error is not None:
            raise self.flush_error
        for member in self.added:
            if member.id is None:
                member.id = uuid4()
        self.flushed = True


class FakeSessionFactory:
    def __init__(self, session):
        self.session = session
        self.committed = False
        self.rolled_back = False
        self.password_hash_at_commit = None

    class _Transaction:
        def __init__(self, owner):
            self.owner = owner

        def __enter__(self):
            return self.owner.session

        def __exit__(self, error_type, error, traceback):
            if error_type is None:
                self.owner.committed = True
                self.owner.password_hash_at_commit = self.owner.session.added[0].password_hash
            else:
                self.owner.rolled_back = True
            for member in self.owner.session.added:
                member.__dict__["_detached_expired"] = True
            return False

    def begin(self):
        return self._Transaction(self)

    def __call__(self):
        return self.session


def _valid_inputs(team_id):
    return dict(
        team_model=FakeTeam,
        member_model=FakeMember,
        name="  Grace Nakato  ",
        email="  GRACE@example.org ",
        team_id=team_id,
        password="a-long-safe-passphrase",
    )


def test_password_is_hashed_and_validated_without_plaintext_storage():
    team_id = uuid4()
    session = FakeSession(team=FakeTeam(id=team_id, name="Nakawa Team A", active=True))
    factory = FakeSessionFactory(session)
    collector = provision_first_collector(factory, **_valid_inputs(team_id))

    assert verify_collector_password("a-long-safe-passphrase", factory.password_hash_at_commit)
    assert factory.password_hash_at_commit != "a-long-safe-passphrase"
    assert collector.id is not None
    assert collector.email == "grace@example.org"
    with pytest.raises(DetachedInstanceError):
        _ = session.added[0].email
    assert session.flushed
    assert factory.committed
    assert not factory.rolled_back


def test_command_reports_success_using_values_after_session_closes():
    team_id = uuid4()
    team = FakeTeam(id=team_id, name="Nakawa Team A", active=True)
    factory = FakeSessionFactory(FakeSession(team=team))
    prompts = iter(("Grace Nakato", "grace@example.org", str(team_id)))
    messages = []

    succeeded = run_provision_command(
        session_factory=factory,
        team_model=FakeTeam,
        member_model=FakeMember,
        input_fn=lambda _prompt: next(prompts),
        password_fn=lambda _prompt: "a-long-safe-passphrase",
        output=messages.append,
    )

    assert succeeded
    assert factory.committed
    assert messages[-1] == "Created the first Collector account for grace@example.org."
    assert factory.password_hash_at_commit != "a-long-safe-passphrase"


def test_failed_account_creation_rolls_back_transaction():
    factory = FakeSessionFactory(FakeSession(team=None))
    with pytest.raises(ProvisioningError, match="does not exist or is inactive"):
        provision_first_collector(factory, **_valid_inputs(uuid4()))
    assert factory.rolled_back
    assert not factory.committed


def test_team_selection_requires_a_listed_active_team():
    team_id = uuid4()
    teams = [TeamChoice(team_id, "Nakawa Team A")]
    assert validate_team_choice(str(team_id), teams) == team_id
    with pytest.raises(ProvisioningError, match="active team list"):
        validate_team_choice(str(uuid4()), teams)
    with pytest.raises(ProvisioningError, match="listed IDs"):
        validate_team_choice("not-a-team-id", teams)


def test_inactive_or_missing_team_is_rejected():
    team_id = uuid4()
    for team in (None, FakeTeam(id=team_id, name="Inactive Team", active=False)):
        session = FakeSession(team=team)
        with pytest.raises(ProvisioningError, match="does not exist or is inactive"):
            create_first_collector(session, **_valid_inputs(team_id))
        assert session.added == []


def test_duplicate_email_is_rejected_before_member_creation():
    team_id = uuid4()
    session = FakeSession(
        team=FakeTeam(id=team_id, name="Nakawa Team A", active=True),
        duplicate_email=uuid4(),
    )
    with pytest.raises(ProvisioningError, match="email already exists"):
        create_first_collector(session, **_valid_inputs(team_id))
    assert session.added == []


def test_concurrent_duplicate_email_conflict_is_rolled_back_safely():
    team_id = uuid4()
    session = FakeSession(
        team=FakeTeam(id=team_id, name="Nakawa Team A", active=True),
        flush_error=IntegrityError("insert", {}, Exception("private database detail")),
    )
    factory = FakeSessionFactory(session)
    with pytest.raises(ProvisioningError, match="conflicted with existing data") as error:
        provision_first_collector(factory, **_valid_inputs(team_id))
    assert "private database detail" not in str(error.value)
    assert factory.rolled_back
    assert not factory.committed


def test_bootstrap_refuses_when_a_collector_already_exists():
    team_id = uuid4()
    session = FakeSession(
        team=FakeTeam(id=team_id, name="Nakawa Team A", active=True),
        existing_collector=uuid4(),
    )
    with pytest.raises(ProvisioningError, match="only run once"):
        create_first_collector(session, **_valid_inputs(team_id))
    assert session.added == []


@pytest.mark.parametrize(
    ("name", "email", "password"),
    [("", "valid@example.org", "a-long-safe-passphrase"),
     ("Grace", "bad-email", "a-long-safe-passphrase"),
     ("Grace", "valid@example.org", "short")],
)
def test_invalid_member_details_are_rejected(name, email, password):
    with pytest.raises(ProvisioningError):
        validate_member_details(name, email, password)
