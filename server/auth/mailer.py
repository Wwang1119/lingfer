from __future__ import annotations

import base64
import datetime as dt
import hashlib
import hmac
import json
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from dataclasses import dataclass
from typing import Callable, Optional, Protocol

from .config import AuthConfig

IMDS_BASE_URL = "http://100.100.100.200/latest"


class MailDeliveryError(Exception):
    def __init__(
        self,
        message: str,
        *,
        error_type: str = "upstream_error",
        status_code: int = 0,
        provider_request_id: str = "",
        provider_code: str = "",
    ) -> None:
        super().__init__(message)
        self.error_type = error_type
        self.status_code = status_code
        self.provider_request_id = provider_request_id
        self.provider_code = provider_code


@dataclass(frozen=True)
class MailSendReceipt:
    provider_request_id: str
    env_id: str = ""


@dataclass(frozen=True)
class AliyunCredentials:
    access_key_id: str
    access_key_secret: str
    security_token: str = ""
    expires_at: Optional[int] = None


class Mailer(Protocol):
    def send_verification_code(
        self,
        *,
        to_email: str,
        code: str,
        ttl_minutes: int,
    ) -> MailSendReceipt: ...


class CredentialProvider(Protocol):
    def get_credentials(self) -> AliyunCredentials: ...


class StaticCredentialProvider:
    def __init__(
        self,
        access_key_id: str,
        access_key_secret: str,
        security_token: str = "",
    ) -> None:
        self._creds = AliyunCredentials(
            access_key_id=access_key_id,
            access_key_secret=access_key_secret,
            security_token=security_token,
        )

    def get_credentials(self) -> AliyunCredentials:
        if not self._creds.access_key_id or not self._creds.access_key_secret:
            raise MailDeliveryError(
                "Missing Aliyun credentials",
                error_type="credentials_missing",
            )
        return self._creds


