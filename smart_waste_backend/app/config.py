import json
import re
from pathlib import Path

from pydantic import Field, SecretStr, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    database_url: str
    upload_dir: str = "uploads"
    ai_model_path: Path = Path(__file__).resolve().parents[2] / "ai_model" / "models" / "weights.pt"
    ai_candidate_confidence_threshold: float = Field(default=0.01, ge=0.0, le=1.0)
    ai_manual_review_threshold: float = Field(default=0.50, ge=0.0, le=1.0)
    ai_image_size: int = Field(default=640, ge=320, le=1280)
    report_fingerprint_hmac_key: SecretStr | None = None
    report_fingerprint_hmac_key_id: str | None = None
    # JSON object mapping retired key IDs to their secret values. Keep this whole
    # setting secret-typed so configuration representations mask the key material.
    report_fingerprint_hmac_keyring: SecretStr | None = None

    model_config = SettingsConfigDict(env_file=".env")

    @model_validator(mode="after")
    def validate_fingerprint_keys(self) -> "Settings":
        active_key = self.report_fingerprint_hmac_key
        active_key_id = self.report_fingerprint_hmac_key_id
        if (active_key is None) != (active_key_id is None):
            raise ValueError("Report fingerprint HMAC key and key ID must be configured together.")

        keyring: dict[str, object] = {}
        if self.report_fingerprint_hmac_keyring is not None:
            try:
                parsed = json.loads(self.report_fingerprint_hmac_keyring.get_secret_value())
            except (TypeError, json.JSONDecodeError) as exc:
                raise ValueError("Report fingerprint HMAC key ring must be a JSON object.") from exc
            if not isinstance(parsed, dict):
                raise ValueError("Report fingerprint HMAC key ring must be a JSON object.")
            keyring = parsed

        for key_id, key_value in keyring.items():
            if (
                not isinstance(key_id, str)
                or re.fullmatch(r"[A-Za-z0-9_-]{1,32}", key_id) is None
                or not isinstance(key_value, str)
                or len(key_value.encode("utf-8")) < 32
            ):
                raise ValueError("Report fingerprint HMAC key ring contains an invalid entry.")
        if active_key is not None:
            if (
                re.fullmatch(r"[A-Za-z0-9_-]{1,32}", active_key_id or "") is None
                or len(active_key.get_secret_value().encode("utf-8")) < 32
            ):
                raise ValueError("Active report fingerprint HMAC key configuration is invalid.")
            if active_key_id in keyring:
                raise ValueError("Active report fingerprint HMAC key ID must not appear in the key ring.")
        return self

    def report_fingerprint_hmac_keys(self) -> dict[str, bytes]:
        """Return active and verification keys without exposing them in settings output."""
        keys: dict[str, bytes] = {}
        if self.report_fingerprint_hmac_keyring is not None:
            # The contents were validated at settings construction. Parse again so
            # runtime updates in tests and controlled rotation are reflected.
            parsed = json.loads(self.report_fingerprint_hmac_keyring.get_secret_value())
            keys.update({key_id: key.encode("utf-8") for key_id, key in parsed.items()})
        if self.report_fingerprint_hmac_key is not None and self.report_fingerprint_hmac_key_id:
            keys[self.report_fingerprint_hmac_key_id] = (
                self.report_fingerprint_hmac_key.get_secret_value().encode("utf-8")
            )
        return keys


settings = Settings()
