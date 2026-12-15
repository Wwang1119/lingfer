from __future__ import annotations

import concurrent.futures
import io
import json
import logging
import sqlite3
import tempfile
import threading
import unittest
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

from server.auth.backup import verify_sqlite_integrity
from server.auth.config import AuthConfig
from server.auth.db import backup_database
from server.auth.mailer import (
    AliyunDirectMailAdapter,
    EcsRamRoleCredentialProvider,
    MailDeliveryError,
    MemoryMailer,
)
from server.auth.server import LingferAuthHTTPServer
from server.auth.service import AuthService


class FakeClock:
    def __init__(self, initial: float = 1_765_242_000.0) -> None:
        self.now = initial

    def __call__(self) -> float:
        return self.now

    def advance(self, seconds: float) -> None:
        self.now += seconds


class AuthBackendEndToEndTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmpdir = tempfile.TemporaryDirectory()
        self.db_path = Path(self.tmpdir.name) / "auth_test.sqlite3"
        self.clock = FakeClock()
        self.mailer = MemoryMailer()
        self.log_stream = io.StringIO()
        self.logger = logging.getLogger(f"lingfer.auth.test.{id(self)}")
        self.logger.setLevel(logging.INFO)
        self.logger.handlers = [logging.StreamHandler(self.log_stream)]
        self.logger.propagate = False

        self.config = AuthConfig(
            bind_host="127.0.0.1",
            bind_port=0,
            db_path=self.db_path,
            challenge_hmac_secret="test-challenge-secret-independent-1111",
            session_hmac_secret="test-session-secret-independent-2222",
            email_hmac_secret="test-email-hmac-secret-independent-3333",
            email_seal_secret="test-email-seal-secret-independent-4444",
            challenge_ttl_seconds=600,
            resend_cooldown_seconds=60,
            max_verify_attempts=5,
            access_token_ttl_seconds=3600,
            refresh_token_ttl_seconds=2592000,
            email_hourly_send_limit=4,
            email_daily_send_limit=8,
            ip_hourly_send_limit=10,
            ip_daily_send_limit=20,
            global_hourly_send_limit=20,
            global_daily_send_limit=50,
        )
        self.service = AuthService(
            config=self.config,
            mailer=self.mailer,
            clock=self.clock,
            logger=self.logger,
        )
        self.httpd = LingferAuthHTTPServer(("127.0.0.1", 0), self.service)
        self.port = self.httpd.server_address[1]
        self.server_thread = threading.Thread(target=self.httpd.serve_forever, daemon=True)
        self.server_thread.start()

    def tearDown(self) -> None:
        self.httpd.shutdown()
        self.httpd.server_close()
        self.tmpdir.cleanup()

    def _request(
        self,
        method: str,
        path: str,
        body: dict | None = None,
        token: str = "",
        headers: dict[str, str] | None = None,
    ) -> tuple[int, dict]:
        url = f"http://127.0.0.1:{self.port}{path}"
        req_headers = {"Accept": "application/json"}
        if headers:
            req_headers.update(headers)
        if token:
            req_headers["Authorization"] = f"Bearer {token}"
        data = None
        if body is not None:
            data = json.dumps(body).encode("utf-8")
            req_headers["Content-Type"] = "application/json"

        req = urllib.request.Request(url, data=data, method=method, headers=req_headers)
        try:
            with urllib.request.urlopen(req, timeout=5.0) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as err:
            return err.code, json.loads(err.read().decode("utf-8"))

    def test_first_login_relogin_refresh_logout_delete_and_no_plaintext_storage(self) -> None:
        email = "ReaderAlpha@mail.example"
        status, chl = self._request("POST", "/v1/auth/email/challenges", {"email": email})
        self.assertEqual(status, 200)
        self.assertEqual(chl["masked_email"], "r***a@mail.example")
        self.assertEqual(len(self.mailer.outbox), 1)
        code1 = self.mailer.outbox[-1].code

        # First login creates user
        status, verified1 = self._request(
            "POST",
            "/v1/auth/email/verify",
            {"email": email, "code": code1, "challenge_id": chl["challenge_id"]},
        )
        self.assertEqual(status, 200)
        self.assertTrue(verified1["user"]["is_new_user"])
        user_id = verified1["user"]["id"]
        access1 = verified1["session"]["access_token"]
        refresh1 = verified1["session"]["refresh_token"]

        # Ensure SQLite DB and logs contain ZERO plaintext email, code, or raw session tokens
        conn = sqlite3.connect(str(self.db_path))
        dump_text = "\n".join(conn.iterdump())
        conn.close()
        self.assertNotIn("readeralpha@mail.example", dump_text.lower())
        self.assertNotIn(access1, dump_text)
        self.assertNotIn(refresh1, dump_text)
        logs = self.log_stream.getvalue()
        self.assertNotIn("readeralpha@mail.example", logs.lower())
        self.assertNotIn(code1, logs)
        self.assertNotIn(access1, logs)
        self.assertIn("r***a@mail.example", logs)

        # GET /v1/me returns masked account
        status, me = self._request("GET", "/v1/me", token=access1)
        self.assertEqual(status, 200)
        self.assertEqual(me["user"]["id"], user_id)
        self.assertEqual(me["user"]["masked_email"], "r***a@mail.example")

        # Re-login after 61s logs into the exact same account
        self.clock.advance(61)
        status, chl2 = self._request("POST", "/v1/auth/email/challenges", {"email": "readeralpha@mail.example"})
        self.assertEqual(status, 200)
        code2 = self.mailer.outbox[-1].code
        status, verified2 = self._request(
            "POST",
            "/v1/auth/email/verify",
            {"email": email, "code": code2, "challenge_id": chl2["challenge_id"]},
        )
        self.assertEqual(status, 200)
        self.assertFalse(verified2["user"]["is_new_user"])
        self.assertEqual(verified2["user"]["id"], user_id)

        # Refresh rotates tokens and rejects replaying old refresh token
        status, refreshed = self._request("POST", "/v1/auth/refresh", {"refresh_token": refresh1})
        self.assertEqual(status, 200)
        access_rotated = refreshed["session"]["access_token"]
        status_replay_ref, _ = self._request("POST", "/v1/auth/refresh", {"refresh_token": refresh1})
        self.assertEqual(status_replay_ref, 401)

        # Logout revokes session immediately
        status, _ = self._request("POST", "/v1/auth/logout", token=access_rotated)
        self.assertEqual(status, 200)
        status_after_logout, _ = self._request("GET", "/v1/me", token=access_rotated)
        self.assertEqual(status_after_logout, 401)

        # Second session still active until account deletion wipes all sessions + user record
        access2 = verified2["session"]["access_token"]
        status_del, del_body = self._request("DELETE", "/v1/me", token=access2)
        self.assertEqual(status_del, 200)
        self.assertTrue(del_body["deleted"])
        status_after_del, _ = self._request("GET", "/v1/me", token=access2)
        self.assertEqual(status_after_del, 401)

        # Signing up again after deletion creates a brand-new user ID
        self.clock.advance(61)
        _, chl3 = self._request("POST", "/v1/auth/email/challenges", {"email": email})
        code3 = self.mailer.outbox[-1].code
        status3, verified3 = self._request("POST", "/v1/auth/email/verify", {"email": email, "code": code3})
        self.assertEqual(status3, 200)
        self.assertTrue(verified3["user"]["is_new_user"])
        self.assertNotEqual(verified3["user"]["id"], user_id)

    def test_wrong_code_lockout_expiry_resend_supersede_and_replay(self) -> None:
        email = "tester_lock@inbox.example"
        _, chl = self._request("POST", "/v1/auth/email/challenges", {"email": email})
        real_code = self.mailer.outbox[-1].code
        wrong_code = "000000" if real_code != "000000" else "999999"

        # 4 wrong attempts -> 400 invalid_code with remaining_attempts 4..1
        for expected_rem in (4, 3, 2, 1):
            st, body = self._request("POST", "/v1/auth/email/verify", {"email": email, "code": wrong_code})
            self.assertEqual(st, 400)
            self.assertEqual(body["error"]["code"], "invalid_code")
            self.assertEqual(body["error"]["remaining_attempts"], expected_rem)

        # 5th wrong attempt -> 429 too_many_attempts
        st5, body5 = self._request("POST", "/v1/auth/email/verify", {"email": email, "code": wrong_code})
        self.assertEqual(st5, 429)
        self.assertEqual(body5["error"]["code"], "too_many_attempts")

        # Even entering the real code now is rejected because challenge is locked
        st_locked, _ = self._request("POST", "/v1/auth/email/verify", {"email": email, "code": real_code})
        self.assertEqual(st_locked, 429)

        # Cooldown (<60s) blocks immediate resend
        self.clock.advance(20)
        st_cd, cd_body = self._request("POST", "/v1/auth/email/challenges", {"email": email})
        self.assertEqual(st_cd, 429)
        self.assertEqual(cd_body["error"]["code"], "resend_cooldown")
        self.assertEqual(cd_body["error"]["retry_after_seconds"], 40)

        # After cooldown, resend issues code B; another resend issues code C (superseding code B)
        self.clock.advance(41)
        _, chl_b = self._request("POST", "/v1/auth/email/challenges", {"email": email})
        code_b = self.mailer.outbox[-1].code
        self.clock.advance(61)
        _, chl_c = self._request("POST", "/v1/auth/email/challenges", {"email": email})
        code_c = self.mailer.outbox[-1].code

        # Submitting superseded code_b (either with old challenge_id or latest) fails with code_superseded
        st_sup1, sup1 = self._request(
            "POST",
            "/v1/auth/email/verify",
            {"email": email, "code": code_b, "challenge_id": chl_b["challenge_id"]},
        )
        self.assertEqual(st_sup1, 400)
        self.assertEqual(sup1["error"]["code"], "code_superseded")

        if code_b != code_c:
            st_sup2, sup2 = self._request(
                "POST",
                "/v1/auth/email/verify",
                {"email": email, "code": code_b, "challenge_id": chl_c["challenge_id"]},
            )
            self.assertEqual(st_sup2, 400)
            self.assertEqual(sup2["error"]["code"], "code_superseded")

        # Expiry test (>600s)
        self.clock.advance(601)
        st_exp, exp_body = self._request("POST", "/v1/auth/email/verify", {"email": email, "code": code_c})
        self.assertEqual(st_exp, 400)
        self.assertEqual(exp_body["error"]["code"], "code_expired")

        # Fresh challenge for replay test
        email2 = "replay_check@mail.example"
        self.clock.advance(3700)
        _, chl_r = self._request("POST", "/v1/auth/email/challenges", {"email": email2})
        code_r = self.mailer.outbox[-1].code
        st_ok, _ = self._request("POST", "/v1/auth/email/verify", {"email": email2, "code": code_r})
        self.assertEqual(st_ok, 200)
        st_rep, rep_body = self._request(
            "POST",
            "/v1/auth/email/verify",
            {"email": email2, "code": code_r, "challenge_id": chl_r["challenge_id"]},
        )
        self.assertEqual(st_rep, 400)
        self.assertEqual(rep_body["error"]["code"], "code_already_used")

    def test_concurrent_verification_allows_strictly_one_winner(self) -> None:
        email = "race_condition@mail.example"
        _, chl = self._request("POST", "/v1/auth/email/challenges", {"email": email})
        code = self.mailer.outbox[-1].code
        barrier = threading.Barrier(16)

        def worker() -> tuple[int, dict]:
            barrier.wait(timeout=5.0)
            return self._request(
                "POST",
                "/v1/auth/email/verify",
                {"email": email, "code": code, "challenge_id": chl["challenge_id"]},
            )

        with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
            results = list(pool.map(lambda _: worker(), range(16)))

        successes = [r for r in results if r[0] == 200]
        failures = [r for r in results if r[0] != 200]
        self.assertEqual(len(successes), 1)
        self.assertEqual(len(failures), 15)
        for st, body in failures:
            self.assertIn(st, (400, 429))
            self.assertIn(body["error"]["code"], ("code_already_used", "rate_limited"))

    def test_send_failure_persistent_rate_limit_and_account_isolation(self) -> None:
        # 1. Mail send failure returns 503 and releases per-email cooldown for retry
        email_a = "user_a@mail.example"
        self.mailer.next_error = MailDeliveryError(
            "DirectMail quota error",
            error_type="directmail_http_error",
            status_code=500,
            provider_request_id="DM-REQ-FAIL-01",
        )
        st_fail, fail_body = self._request("POST", "/v1/auth/email/challenges", {"email": email_a})
        self.assertEqual(st_fail, 503)
        self.assertEqual(fail_body["error"]["code"], "mail_delivery_failed")

        # Immediate retry succeeds without waiting 60s
        st_retry, _ = self._request("POST", "/v1/auth/email/challenges", {"email": email_a})
        self.assertEqual(st_retry, 200)
        code_a = self.mailer.outbox[-1].code
        _, auth_a = self._request("POST", "/v1/auth/email/verify", {"email": email_a, "code": code_a})

        # 2. Account isolation: User B gets distinct user_id and cannot see User A
        email_b = "user_b@inbox.example"
        _, _ = self._request("POST", "/v1/auth/email/challenges", {"email": email_b})
        code_b = self.mailer.outbox[-1].code
        _, auth_b = self._request("POST", "/v1/auth/email/verify", {"email": email_b, "code": code_b})

        self.assertNotEqual(auth_a["user"]["id"], auth_b["user"]["id"])
        _, me_a = self._request("GET", "/v1/me", token=auth_a["session"]["access_token"])
        _, me_b = self._request("GET", "/v1/me", token=auth_b["session"]["access_token"])
        self.assertEqual(me_a["user"]["masked_email"], "u***a@mail.example")
        self.assertEqual(me_b["user"]["masked_email"], "u***b@inbox.example")

        # 3. Persistent email hourly send limit survives service re-instantiation & SQLite backup
        for _ in range(3):
            self.clock.advance(65)
            st, _ = self._request("POST", "/v1/auth/email/challenges", {"email": email_a})
            self.assertEqual(st, 200)

        # Backup DB and reload fresh AuthService to prove rate-limit state is persisted on disk
        backup_path = Path(self.tmpdir.name) / "backup_copy.sqlite3"
        backup_database(self.db_path, backup_path)
        self.assertTrue(verify_sqlite_integrity(backup_path))

        restarted_service = AuthService(
            config=self.config,
            mailer=self.mailer,
            clock=self.clock,
            logger=self.logger,
        )
        self.httpd.auth_service = restarted_service
        self.clock.advance(65)
        st_lim, lim_body = self._request("POST", "/v1/auth/email/challenges", {"email": email_a})
        self.assertEqual(st_lim, 429)
        self.assertEqual(lim_body["error"]["code"], "rate_limited")

    def test_ecs_imds_v2_ram_role_and_directmail_rpc_signature(self) -> None:
        calls: list[tuple[str, str, dict, bytes | None]] = []

        class FakeResp:
            def __init__(self, text: str) -> None:
                self._bytes = text.encode("utf-8")

            def read(self) -> bytes:
                return self._bytes

            def __enter__(self) -> "FakeResp":
                return self

            def __exit__(self, *args: object) -> None:
                return None

        def fake_urlopen(req: urllib.request.Request, timeout: float = 5.0) -> FakeResp:
            calls.append((req.get_method(), req.full_url, dict(req.header_items()), req.data))
            if req.full_url.endswith("/api/token"):
                return FakeResp("imds-v2-session-token")
            if req.full_url.endswith("/security-credentials/"):
                return FakeResp("lingfer-ecs-directmail-role\n")
            if "/security-credentials/lingfer-ecs-directmail-role" in req.full_url:
                return FakeResp(
                    json.dumps(
                        {
                            "Code": "Success",
                            "AccessKeyId": "STS.TESTAK123456",
                            "AccessKeySecret": "test-sts-secret-xyz",
                            "SecurityToken": "CAIS-sts-security-token-abc",
                            "Expiration": "2026-12-09T12:00:00Z",
                        }
                    )
                )
            if "dm.aliyuncs.com" in req.full_url:
                return FakeResp(json.dumps({"RequestId": "DM-REQ-20261209-OK", "EnvId": "env123"}))
            raise AssertionError(f"Unexpected URL: {req.full_url}")

        provider = EcsRamRoleCredentialProvider(
            role_name="auto",
            urlopen_fn=fake_urlopen,
            clock=lambda: 1_765_242_000.0,
        )
        adapter = AliyunDirectMailAdapter(
            credential_provider=provider,
            endpoint="https://dm.aliyuncs.com/",
            account_name="verify@sender.example",
            from_alias="语渡",
            urlopen_fn=fake_urlopen,
            clock=lambda: 1_765_242_000.0,
        )
        receipt = adapter.send_verification_code(
            to_email="authorized@mail.example",
            code="618402",
            ttl_minutes=10,
        )
        self.assertEqual(receipt.provider_request_id, "DM-REQ-20261209-OK")
        self.assertEqual(len(calls), 4)
        dm_method, dm_url, _, dm_body = calls[-1]
        self.assertEqual(dm_method, "POST")
        self.assertEqual(dm_url, "https://dm.aliyuncs.com/")
        parsed_form = urllib.parse.parse_qs((dm_body or b"").decode("utf-8"))
        self.assertEqual(parsed_form["Action"], ["SingleSendMail"])
        self.assertEqual(parsed_form["Version"], ["2015-11-23"])
        self.assertEqual(parsed_form["AccountName"], ["verify@sender.example"])
        self.assertEqual(parsed_form["SecurityToken"], ["CAIS-sts-security-token-abc"])
        self.assertIn("Signature", parsed_form)

        # Second send reuses cached STS credentials without hitting IMDS again
        adapter.send_verification_code(to_email="authorized@mail.example", code="729104", ttl_minutes=10)
        self.assertEqual(len(calls), 5)


if __name__ == "__main__":
    unittest.main()
