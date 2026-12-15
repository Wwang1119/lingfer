from __future__ import annotations

import base64
import hashlib
import hmac
import re
import secrets
from typing import Optional

_EMAIL_RE = re.compile(
    r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?"
    r"(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$"
)


def normalize_and_validate_email(raw: str) -> Optional[str]:
    if not isinstance(raw, str):
        return None
    cleaned = raw.strip().lower()
    if len(cleaned) < 5 or len(cleaned) > 254:
        return None
    if ".." in cleaned:
        return None
    local, sep, domain = cleaned.partition("@")
    if not sep or not local or not domain or len(local) > 64:
        return None
    if not _EMAIL_RE.match(cleaned):
        return None
    return cleaned


def mask_email(normalized_email: str) -> str:
    local, sep, domain = normalized_email.partition("@")
    if not sep:
        return "***"
    if len(local) <= 1:
        masked_local = f"{local}***"
    elif len(local) == 2:
        masked_local = f"{local[0]}***"
    else:
        masked_local = f"{local[0]}***{local[-1]}"
    return f"{masked_local}@{domain}"


def generate_six_digit_code() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


def generate_session_token(prefix: str) -> str:
    return f"{prefix}_{secrets.token_urlsafe(32)}"


def hmac_sha256_hex(secret: str, payload: str) -> str:
    return hmac.new(
        secret.encode("utf-8"),
        payload.encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()


def compute_challenge_digest(
    secret: str,
    challenge_id: str,
    email_hmac: str,
    code: str,
) -> str:
    return hmac_sha256_hex(secret, f"v1:{challenge_id}:{email_hmac}:{code}")


def constant_time_equals(a: str, b: str) -> bool:
    return hmac.compare_digest(a.encode("utf-8"), b.encode("utf-8"))


def seal_value(secret: str, plaintext: str) -> str:
    """Authenticated stream cipher + HMAC-SHA256 using pure Python stdlib so raw email is never stored in cleartext."""
    nonce = secrets.token_bytes(16)
    pt_bytes = plaintext.encode("utf-8")
    enc_key = hashlib.sha256(secret.encode("utf-8") + b":enc").digest()
    mac_key = hashlib.sha256(secret.encode("utf-8") + b":mac").digest()

    keystream = bytearray()
    counter = 0
    while len(keystream) < len(pt_bytes):
        block = hmac.new(
            enc_key,
            nonce + counter.to_bytes(4, "big"),
            hashlib.sha256,
        ).digest()
        keystream.extend(block)
        counter += 1

    ct = bytes(b ^ k for b, k in zip(pt_bytes, keystream))
    tag = hmac.new(mac_key, nonce + ct, hashlib.sha256).digest()
    return base64.urlsafe_b64encode(nonce + tag + ct).decode("ascii")


def unseal_value(secret: str, token: str) -> str:
    raw = base64.urlsafe_b64decode(token.encode("ascii"))
    if len(raw) < 48:
        raise ValueError("Invalid sealed payload")
    nonce, tag, ct = raw[:16], raw[16:48], raw[48:]
    enc_key = hashlib.sha256(secret.encode("utf-8") + b":enc").digest()
    mac_key = hashlib.sha256(secret.encode("utf-8") + b":mac").digest()
    expected_tag = hmac.new(mac_key, nonce + ct, hashlib.sha256).digest()
    if not hmac.compare_digest(tag, expected_tag):
        raise ValueError("Sealed payload authentication failed")

    keystream = bytearray()
    counter = 0
    while len(keystream) < len(ct):
        block = hmac.new(
            enc_key,
            nonce + counter.to_bytes(4, "big"),
            hashlib.sha256,
        ).digest()
        keystream.extend(block)
        counter += 1

    pt = bytes(b ^ k for b, k in zip(ct, keystream))
    return pt.decode("utf-8")
