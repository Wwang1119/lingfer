from __future__ import annotations

import json
import logging
import time
import uuid
from dataclasses import dataclass
from typing import Any, Callable, Optional

from .config import AuthConfig
from .crypto_utils import (
    compute_challenge_digest,
    constant_time_equals,
    generate_session_token,
    generate_six_digit_code,
    hmac_sha256_hex,
    mask_email,
    normalize_and_validate_email,
    seal_value,
)
from .db import immediate_transaction, open_connection, run_migrations
from .erasures import initialize_erasures, record_erasure
from .mailer import MailDeliveryError, Mailer


@dataclass
class ApiError(Exception):
    status_code: int
    code: str
    message: str
    retry_after_seconds: Optional[int] = None
    remaining_attempts: Optional[int] = None

    def to_dict(self, request_id: str) -> dict[str, Any]:
        err: dict[str, Any] = {
            "code": self.code,
            "message": self.message,
        }
        if self.retry_after_seconds is not None:
            err["retry_after_seconds"] = self.retry_after_seconds
        if self.remaining_attempts is not None:
            err["remaining_attempts"] = self.remaining_attempts
        return {
            "error": err,
            "request_id": request_id,
        }


class AuthService:
    """Core account & verification service.

    Guarantees:
    - Never logs raw email, verification codes, or raw session tokens.
    - Persists only HMAC-SHA256 digests for codes, tokens, and IP buckets, and AEAD-like sealed email.
    - Uses SQLite `BEGIN IMMEDIATE` for atomic single-use challenge consumption and refresh rotation.
    - Enforces persistent rate limits per email, source IP, and globally.
    """

    def __init__(
        self,
        config: AuthConfig,
        mailer: Mailer,
        *,
        clock: Callable[[], float] = time.time,
        logger: Optional[logging.Logger] = None,
    ) -> None:
        self._config = config
        self._mailer = mailer
        self._clock = clock
        self._logger = logger or logging.getLogger("lingfer.auth")
        run_migrations(config.db_path)
        initialize_erasures(config.db_path)

    @property
    def config(self) -> AuthConfig:
        return self._config

    def _now(self) -> int:
        return int(self._clock())

    def current_time(self) -> int:
        return self._now()

    def _email_hmac(self, normalized_email: str) -> str:
        return hmac_sha256_hex(self._config.email_hmac_secret, f"email:v1:{normalized_email}")

    def _ip_hmac(self, client_ip: str) -> str:
        ip_norm = (client_ip or "unknown").strip()
        return hmac_sha256_hex(self._config.email_hmac_secret, f"ip:v1:{ip_norm}")

    def _token_digest(self, raw_token: str) -> str:
        return hmac_sha256_hex(self._config.session_hmac_secret, f"token:v1:{raw_token}")

    def _audit(
        self,
        event: str,
        *,
        request_id: str,
        duration_ms: float,
        masked_email_val: str = "-",
        error_type: str = "",
        provider_request_id: str = "",
        status_code: int = 200,
    ) -> None:
        record: dict[str, Any] = {
            "event": event,
            "request_id": request_id,
            "masked_email": masked_email_val,
            "status_code": status_code,
            "duration_ms": round(duration_ms, 2),
        }
        if error_type:
            record["error_type"] = error_type
        if provider_request_id:
            record["provider_request_id"] = provider_request_id
        self._logger.info(json.dumps(record, ensure_ascii=False))

    def request_email_challenge(
        self,
        *,
        raw_email: str,
        client_ip: str,
        request_id: str,
    ) -> dict[str, Any]:
        started = time.perf_counter()
        normalized = normalize_and_validate_email(raw_email)
        if not normalized:
            self._audit(
                "challenge_rejected",
                request_id=request_id,
                duration_ms=(time.perf_counter() - started) * 1000,
                error_type="invalid_email",
                status_code=400,
            )
            raise ApiError(400, "invalid_email", "请输入格式正确的邮箱地址")

        masked = mask_email(normalized)

        if (
            self._config.allowed_test_emails
            and normalized not in self._config.allowed_test_emails
        ):
            self._audit(
                "challenge_rejected",
                request_id=request_id,
                duration_ms=(time.perf_counter() - started) * 1000,
                masked_email_val=masked,
                error_type="recipient_not_allowed",
                status_code=403,
            )
            raise ApiError(
                403,
                "recipient_not_allowed",
                "当前私测环境仅向已授权测试收件箱发送验证码",
            )

        now = self._now()
        email_key = self._email_hmac(normalized)
        ip_key = self._ip_hmac(client_ip)
        challenge_id = f"chl_{uuid.uuid4().hex}"
        code = generate_six_digit_code()
        digest = compute_challenge_digest(
            self._config.challenge_hmac_secret,
            challenge_id,
            email_key,
            code,
        )
        expires_at = now + self._config.challenge_ttl_seconds
        resend_available_at = now + self._config.resend_cooldown_seconds

        conn = open_connection(self._config.db_path)
        email_rate_event_id: Optional[int] = None
        try:
            with immediate_transaction(conn):
                # Prune stale rate-limit logs (>48h) opportunistically
                conn.execute(
                    "DELETE FROM rate_limit_events WHERE created_at < ?;",
                    (now - 172800,),
                )

                # 1. Check 60s resend cooldown on active/sent challenge for this email
                latest = conn.execute(
                    """
                    SELECT resend_available_at
                    FROM email_challenges
                    WHERE email_hmac = ? AND delivery_status IN ('pending', 'sent')
                    ORDER BY created_at DESC
                    LIMIT 1;
                    """,
                    (email_key,),
                ).fetchone()
                if latest is not None and latest["resend_available_at"] > now:
                    retry_after = max(1, int(latest["resend_available_at"] - now))
                    raise ApiError(
                        429,
                        "resend_cooldown",
                        f"验证码已发送，请 {retry_after} 秒后再试",
                        retry_after_seconds=retry_after,
                    )

                # 2. Check persistent sliding-window limits (email, IP, global)
                self._check_window_limit(
                    conn,
                    scope="send_email",
                    bucket_key=email_key,
                    now=now,
                    window_seconds=3600,
                    limit=self._config.email_hourly_send_limit,
                    message="该邮箱请求过于频繁，请稍后再试",
                )
                self._check_window_limit(
                    conn,
                    scope="send_email",
                    bucket_key=email_key,
                    now=now,
                    window_seconds=86400,
                    limit=self._config.email_daily_send_limit,
                    message="该邮箱今日验证码发送次数已达上限",
                )
                self._check_window_limit(
                    conn,
                    scope="send_ip",
                    bucket_key=ip_key,
                    now=now,
                    window_seconds=3600,
                    limit=self._config.ip_hourly_send_limit,
                    message="当前网络请求过于频繁，请稍后再试",
                )
                self._check_window_limit(
                    conn,
                    scope="send_ip",
                    bucket_key=ip_key,
                    now=now,
                    window_seconds=86400,
                    limit=self._config.ip_daily_send_limit,
                    message="当前网络今日请求次数已达上限",
                )
                self._check_window_limit(
                    conn,
                    scope="send_global",
                    bucket_key="global",
                    now=now,
                    window_seconds=3600,
                    limit=self._config.global_hourly_send_limit,
                    message="发信服务繁忙，请稍后再试",
                )
                self._check_window_limit(
                    conn,
                    scope="send_global",
                    bucket_key="global",
                    now=now,
                    window_seconds=86400,
                    limit=self._config.global_daily_send_limit,
                    message="今日发信额度已满，请明日再试",
                )

                # Record rate-limit events atomically before releasing lock
                cur = conn.execute(
                    "INSERT INTO rate_limit_events (scope, bucket_key, created_at) VALUES (?, ?, ?);",
                    ("send_email", email_key, now),
                )
                email_rate_event_id = cur.lastrowid
                conn.execute(
                    "INSERT INTO rate_limit_events (scope, bucket_key, created_at) VALUES (?, ?, ?);",
                    ("send_ip", ip_key, now),
                )
                conn.execute(
                    "INSERT INTO rate_limit_events (scope, bucket_key, created_at) VALUES (?, ?, ?);",
                    ("send_global", "global", now),
                )

                # Supersede any prior unconsumed challenges for this email so old codes become invalid
                conn.execute(
                    """
                    UPDATE email_challenges
                    SET superseded_at = ?
                    WHERE email_hmac = ?
                      AND consumed_at IS NULL
                      AND superseded_at IS NULL;
                    """,
                    (now, email_key),
                )

                conn.execute(
                    """
                    INSERT INTO email_challenges (
                        id, email_hmac, code_digest, attempt_count, max_attempts,
                        created_at, expires_at, resend_available_at,
                        delivery_status, request_ip_hmac
                    ) VALUES (?, ?, ?, 0, ?, ?, ?, ?, 'pending', ?);
                    """,
                    (
                        challenge_id,
                        email_key,
                        digest,
                        self._config.max_verify_attempts,
                        now,
                        expires_at,
                        resend_available_at,
                        ip_key,
                    ),
                )
        except ApiError as api_err:
            conn.close()
            self._audit(
                "challenge_rate_limited",
                request_id=request_id,
                duration_ms=(time.perf_counter() - started) * 1000,
                masked_email_val=masked,
                error_type=api_err.code,
                status_code=api_err.status_code,
            )
            raise
        except Exception:
            conn.close()
            raise

        # Dispatch email outside the SQLite write lock so slow SMTP/HTTPS doesn't stall DB readers/writers
        ttl_minutes = max(1, round(self._config.challenge_ttl_seconds / 60))
        try:
            receipt = self._mailer.send_verification_code(
                to_email=normalized,
                code=code,
                ttl_minutes=ttl_minutes,
            )
        except MailDeliveryError as mail_err:
            with immediate_transaction(conn):
                conn.execute(
                    """
                    UPDATE email_challenges
                    SET delivery_status = 'failed',
                        provider_request_id = ?
                    WHERE id = ?;
                    """,
                    (mail_err.provider_request_id or None, challenge_id),
                )
                if email_rate_event_id is not None:
                    conn.execute(
                        "DELETE FROM rate_limit_events WHERE id = ?;",
                        (email_rate_event_id,),
                    )
            conn.close()
            self._audit(
                "challenge_mail_failed",
                request_id=request_id,
                duration_ms=(time.perf_counter() - started) * 1000,
                masked_email_val=masked,
                error_type=mail_err.error_type,
                provider_request_id=mail_err.provider_request_id,
                status_code=503,
            )
            raise ApiError(
                503,
                "mail_delivery_failed",
                "验证码邮件发送失败，请稍后重试",
            ) from mail_err

        with immediate_transaction(conn):
            conn.execute(
                """
                UPDATE email_challenges
                SET delivery_status = 'sent',
                    provider_request_id = ?
                WHERE id = ?;
                """,
                (receipt.provider_request_id or None, challenge_id),
            )
        conn.close()

        self._audit(
            "challenge_sent",
            request_id=request_id,
            duration_ms=(time.perf_counter() - started) * 1000,
            masked_email_val=masked,
            provider_request_id=receipt.provider_request_id,
            status_code=200,
        )
        # Anti-enumeration: identical response regardless of whether user already exists
        return {
            "challenge_id": challenge_id,
            "masked_email": masked,
            "expires_in_seconds": self._config.challenge_ttl_seconds,
            "resend_after_seconds": self._config.resend_cooldown_seconds,
            "request_id": request_id,
        }

    def verify_email_challenge(
        self,
        *,
        raw_email: str,
        raw_code: str,
        challenge_id: Optional[str],
        client_ip: str,
        request_id: str,
    ) -> dict[str, Any]:
        started = time.perf_counter()
        normalized = normalize_and_validate_email(raw_email)
        if not normalized:
            raise ApiError(400, "invalid_email", "请输入格式正确的邮箱地址")

        masked = mask_email(normalized)
        code = (raw_code or "").strip()
        if len(code) != 6 or not code.isdigit():
            raise ApiError(400, "invalid_code_format", "请输入 6 位数字验证码")

        now = self._now()
        email_key = self._email_hmac(normalized)
        ip_key = self._ip_hmac(client_ip)

        conn = open_connection(self._config.db_path)
        try:
            with immediate_transaction(conn):
                # Persistent verification rate limits
                self._check_window_limit(
                    conn,
                    scope="verify_ip",
                    bucket_key=ip_key,
                    now=now,
                    window_seconds=900,
                    limit=self._config.ip_verify_15m_limit,
                    message="验证尝试过于频繁，请 15 分钟后再试",
                )
                self._check_window_limit(
                    conn,
                    scope="verify_email",
                    bucket_key=email_key,
                    now=now,
                    window_seconds=900,
                    limit=self._config.email_verify_15m_limit,
                    message="验证尝试过于频繁，请稍后再试",
                )
                conn.execute(
                    "INSERT INTO rate_limit_events (scope, bucket_key, created_at) VALUES (?, ?, ?);",
                    ("verify_ip", ip_key, now),
                )
                conn.execute(
                    "INSERT INTO rate_limit_events (scope, bucket_key, created_at) VALUES (?, ?, ?);",
                    ("verify_email", email_key, now),
                )

                if challenge_id and challenge_id.strip():
                    row = conn.execute(
                        """
                        SELECT *
                        FROM email_challenges
                        WHERE id = ? AND email_hmac = ? AND delivery_status = 'sent'
                        LIMIT 1;
                        """,
                        (challenge_id.strip(), email_key),
                    ).fetchone()
                else:
                    row = conn.execute(
                        """
                        SELECT *
                        FROM email_challenges
                        WHERE email_hmac = ? AND delivery_status = 'sent'
                        ORDER BY created_at DESC
                        LIMIT 1;
                        """,
                        (email_key,),
                    ).fetchone()

                if row is None:
                    raise ApiError(400, "invalid_code", "验证码错误或不存在，请重新获取")

                chl_id = row["id"]

                # If user didn't pass challenge_id (or passed an older one), check if this code actually belonged
                # to an earlier superseded challenge so we can give clear UX feedback ("该验证码已被新验证码替代")
                if row["superseded_at"] is not None:
                    raise ApiError(
                        400,
                        "code_superseded",
                        "已发送新的验证码，旧验证码已失效，请输入最新邮件中的验证码",
                    )

                if row["consumed_at"] is not None:
                    raise ApiError(
                        400,
                        "code_already_used",
                        "该验证码已使用，请重新获取验证码",
                    )

                if now >= int(row["expires_at"]):
                    raise ApiError(
                        400,
                        "code_expired",
                        "验证码已过期，请重新发送验证码",
                    )

                attempts = int(row["attempt_count"])
                max_attempts = int(row["max_attempts"])
                if attempts >= max_attempts:
                    raise ApiError(
                        429,
                        "too_many_attempts",
                        "验证码错误次数过多，该验证码已失效，请重新获取",
                        remaining_attempts=0,
                    )

                expected_digest = compute_challenge_digest(
                    self._config.challenge_hmac_secret,
                    chl_id,
                    email_key,
                    code,
                )
                if not constant_time_equals(expected_digest, row["code_digest"]):
                    # Also check if user accidentally typed a code from a recently superseded challenge
                    superseded_rows = conn.execute(
                        """
                        SELECT id, code_digest
                        FROM email_challenges
                        WHERE email_hmac = ?
                          AND superseded_at IS NOT NULL
                          AND created_at >= ?
                        ORDER BY created_at DESC
                        LIMIT 3;
                        """,
                        (email_key, now - self._config.challenge_ttl_seconds),
                    ).fetchall()
                    typed_old_superseded = any(
                        constant_time_equals(
                            compute_challenge_digest(
                                self._config.challenge_hmac_secret,
                                s_row["id"],
                                email_key,
                                code,
                            ),
                            s_row["code_digest"],
                        )
                        for s_row in superseded_rows
                    )

                    new_attempts = attempts + 1
                    conn.execute(
                        "UPDATE email_challenges SET attempt_count = ? WHERE id = ?;",
                        (new_attempts, chl_id),
                    )
                    # Commit incremented attempt count before raising!
                    remaining = max(0, max_attempts - new_attempts)
                    if remaining == 0:
                        raise _CommitBeforeRaise(
                            ApiError(
                                429,
                                "too_many_attempts",
                                "验证码错误次数已达上限，请重新获取验证码",
                                remaining_attempts=0,
                            )
                        )
                    if typed_old_superseded:
                        raise _CommitBeforeRaise(
                            ApiError(
                                400,
                                "code_superseded",
                                f"你输入的是旧邮件验证码，请输入最新一封邮件中的验证码（剩余 {remaining} 次机会）",
                                remaining_attempts=remaining,
                            )
                        )
                    raise _CommitBeforeRaise(
                        ApiError(
                            400,
                            "invalid_code",
                            f"验证码不正确，还可尝试 {remaining} 次",
                            remaining_attempts=remaining,
                        )
                    )

                # Atomic single-use consumption guard
                consume_cur = conn.execute(
                    """
                    UPDATE email_challenges
                    SET consumed_at = ?
                    WHERE id = ?
                      AND consumed_at IS NULL
                      AND superseded_at IS NULL
                      AND attempt_count < max_attempts;
                    """,
                    (now, chl_id),
                )
                if consume_cur.rowcount != 1:
                    raise ApiError(400, "code_already_used", "该验证码已使用，请勿重复提交")

                # Find existing active user or create a new user
                user_row = conn.execute(
                    "SELECT * FROM users WHERE email_hmac = ? AND status = 'active' LIMIT 1;",
                    (email_key,),
                ).fetchone()

                is_new_user = False
                if user_row is None:
                    is_new_user = True
                    user_id = f"usr_{uuid.uuid4().hex}"
                    sealed = seal_value(self._config.email_seal_secret, normalized)
                    conn.execute(
                        """
                        INSERT INTO users (
                            id, email_hmac, email_sealed, masked_email,
                            status, plan_tier, created_at, updated_at, last_login_at
                        ) VALUES (?, ?, ?, ?, 'active', 'free', ?, ?, ?);
                        """,
                        (user_id, email_key, sealed, masked, now, now, now),
                    )
                    created_at = now
                    plan_tier = "free"
                else:
                    user_id = user_row["id"]
                    created_at = int(user_row["created_at"])
                    plan_tier = str(user_row["plan_tier"])
                    conn.execute(
                        """
                        UPDATE users
                        SET masked_email = ?, updated_at = ?, last_login_at = ?
                        WHERE id = ?;
                        """,
                        (masked, now, now, user_id),
                    )

                # Issue new server-managed revocable session
                session_id = f"ses_{uuid.uuid4().hex}"
                raw_access = generate_session_token("lfa")
                raw_refresh = generate_session_token("lfr")
                access_exp = now + self._config.access_token_ttl_seconds
                refresh_exp = now + self._config.refresh_token_ttl_seconds

                conn.execute(
                    """
                    INSERT INTO sessions (
                        id, user_id, access_token_digest, refresh_token_digest,
                        created_at, access_expires_at, refresh_expires_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?);
                    """,
                    (
                        session_id,
                        user_id,
                        self._token_digest(raw_access),
                        self._token_digest(raw_refresh),
                        now,
                        access_exp,
                        refresh_exp,
                    ),
                )
        except _CommitBeforeRaise as commit_wrap:
            # Wait: `immediate_transaction` rolled back on exception! Re-apply the attempt increment cleanly:
            self._persist_failed_attempt_and_events(
                conn=conn,
                email_key=email_key,
                ip_key=ip_key,
                challenge_id=challenge_id,
                now=now,
            )
            conn.close()
            self._audit(
                "verify_failed",
                request_id=request_id,
                duration_ms=(time.perf_counter() - started) * 1000,
                masked_email_val=masked,
                error_type=commit_wrap.api_error.code,
                status_code=commit_wrap.api_error.status_code,
            )
            raise commit_wrap.api_error
        except ApiError as api_err:
            # Persist rate-limit event even when verification fails (unless rate_limited itself)
            if api_err.code != "rate_limited":
                try:
                    with immediate_transaction(conn):
                        conn.execute(
                            "INSERT INTO rate_limit_events (scope, bucket_key, created_at) VALUES (?, ?, ?);",
                            ("verify_ip", ip_key, now),
                        )
                        conn.execute(
                            "INSERT INTO rate_limit_events (scope, bucket_key, created_at) VALUES (?, ?, ?);",
                            ("verify_email", email_key, now),
                        )
                except Exception:
                    pass
            conn.close()
            self._audit(
                "verify_rejected",
                request_id=request_id,
                duration_ms=(time.perf_counter() - started) * 1000,
                masked_email_val=masked,
                error_type=api_err.code,
                status_code=api_err.status_code,
            )
            raise
        finally:
            try:
                conn.close()
            except Exception:
                pass

        self._audit(
            "verify_succeeded",
            request_id=request_id,
            duration_ms=(time.perf_counter() - started) * 1000,
            masked_email_val=masked,
            status_code=200,
        )
        return {
            "user": {
                "id": user_id,
                "masked_email": masked,
                "status": "active",
                "plan_tier": plan_tier,
                "is_new_user": is_new_user,
                "created_at": created_at,
                "last_login_at": now,
            },
            "session": {
                "session_id": session_id,
                "access_token": raw_access,
                "refresh_token": raw_refresh,
                "access_expires_at": access_exp,
                "refresh_expires_at": refresh_exp,
            },
            "request_id": request_id,
        }

    def get_me(self, *, access_token: str, request_id: str) -> dict[str, Any]:
        started = time.perf_counter()
        user_row, session_row = self._authenticate_access_token(access_token, request_id, started)
        self._audit(
            "get_me",
            request_id=request_id,
            duration_ms=(time.perf_counter() - started) * 1000,
            masked_email_val=user_row["masked_email"],
            status_code=200,
        )
        return {
            "user": {
                "id": user_row["id"],
                "masked_email": user_row["masked_email"],
                "status": user_row["status"],
                "plan_tier": user_row["plan_tier"],
                "created_at": int(user_row["created_at"]),
                "last_login_at": int(user_row["last_login_at"] or user_row["created_at"]),
            },
            "session": {
                "session_id": session_row["id"],
                "access_expires_at": int(session_row["access_expires_at"]),
                "refresh_expires_at": int(session_row["refresh_expires_at"]),
            },
            "request_id": request_id,
        }

    def refresh_session(self, *, refresh_token: str, request_id: str) -> dict[str, Any]:
        started = time.perf_counter()
        raw_refresh = (refresh_token or "").strip()
        if not raw_refresh:
            raise ApiError(401, "refresh_invalid", "登录状态已失效，请重新登录")

        now = self._now()
        old_refresh_digest = self._token_digest(raw_refresh)
        new_access = generate_session_token("lfa")
        new_refresh = generate_session_token("lfr")
        new_access_exp = now + self._config.access_token_ttl_seconds
        new_refresh_exp = now + self._config.refresh_token_ttl_seconds

        conn = open_connection(self._config.db_path)
        try:
            with immediate_transaction(conn):
                row = conn.execute(
                    """
                    SELECT s.id AS session_id, s.user_id, s.revoked_at, s.refresh_expires_at,
                           u.masked_email, u.status, u.plan_tier, u.created_at, u.last_login_at
                    FROM sessions s
                    JOIN users u ON u.id = s.user_id
                    WHERE s.refresh_token_digest = ?
                    LIMIT 1;
                    """,
                    (old_refresh_digest,),
                ).fetchone()

                if row is None:
                    raise ApiError(401, "refresh_invalid", "登录状态已失效，请重新登录")
                if row["revoked_at"] is not None or row["status"] != "active":
                    raise ApiError(401, "session_revoked", "该会话已退出或账号已注销，请重新登录")
                if now >= int(row["refresh_expires_at"]):
                    raise ApiError(401, "refresh_expired", "登录已过期，请重新验证邮箱")

                cur = conn.execute(
                    """
                    UPDATE sessions
                    SET access_token_digest = ?,
                        refresh_token_digest = ?,
                        access_expires_at = ?,
                        refresh_expires_at = ?,
                        last_refreshed_at = ?
                    WHERE id = ?
                      AND refresh_token_digest = ?
                      AND revoked_at IS NULL;
                    """,
                    (
                        self._token_digest(new_access),
                        self._token_digest(new_refresh),
                        new_access_exp,
                        new_refresh_exp,
                        now,
                        row["session_id"],
                        old_refresh_digest,
                    ),
                )
                if cur.rowcount != 1:
                    raise ApiError(401, "refresh_replayed", "会话凭据已更新，请重新登录")
        except ApiError as api_err:
            self._audit(
                "refresh_rejected",
                request_id=request_id,
                duration_ms=(time.perf_counter() - started) * 1000,
                error_type=api_err.code,
                status_code=api_err.status_code,
            )
            raise
        finally:
            conn.close()

        self._audit(
            "refresh_succeeded",
            request_id=request_id,
            duration_ms=(time.perf_counter() - started) * 1000,
            masked_email_val=row["masked_email"],
            status_code=200,
        )
        return {
            "user": {
                "id": row["user_id"],
                "masked_email": row["masked_email"],
                "status": row["status"],
                "plan_tier": row["plan_tier"],
                "created_at": int(row["created_at"]),
                "last_login_at": int(row["last_login_at"] or row["created_at"]),
            },
            "session": {
                "session_id": row["session_id"],
                "access_token": new_access,
                "refresh_token": new_refresh,
                "access_expires_at": new_access_exp,
                "refresh_expires_at": new_refresh_exp,
            },
            "request_id": request_id,
        }

    def logout(
        self,
        *,
        access_token: str,
        refresh_token: str = "",
        request_id: str,
    ) -> dict[str, Any]:
        started = time.perf_counter()
        raw_access = (access_token or "").strip()
        raw_refresh = (refresh_token or "").strip()
        if not raw_access and not raw_refresh:
            raise ApiError(401, "session_invalid", "未提供有效的会话凭据")

        now = self._now()
        conn = open_connection(self._config.db_path)
        masked = "-"
        try:
            with immediate_transaction(conn):
                row = None
                if raw_access:
                    row = conn.execute(
                        """
                        SELECT s.id, u.masked_email
                        FROM sessions s
                        JOIN users u ON u.id = s.user_id
                        WHERE s.access_token_digest = ?
                        LIMIT 1;
                        """,
                        (self._token_digest(raw_access),),
                    ).fetchone()
                if row is None and raw_refresh:
                    row = conn.execute(
                        """
                        SELECT s.id, u.masked_email
                        FROM sessions s
                        JOIN users u ON u.id = s.user_id
                        WHERE s.refresh_token_digest = ?
                        LIMIT 1;
                        """,
                        (self._token_digest(raw_refresh),),
                    ).fetchone()
                if row is None:
                    raise ApiError(401, "session_invalid", "会话不存在或已失效")

                masked = row["masked_email"]
                conn.execute(
                    """
                    UPDATE sessions
                    SET revoked_at = COALESCE(revoked_at, ?),
                        revoke_reason = COALESCE(revoke_reason, 'user_logout')
                    WHERE id = ?;
                    """,
                    (now, row["id"]),
                )
        finally:
            conn.close()

        self._audit(
            "logout_succeeded",
            request_id=request_id,
            duration_ms=(time.perf_counter() - started) * 1000,
            masked_email_val=masked,
            status_code=200,
        )
        return {
            "revoked": True,
            "request_id": request_id,
        }

    def delete_account(self, *, access_token: str, request_id: str) -> dict[str, Any]:
        started = time.perf_counter()
        conn = open_connection(self._config.db_path)
        try:
            with immediate_transaction(conn):
                user_row, _ = self.require_session(conn, access_token)
                user_id = user_row["id"]
                email_key = user_row["email_hmac"]
                masked = user_row["masked_email"]
                now = self._now()
                record_erasure(conn, self._config.db_path, user_id, None, now)
                conn.execute(
                    "DELETE FROM sessions WHERE user_id = ?;",
                    (user_id,),
                )
                conn.execute(
                    "DELETE FROM email_challenges WHERE email_hmac = ?;",
                    (email_key,),
                )
                conn.execute(
                    "DELETE FROM users WHERE id = ?;",
                    (user_id,),
                )
                conn.execute(
                    """
                    INSERT INTO account_deletion_receipts (id, deleted_user_id, deleted_at)
                    VALUES (?, ?, ?);
                    """,
                    (f"del_{uuid.uuid4().hex}", user_id, now),
                )
        finally:
            conn.close()

        self._audit(
            "account_deleted",
            request_id=request_id,
            duration_ms=(time.perf_counter() - started) * 1000,
            masked_email_val=masked,
            status_code=200,
        )
        return {
            "deleted": True,
            "deleted_at": now,
            "request_id": request_id,
        }

    def require_session(self, conn, access_token: str) -> tuple[dict, dict]:
        """Verify in the very transaction that consumes the account identity."""
        raw = (access_token or "").strip()
        if not raw:
            raise ApiError(401, "session_invalid", "未登录或会话凭据缺失")

        now = self._now()
        digest = self._token_digest(raw)
        session_row = conn.execute(
            "SELECT * FROM sessions WHERE access_token_digest = ? LIMIT 1;",
            (digest,),
        ).fetchone()
        if session_row is None:
            raise ApiError(401, "session_invalid", "会话无效，请重新登录")
        if session_row["revoked_at"] is not None:
            raise ApiError(401, "session_revoked", "会话已退出，请重新登录")
        if now >= int(session_row["access_expires_at"]):
            raise ApiError(401, "session_expired", "访问凭据已过期")

        user_row = conn.execute(
            "SELECT * FROM users WHERE id = ? AND status = 'active' LIMIT 1;",
            (session_row["user_id"],),
        ).fetchone()
        if user_row is None:
            raise ApiError(401, "account_not_found", "账号不存在或已删除")
        return dict(user_row), dict(session_row)

    def _authenticate_access_token(
        self,
        access_token: str,
        request_id: str,
        started: float,
    ) -> tuple[Any, Any]:
        conn = open_connection(self._config.db_path)
        try:
            return self.require_session(conn, access_token)
        except ApiError as api_err:
            self._audit(
                "auth_check_failed",
                request_id=request_id,
                duration_ms=(time.perf_counter() - started) * 1000,
                error_type=api_err.code,
                status_code=api_err.status_code,
            )
            raise
        finally:
            conn.close()

    def _persist_failed_attempt_and_events(
        self,
        *,
        conn: Any,
        email_key: str,
        ip_key: str,
        challenge_id: Optional[str],
        now: int,
    ) -> None:
        with immediate_transaction(conn):
            conn.execute(
                "INSERT INTO rate_limit_events (scope, bucket_key, created_at) VALUES (?, ?, ?);",
                ("verify_ip", ip_key, now),
            )
            conn.execute(
                "INSERT INTO rate_limit_events (scope, bucket_key, created_at) VALUES (?, ?, ?);",
                ("verify_email", email_key, now),
            )
            if challenge_id and challenge_id.strip():
                conn.execute(
                    """
                    UPDATE email_challenges
                    SET attempt_count = attempt_count + 1
                    WHERE id = ? AND email_hmac = ? AND delivery_status = 'sent';
                    """,
                    (challenge_id.strip(), email_key),
                )
            else:
                conn.execute(
                    """
                    UPDATE email_challenges
                    SET attempt_count = attempt_count + 1
                    WHERE id = (
                        SELECT id FROM email_challenges
                        WHERE email_hmac = ? AND delivery_status = 'sent'
                        ORDER BY created_at DESC LIMIT 1
                    );
                    """,
                    (email_key,),
                )

    @staticmethod
    def _check_window_limit(
        conn: Any,
        *,
        scope: str,
        bucket_key: str,
        now: int,
        window_seconds: int,
        limit: int,
        message: str,
    ) -> None:
        cutoff = now - window_seconds
        row = conn.execute(
            """
            SELECT COUNT(*) AS cnt, MIN(created_at) AS oldest
            FROM rate_limit_events
            WHERE scope = ? AND bucket_key = ? AND created_at > ?;
            """,
            (scope, bucket_key, cutoff),
        ).fetchone()
        cnt = int(row["cnt"] or 0)
        if cnt >= limit:
            oldest = int(row["oldest"] or now)
            retry_after = max(1, (oldest + window_seconds) - now)
            raise ApiError(
                429,
                "rate_limited",
                message,
                retry_after_seconds=retry_after,
            )


class _CommitBeforeRaise(Exception):
    def __init__(self, api_error: ApiError) -> None:
        super().__init__(api_error.message)
        self.api_error = api_error