class EcsRamRoleCredentialProvider:
    """Fetches and caches short-term STS credentials from Aliyun ECS IMDSv2 (`100.100.100.200`)."""

    def __init__(
        self,
        role_name: str = "auto",
        *,
        imds_base_url: str = IMDS_BASE_URL,
        urlopen_fn: Callable[..., object] = urllib.request.urlopen,
        clock: Callable[[], float] = time.time,
    ) -> None:
        self._configured_role = role_name.strip() or "auto"
        self._imds_base_url = imds_base_url.rstrip("/")
        self._urlopen = urlopen_fn
        self._clock = clock
        self._lock = threading.Lock()
        self._cached: Optional[AliyunCredentials] = None
        self._resolved_role: Optional[str] = None

    def get_credentials(self) -> AliyunCredentials:
        now = int(self._clock())
        with self._lock:
            if (
                self._cached is not None
                and self._cached.expires_at is not None
                and now + 300 < self._cached.expires_at
            ):
                return self._cached

            token = self._fetch_imds_v2_token()
            headers = {"X-aliyun-ecs-metadata-token": token} if token else {}

            role_name = self._resolved_role
            if not role_name:
                if self._configured_role != "auto":
                    role_name = self._configured_role
                else:
                    listing = self._http_text(
                        f"{self._imds_base_url}/meta-data/ram/security-credentials/",
                        method="GET",
                        headers=headers,
                    ).strip()
                    first_line = next(
                        (line.strip() for line in listing.splitlines() if line.strip()),
                        "",
                    )
                    if not first_line:
                        raise MailDeliveryError(
                            "No ECS instance RAM role attached",
                            error_type="ram_role_missing",
                        )
                    role_name = first_line
                self._resolved_role = role_name

            raw_json = self._http_text(
                f"{self._imds_base_url}/meta-data/ram/security-credentials/{urllib.parse.quote(role_name)}",
                method="GET",
                headers=headers,
            )
            try:
                payload = json.loads(raw_json)
            except json.JSONDecodeError as exc:
                raise MailDeliveryError(
                    "Invalid JSON from ECS RAM role metadata",
                    error_type="ram_role_parse_error",
                ) from exc

            if payload.get("Code") != "Success":
                raise MailDeliveryError(
                    f"ECS RAM role credential fetch returned {payload.get('Code')}",
                    error_type="ram_role_code_error",
                )

            ak = str(payload.get("AccessKeyId", "")).strip()
            sk = str(payload.get("AccessKeySecret", "")).strip()
            sts = str(payload.get("SecurityToken", "")).strip()
            exp_str = str(payload.get("Expiration", "")).strip()
            if not ak or not sk or not sts:
                raise MailDeliveryError(
                    "Incomplete STS credentials from ECS RAM role",
                    error_type="ram_role_incomplete",
                )

            expires_at = _parse_iso_utc_epoch(exp_str) or (now + 900)
            self._cached = AliyunCredentials(
                access_key_id=ak,
                access_key_secret=sk,
                security_token=sts,
                expires_at=expires_at,
            )
            return self._cached

    def _fetch_imds_v2_token(self) -> str:
        req = urllib.request.Request(
            f"{self._imds_base_url}/api/token",
            method="PUT",
            headers={"X-aliyun-ecs-metadata-token-ttl-seconds": "21600"},
        )
        try:
            with self._urlopen(req, timeout=2.0) as resp:
                return resp.read().decode("utf-8").strip()
        except urllib.error.HTTPError as err:
            if err.code in (404, 405):
                return ""
            raise MailDeliveryError(
                f"ECS IMDSv2 token HTTP {err.code}",
                error_type="imds_token_http_error",
                status_code=err.code,
            ) from err
        except Exception as exc:
            raise MailDeliveryError(
                "ECS IMDS unreachable",
                error_type="imds_unreachable",
            ) from exc

    def _http_text(self, url: str, *, method: str, headers: dict[str, str]) -> str:
        req = urllib.request.Request(url, method=method, headers=headers)
        try:
            with self._urlopen(req, timeout=2.5) as resp:
                return resp.read().decode("utf-8")
        except urllib.error.HTTPError as err:
            raise MailDeliveryError(
                f"ECS metadata HTTP {err.code}",
                error_type="imds_http_error",
                status_code=err.code,
            ) from err
        except Exception as exc:
            raise MailDeliveryError(
                "ECS metadata request failed",
                error_type="imds_request_failed",
            ) from exc


def percent_encode_rpc(value: str) -> str:
    return (
        urllib.parse.quote(str(value), safe="-_.~")
        .replace("+", "%20")
        .replace("*", "%2A")
        .replace("%7E", "~")
    )


def sign_aliyun_rpc_params(
    params: dict[str, str],
    access_key_secret: str,
    http_method: str = "POST",
) -> str:
    sorted_items = sorted((k, v) for k, v in params.items() if k != "Signature")
    canonicalized = "&".join(
        f"{percent_encode_rpc(k)}={percent_encode_rpc(v)}" for k, v in sorted_items
    )
    string_to_sign = (
        f"{http_method.upper()}&{percent_encode_rpc('/')}&{percent_encode_rpc(canonicalized)}"
    )
    digest = hmac.new(
        f"{access_key_secret}&".encode("utf-8"),
        string_to_sign.encode("utf-8"),
        hashlib.sha1,
    ).digest()
    return base64.b64encode(digest).decode("ascii")


