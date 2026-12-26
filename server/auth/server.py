from __future__ import annotations

import json
import logging
import re
import sys
import urllib.parse
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any, Optional

from .config import AuthConfig
from .learning_sync import LearningSync
from .mailer import build_mailer_from_config
from .service import ApiError, AuthService

MAX_JSON_BODY_BYTES = 16 * 1024


class LingferAuthHTTPServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    request_queue_size = 128

    def __init__(self, server_address: tuple[str, int], auth_service: AuthService) -> None:
        super().__init__(server_address, AuthRequestHandler)
        self.auth_service = auth_service
        self.learning = LearningSync(auth_service)


class AuthRequestHandler(BaseHTTPRequestHandler):
    server: LingferAuthHTTPServer
    protocol_version = "HTTP/1.1"
    timeout = 20

    def log_message(self, format: str, *args: Any) -> None:
        # Suppress default BaseHTTPRequestHandler access logs so client IPs / query strings aren't dumped raw
        return

    def do_GET(self) -> None:
        request_id = self._extract_request_id()
        parsed = urllib.parse.urlsplit(self.path)
        path = parsed.path.rstrip("/") or "/"

        try:
            if path.startswith("/v1/sync/"):
                self._handle_sync(path[len("/v1/sync/"):], parsed.query, request_id)
                return
            if path in ("/healthz", "/v1/healthz"):
                self._send_json(200, {"ok": True, "service": "lingfer-auth", "version": "v1"}, request_id)
                return

            if path == "/v1/me":
                token = self._extract_bearer_token()
                payload = self.server.auth_service.get_me(
                    access_token=token,
                    request_id=request_id,
                )
                self._send_json(200, payload, request_id)
                return

            raise ApiError(404, "not_found", "接口不存在")
        except ApiError as err:
            self._send_json(err.status_code, err.to_dict(request_id), request_id, err.retry_after_seconds)
        except Exception:
            logging.getLogger("lingfer.auth").exception("Unhandled GET error request_id=%s", request_id)
            self._send_json(
                500,
                {"error": {"code": "internal_error", "message": "账号服务内部错误"}, "request_id": request_id},
                request_id,
            )

    def do_POST(self) -> None:
        request_id = self._extract_request_id()
        parsed = urllib.parse.urlsplit(self.path)
        path = parsed.path.rstrip("/") or "/"

        try:
            if path.startswith("/v1/sync/"):
                self._handle_sync(path[len("/v1/sync/"):], parsed.query, request_id)
                return
            body = self._read_json_body(allow_empty=path == "/v1/auth/logout")
            client_ip = self._resolve_client_ip()

            if path == "/v1/auth/email/challenges":
                payload = self.server.auth_service.request_email_challenge(
                    raw_email=str(body.get("email", "")),
                    client_ip=client_ip,
                    request_id=request_id,
                )
                self._send_json(200, payload, request_id)
                return

            if path == "/v1/auth/email/verify":
                chl_raw = body.get("challenge_id")
                payload = self.server.auth_service.verify_email_challenge(
                    raw_email=str(body.get("email", "")),
                    raw_code=str(body.get("code", "")),
                    challenge_id=str(chl_raw) if chl_raw else None,
                    client_ip=client_ip,
                    request_id=request_id,
                )
                self._send_json(200, payload, request_id)
                return

            if path == "/v1/auth/refresh":
                payload = self.server.auth_service.refresh_session(
                    refresh_token=str(body.get("refresh_token", "")),
                    request_id=request_id,
                )
                self._send_json(200, payload, request_id)
                return

            if path == "/v1/auth/logout":
                token = self._extract_bearer_token()
                payload = self.server.auth_service.logout(
                    access_token=token,
                    refresh_token=str(body.get("refresh_token", "")),
                    request_id=request_id,
                )
                self._send_json(200, payload, request_id)
                return

            raise ApiError(404, "not_found", "接口不存在")
        except ApiError as err:
            self._send_json(err.status_code, err.to_dict(request_id), request_id, err.retry_after_seconds)
        except Exception:
            logging.getLogger("lingfer.auth").exception("Unhandled POST error request_id=%s", request_id)
            self._send_json(
                500,
                {"error": {"code": "internal_error", "message": "账号服务内部错误"}, "request_id": request_id},
                request_id,
            )

    def do_DELETE(self) -> None:
        request_id = self._extract_request_id()
        parsed = urllib.parse.urlsplit(self.path)
        path = parsed.path.rstrip("/") or "/"

        try:
            if path.startswith("/v1/sync/"):
                self._handle_sync(path[len("/v1/sync/"):], parsed.query, request_id)
                return
            if path == "/v1/me":
                token = self._extract_bearer_token()
                payload = self.server.auth_service.delete_account(
                    access_token=token,
                    request_id=request_id,
                )
                self._send_json(200, payload, request_id)
                return

            raise ApiError(404, "not_found", "接口不存在")
        except ApiError as err:
            self._send_json(err.status_code, err.to_dict(request_id), request_id, err.retry_after_seconds)
        except Exception:
            logging.getLogger("lingfer.auth").exception("Unhandled DELETE error request_id=%s", request_id)
            self._send_json(
                500,
                {"error": {"code": "internal_error", "message": "账号服务内部错误"}, "request_id": request_id},
                request_id,
            )

    def _handle_sync(self, route: str, query: str, request_id: str) -> None:
        try:
            if not self.server.auth_service.config.enable_learning_sync:
                raise ApiError(404, "not_found", "学习同步暂未开放。")
            if self.command == "GET":
                if self.headers.get("Content-Length", "0") != "0" or "Transfer-Encoding" in self.headers:
                    raise ApiError(400, "invalid_request", "读取请求不接受正文。")
                try:
                    pairs = urllib.parse.parse_qsl(query, keep_blank_values=True,
                                                   strict_parsing=True, max_num_fields=3)
                    data = dict(pairs)
                    if len(data) != len(pairs):
                        raise ValueError()
                    if "limit" in data:
                        if not re.fullmatch(r"[0-9]{1,2}", data["limit"]):
                            raise ValueError()
                        data["limit"] = int(data["limit"])
                except ValueError:
                    raise ApiError(400, "invalid_request", "同步参数无效。") from None
            else:
                if query:
                    raise ApiError(400, "invalid_request", "请使用同步请求正文。")
                if self.headers.get_content_type() != "application/json":
                    raise ApiError(415, "invalid_request", "同步需要 JSON 正文。")
                data = self._read_json_body(max_bytes=256 * 1024 if route == "push" else MAX_JSON_BODY_BYTES)
            response = self.server.learning.request(
                self.command, route, self._extract_bearer_token(), data,
                protocol=self.headers.get("X-Lingfer-Sync", ""),
            )
        except ApiError:
            self.close_connection = True
            raise
        except Exception:
            self.close_connection = True
            # Do not log payloads, exception text, query arguments or credentials.
            logging.getLogger("lingfer.auth").error("sync failed request_id=%s", request_id)
            raise ApiError(503, "sync_unavailable", "学习同步暂时不可用。", 5) from None
        self._send_json(200, response, request_id)

    def _extract_request_id(self) -> str:
        incoming = (self.headers.get("X-Request-Id") or "").strip()
        if re.fullmatch(r"[A-Za-z0-9_.-]{1,64}", incoming):
            return incoming
        return f"req_{uuid.uuid4().hex[:16]}"

    def _extract_bearer_token(self) -> str:
        header = (self.headers.get("Authorization") or "").strip()
        if header.lower().startswith("bearer "):
            return header[7:].strip()
        return ""

    def _resolve_client_ip(self) -> str:
        if self.server.auth_service.config.trust_proxy_headers:
            xff = (self.headers.get("X-Forwarded-For") or "").strip()
            if xff:
                return xff.split(",")[0].strip()
        return self.client_address[0] if self.client_address else "unknown"

    def _read_json_body(
        self, *, allow_empty: bool = False, max_bytes: int = MAX_JSON_BODY_BYTES
    ) -> dict[str, Any]:
        if "Transfer-Encoding" in self.headers or len(self.headers.get_all("Content-Length", [])) > 1:
            self.close_connection = True
            raise ApiError(400, "invalid_request", "请提供确定的正文长度")
        raw_len = (self.headers.get("Content-Length") or "0").strip()
        try:
            content_len = int(raw_len)
        except ValueError as exc:
            self.close_connection = True
            raise ApiError(400, "invalid_request", "无效的请求长度") from exc

        if content_len < 0 or content_len > max_bytes:
            self.close_connection = True
            raise ApiError(413, "payload_too_large", "请求体超出大小限制")

        if content_len == 0:
            if allow_empty:
                return {}
            raise ApiError(400, "empty_body", "请求内容不能为空")

        raw_bytes = self.rfile.read(content_len)
        if len(raw_bytes) != content_len:
            self.close_connection = True
            raise ApiError(400, "invalid_request", "请求内容不完整")
        try:
            decoded = json.loads(raw_bytes.decode("utf-8"))
        except Exception as exc:
            raise ApiError(400, "invalid_json", "请求格式必须为有效 JSON") from exc

        if not isinstance(decoded, dict):
            raise ApiError(400, "invalid_json", "请求顶层必须为 JSON 对象")
        return decoded

    def _send_json(
        self,
        status_code: int,
        payload: dict[str, Any],
        request_id: str,
        retry_after_seconds: Optional[int] = None,
    ) -> None:
        encoded = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        self.send_response(status_code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(encoded)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Request-Id", request_id)
        if retry_after_seconds is not None:
            self.send_header("Retry-After", str(retry_after_seconds))
        self.end_headers()
        self.wfile.write(encoded)


def main() -> int:
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(name)s %(message)s",
        stream=sys.stdout,
    )
    config = AuthConfig.from_env()
    mailer = build_mailer_from_config(config)
    service = AuthService(config=config, mailer=mailer)
    httpd = LingferAuthHTTPServer((config.bind_host, config.bind_port), service)
    logging.getLogger("lingfer.auth").info(
        json.dumps(
            {
                "event": "server_started",
                "bind_host": config.bind_host,
                "bind_port": config.bind_port,
                "mail_driver": config.mail_driver,
                "restricted_test_recipients": len(config.allowed_test_emails),
            }
        )
    )
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
