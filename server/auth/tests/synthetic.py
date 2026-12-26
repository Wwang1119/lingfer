"""Synthetic fixtures shared by local tests and the loopback capacity drill."""
from __future__ import annotations

import secrets
import uuid
from pathlib import Path

from server.auth.config import AuthConfig
from server.auth.mailer import MemoryMailer
from server.auth.service import AuthService
from server.auth.sync_rules import fingerprint


def synthetic_service(folder: Path, *, enabled: bool = True, **kwargs) -> AuthService:
    config = AuthConfig(
        bind_host="127.0.0.1", bind_port=0, db_path=folder / "synthetic.sqlite3",
        challenge_hmac_secret=secrets.token_hex(32), session_hmac_secret=secrets.token_hex(32),
        email_hmac_secret=secrets.token_hex(32), email_seal_secret=secrets.token_hex(32),
        resend_cooldown_seconds=0, mail_driver="console_dev", enable_learning_sync=enabled,
        ip_hourly_send_limit=20000, ip_daily_send_limit=20000,
        global_hourly_send_limit=20000, global_daily_send_limit=20000, ip_verify_15m_limit=20000,
    )
    return AuthService(config, MemoryMailer(), **kwargs)


def login(service: AuthService, number: int = 1):
    address = "reader%d@example.com" % number
    args = dict(raw_email=address, request_id=uuid.uuid4().hex, client_ip="127.0.0.1")
    challenge = service.request_email_challenge(**args)
    message = service._mailer.outbox[-1]
    return service.verify_email_challenge(**args, raw_code=message.code, challenge_id=challenge["challenge_id"])


def lemma(i: int) -> str:
    result = ""
    while True:
        i, ch = divmod(i, 26)
        result = chr(97 + ch) + result
        if not i:
            return "word" + result


def operation(kind, key, payload, base=0, action="put"):
    return {"kind": kind, "key": key, "base": base, "action": action,
            "op_id": uuid.uuid4().hex, "payload": payload}


def word(name="bank", base=0, action="put", *, days=None, answer=False):
    review = {"rule": 1, "due": 1800200000, "last": 1800000000 if answer else None,
              "ease": 2.5, "interval": 2 if answer else 0, "repetitions": int(answer),
              "outcome": "remembered" if answer else "none",
              "day": "2027-01-15" if answer else None, "offset": 480}
    return operation("word", "en:" + name,
                     {"surface": name, "state": "learning", "origin": "manual",
                      "days": days or [], "lapses": 0, "review": review}, base, action)


def example(name="bank", paragraph=12, origin="user", sentence=None, base=0):
    key = "en:" + name
    source = "file:" + "a" * 64
    sentence = sentence or ("A reader marked the word %s in a sample passage while going through "
                            "a second chapter on a different device during an offline review of the same book." % name)
    return operation("example", key + "@" + fingerprint([key, source, paragraph, sentence]),
                     {"word": key, "surface": name, "source": source, "paragraph": paragraph,
                      "sentence": sentence, "origin": origin, "sense": "这是一条仅供本地测试使用的模拟句中释义。"}, base)


def position(number=0, paragraph=45, base=0):
    return operation("position", "file:" + ("%064x" % number),
                     {"parser": 1, "section": 1, "paragraph": paragraph, "offset": 3,
                      "anchor": fingerprint([number, paragraph]), "page": None, "fraction": None}, base)