def build_verification_email_bodies(code: str, ttl_minutes: int) -> tuple[str, str, str]:
    subject = f"【语渡】登录验证码 {code}"
    text_body = (
        f"你好，\n\n"
        f"你的语渡（Lingfer）邮箱登录验证码为：{code}\n\n"
        f"该验证码将在 {ttl_minutes} 分钟后失效，请勿向他人透露。\n"
        f"如非本人操作，请直接忽略此邮件。\n\n"
        f"— 语渡 Lingfer"
    )
    html_body = (
        '<!DOCTYPE html><html lang="zh-CN"><body style="margin:0;padding:28px 16px;'
        'background-color:#FBFAF7;font-family:-apple-system,BlinkMacSystemFont,\'PingFang SC\','
        '\'Hiragino Sans GB\',sans-serif;color:#1C1C1E;">'
        '<div style="max-width:460px;margin:0 auto;background:#FFFFFF;border:1px solid #E5E2DC;'
        'border-radius:16px;padding:28px 24px;">'
        '<div style="font-size:15px;font-weight:600;color:#162841;letter-spacing:0.02em;">语渡 Lingfer</div>'
        '<h1 style="margin:14px 0 8px;font-size:20px;font-weight:600;color:#1C1C1E;">邮箱登录验证</h1>'
        '<p style="margin:0 0 20px;font-size:14px;line-height:1.6;color:#6E6E73;">'
        '请在语渡 App 中输入以下 6 位验证码完成登录：'
        '</p>'
        '<div style="text-align:center;background:#FBFAF7;border:1px solid #E5E2DC;'
        'border-radius:12px;padding:18px 12px;margin:0 0 20px;">'
        f'<span style="font-size:30px;font-weight:700;letter-spacing:8px;color:#162841;'
        f'font-family:ui-monospace,SFMono-Regular,Menlo,monospace;">{code}</span>'
        '</div>'
        f'<p style="margin:0;font-size:13px;line-height:1.6;color:#6E6E73;">'
        f'验证码有效期为 {ttl_minutes} 分钟，仅限单次使用。如非本人发起，请忽略本邮件。'
        '</p>'
        '</div></body></html>'
    )
    return subject, text_body, html_body


class AliyunDirectMailAdapter:
    """Calls Aliyun DirectMail `SingleSendMail` (2015-11-23) over HTTPS (`dm.aliyuncs.com`)."""

    def __init__(
        self,
        *,
        credential_provider: CredentialProvider,
        account_name: str,
        endpoint: str = "https://dm.aliyuncs.com/",
        from_alias: str = "语渡",
        reply_to_address: bool = False,
        tag_name: str = "",
        urlopen_fn: Callable[..., object] = urllib.request.urlopen,
        clock: Callable[[], float] = time.time,
    ) -> None:
        self._credential_provider = credential_provider
        self._endpoint = endpoint or "https://dm.aliyuncs.com/"
        self._account_name = account_name
        self._from_alias = from_alias
        self._reply_to_address = reply_to_address
        self._tag_name = tag_name
        self._urlopen = urlopen_fn
        self._clock = clock

    def send_verification_code(
        self,
        *,
        to_email: str,
        code: str,
        ttl_minutes: int,
    ) -> MailSendReceipt:
        creds = self._credential_provider.get_credentials()
        subject, text_body, html_body = build_verification_email_bodies(code, ttl_minutes)
        timestamp = dt.datetime.fromtimestamp(self._clock(), tz=dt.timezone.utc).strftime(
            "%Y-%m-%dT%H:%M:%SZ"
        )

        params: dict[str, str] = {
            "Action": "SingleSendMail",
            "Format": "JSON",
            "Version": "2015-11-23",
            "AccessKeyId": creds.access_key_id,
            "SignatureMethod": "HMAC-SHA1",
            "Timestamp": timestamp,
            "SignatureVersion": "1.0",
            "SignatureNonce": uuid.uuid4().hex,
            "AccountName": self._account_name,
            "AddressType": "1",
            "ReplyToAddress": "true" if self._reply_to_address else "false",
            "ToAddress": to_email,
            "Subject": subject,
            "HtmlBody": html_body,
            "TextBody": text_body,
        }
        if self._from_alias:
            params["FromAlias"] = self._from_alias
        if self._tag_name:
            params["TagName"] = self._tag_name
        if creds.security_token:
            params["SecurityToken"] = creds.security_token

        params["Signature"] = sign_aliyun_rpc_params(
            params,
            creds.access_key_secret,
            http_method="POST",
        )
        encoded_body = "&".join(
            f"{percent_encode_rpc(k)}={percent_encode_rpc(v)}"
            for k, v in params.items()
        ).encode("utf-8")

        req = urllib.request.Request(
            self._endpoint,
            data=encoded_body,
            method="POST",
            headers={
                "Content-Type": "application/x-www-form-urlencoded; charset=utf-8",
                "Accept": "application/json",
                "User-Agent": "lingfer-auth/1.0",
            },
        )
        try:
            with self._urlopen(req, timeout=10.0) as resp:
                raw = resp.read().decode("utf-8", errors="replace")
                data = json.loads(raw) if raw else {}
                return MailSendReceipt(
                    provider_request_id=str(data.get("RequestId", "")),
                    env_id=str(data.get("EnvId", "")),
                )
        except urllib.error.HTTPError as err:
            err_body = ""
            try:
                err_body = err.read().decode("utf-8", errors="replace")
            except Exception:
                pass
            parsed = _safe_json_dict(err_body)
            raise MailDeliveryError(
                "DirectMail HTTP error",
                error_type="directmail_http_error",
                status_code=err.code,
                provider_request_id=str(parsed.get("RequestId", "")),
                provider_code=str(parsed.get("Code", "")),
            ) from err
        except MailDeliveryError:
            raise
        except Exception as exc:
            raise MailDeliveryError(
                "DirectMail transport failure",
                error_type="directmail_transport_error",
            ) from exc


