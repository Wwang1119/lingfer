from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path


def _parse_int(env_key: str, default: int) -> int:
    raw = os.environ.get(env_key, "").strip()
    if not raw:
        return default
    return int(raw)


def _parse_bool(env_key: str, default: bool) -> bool:
    raw = os.environ.get(env_key, "").strip().lower()
    if not raw:
        return default
    return raw in ("1", "true", "yes", "on")


def _parse_email_set(env_key: str) -> frozenset[str]:
    raw = os.environ.get(env_key, "").strip()
    if not raw:
        return frozenset()
    items = [part.strip().lower() for part in raw.split(",") if part.strip()]
    return frozenset(items)


@dataclass(frozen=True)
class AuthConfig:
    # Bind loopback or private network by default during ICP filing private test
    bind_host: str = "127.0.0.1"
    bind_port: int = 8787
    db_path: Path = Path("./data/lingfer_auth.sqlite3")
    trust_proxy_headers: bool = False
    enable_learning_sync: bool = False

    # Independent cryptographic secrets (MUST be set in production/ECS env)
    challenge_hmac_secret: str = ""
    session_hmac_secret: str = ""
    email_hmac_secret: str = ""
    email_seal_secret: str = ""

    # Challenge & session lifetimes (initial tunable parameters from prompt)
    challenge_ttl_seconds: int = 600          # 10 minutes
    resend_cooldown_seconds: int = 60         # 60 seconds
    max_verify_attempts: int = 5              # max 5 checks per challenge
    access_token_ttl_seconds: int = 3600      # 1 hour
    refresh_token_ttl_seconds: int = 2592000  # 30 days

    # Persistent rate limits (email, source IP, global)
    email_hourly_send_limit: int = 5
    email_daily_send_limit: int = 10
    ip_hourly_send_limit: int = 15
    ip_daily_send_limit: int = 40
    global_hourly_send_limit: int = 80
    global_daily_send_limit: int = 180  # stays within DirectMail 200/day free tier
    ip_verify_15m_limit: int = 25
    email_verify_15m_limit: int = 15

    # Private-test recipient allowlist (empty = allow any valid email)
    allowed_test_emails: frozenset[str] = field(default_factory=frozenset)

    # Mailer configuration (Aliyun DirectMail Hangzhou public HTTPS endpoint)
    mail_driver: str = "directmail"  # "directmail" | "console_dev"
    directmail_endpoint: str = "https://dm.aliyuncs.com/"
    directmail_account_name: str = ""
    directmail_from_alias: str = "语渡"
    directmail_reply_to_address: bool = False
    directmail_tag_name: str = ""
    aliyun_ecs_ram_role: str = "auto"
    aliyun_access_key_id: str = ""
    aliyun_access_key_secret: str = ""
    aliyun_security_token: str = ""

    @classmethod
    def from_env(cls) -> "AuthConfig":
        env = os.environ.get("AUTH_ENV", "development").strip().lower()
        allow_ephemeral_dev_secrets = env in ("dev", "development", "test")

        def secret(key: str, dev_fallback: str) -> str:
            val = os.environ.get(key, "").strip()
            if val:
                if len(val) < 16 and not allow_ephemeral_dev_secrets:
                    raise ValueError(f"{key} must be at least 16 characters in non-dev environments")
                return val
            if allow_ephemeral_dev_secrets:
                return dev_fallback
            raise ValueError(f"Missing required secret environment variable: {key}")

        return cls(
            bind_host=os.environ.get("AUTH_BIND_HOST", "127.0.0.1").strip() or "127.0.0.1",
            bind_port=_parse_int("AUTH_BIND_PORT", 8787),
            db_path=Path(os.environ.get("AUTH_DB_PATH", "./data/lingfer_auth.sqlite3").strip()),
            trust_proxy_headers=_parse_bool("AUTH_TRUST_PROXY_HEADERS", False),
            enable_learning_sync=_parse_bool("AUTH_ENABLE_LEARNING_SYNC", False),
            challenge_hmac_secret=secret("AUTH_CHALLENGE_HMAC_SECRET", "dev-only-challenge-secret-do-not-use-in-prod"),
            session_hmac_secret=secret("AUTH_SESSION_HMAC_SECRET", "dev-only-session-secret-do-not-use-in-prod"),
            email_hmac_secret=secret("AUTH_EMAIL_HMAC_SECRET", "dev-only-email-hmac-secret-do-not-use-in-prod"),
            email_seal_secret=secret("AUTH_EMAIL_SEAL_SECRET", "dev-only-email-seal-secret-do-not-use-in-prod"),
            challenge_ttl_seconds=_parse_int("AUTH_CHALLENGE_TTL_SECONDS", 600),
            resend_cooldown_seconds=_parse_int("AUTH_RESEND_COOLDOWN_SECONDS", 60),
            max_verify_attempts=_parse_int("AUTH_MAX_VERIFY_ATTEMPTS", 5),
            access_token_ttl_seconds=_parse_int("AUTH_ACCESS_TOKEN_TTL_SECONDS", 3600),
            refresh_token_ttl_seconds=_parse_int("AUTH_REFRESH_TOKEN_TTL_SECONDS", 2592000),
            email_hourly_send_limit=_parse_int("AUTH_EMAIL_HOURLY_SEND_LIMIT", 5),
            email_daily_send_limit=_parse_int("AUTH_EMAIL_DAILY_SEND_LIMIT", 10),
            ip_hourly_send_limit=_parse_int("AUTH_IP_HOURLY_SEND_LIMIT", 15),
            ip_daily_send_limit=_parse_int("AUTH_IP_DAILY_SEND_LIMIT", 40),
            global_hourly_send_limit=_parse_int("AUTH_GLOBAL_HOURLY_SEND_LIMIT", 80),
            global_daily_send_limit=_parse_int("AUTH_GLOBAL_DAILY_SEND_LIMIT", 180),
            ip_verify_15m_limit=_parse_int("AUTH_IP_VERIFY_15M_LIMIT", 25),
            email_verify_15m_limit=_parse_int("AUTH_EMAIL_VERIFY_15M_LIMIT", 15),
            allowed_test_emails=_parse_email_set("AUTH_ALLOWED_TEST_EMAILS"),
            mail_driver=os.environ.get("AUTH_MAIL_DRIVER", "directmail").strip().lower() or "directmail",
            directmail_endpoint=os.environ.get("DIRECTMAIL_ENDPOINT", "https://dm.aliyuncs.com/").strip(),
            directmail_account_name=os.environ.get("DIRECTMAIL_ACCOUNT_NAME", "").strip(),
            directmail_from_alias=os.environ.get("DIRECTMAIL_FROM_ALIAS", "语渡").strip(),
            directmail_reply_to_address=_parse_bool("DIRECTMAIL_REPLY_TO_ADDRESS", False),
            directmail_tag_name=os.environ.get("DIRECTMAIL_TAG_NAME", "").strip(),
            aliyun_ecs_ram_role=os.environ.get("ALIYUN_ECS_RAM_ROLE", "auto").strip() or "auto",
            aliyun_access_key_id=os.environ.get("ALIYUN_ACCESS_KEY_ID", "").strip(),
            aliyun_access_key_secret=os.environ.get("ALIYUN_ACCESS_KEY_SECRET", "").strip(),
            aliyun_security_token=os.environ.get("ALIYUN_SECURITY_TOKEN", "").strip(),
        )