@dataclass(frozen=True)
class RecordedMail:
    to_email: str
    code: str
    ttl_minutes: int
    provider_request_id: str


class MemoryMailer:
    """In-memory test/dev mailer that never sends external traffic."""

    def __init__(self) -> None:
        self.outbox: list[RecordedMail] = []
        self.next_error: Optional[MailDeliveryError] = None

    def send_verification_code(
        self,
        *,
        to_email: str,
        code: str,
        ttl_minutes: int,
    ) -> MailSendReceipt:
        if self.next_error is not None:
            err = self.next_error
            self.next_error = None
            raise err
        req_id = f"DRYRUN-{uuid.uuid4().hex[:12].upper()}"
        self.outbox.append(
            RecordedMail(
                to_email=to_email,
                code=code,
                ttl_minutes=ttl_minutes,
                provider_request_id=req_id,
            )
        )
        return MailSendReceipt(provider_request_id=req_id, env_id="dryrun")


def build_mailer_from_config(config: AuthConfig) -> Mailer:
    if config.mail_driver in ("memory", "console_dev", "dryrun"):
        return MemoryMailer()
    if not config.directmail_account_name:
        raise ValueError("DIRECTMAIL_ACCOUNT_NAME must be configured for DirectMail")
    if config.aliyun_access_key_id and config.aliyun_access_key_secret:
        cred_provider: CredentialProvider = StaticCredentialProvider(
            access_key_id=config.aliyun_access_key_id,
            access_key_secret=config.aliyun_access_key_secret,
            security_token=config.aliyun_security_token,
        )
    else:
        cred_provider = EcsRamRoleCredentialProvider(role_name=config.aliyun_ecs_ram_role)
    return AliyunDirectMailAdapter(
        credential_provider=cred_provider,
        endpoint=config.directmail_endpoint,
        account_name=config.directmail_account_name,
        from_alias=config.directmail_from_alias,
        reply_to_address=config.directmail_reply_to_address,
        tag_name=config.directmail_tag_name,
    )


def _parse_iso_utc_epoch(raw: str) -> Optional[int]:
    if not raw:
        return None
    try:
        normalized = raw.replace("Z", "+00:00")
        return int(dt.datetime.fromisoformat(normalized).timestamp())
    except ValueError:
        return None


def _safe_json_dict(raw: str) -> dict[str, object]:
    try:
        parsed = json.loads(raw)
        return parsed if isinstance(parsed, dict) else {}
    except Exception:
        return {}
