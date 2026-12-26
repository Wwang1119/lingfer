"""Allowlisted wire format for the opt-in pilot. Never accept arbitrary app rows."""
from __future__ import annotations

import datetime as dt
import hashlib
import json
import math
import re
from typing import Any

from .service import ApiError

PROTOCOL = 1
MAX_BATCH = 32
MAX_PAGE = 64
WORD = re.compile(r"en:[a-z]+(?:['-][a-z]+)*")
EXAMPLE = re.compile(r"(en:[a-z]+(?:['-][a-z]+)*)@([0-9a-f]{64})")
POSITION = re.compile(r"(?:catalog:[a-z0-9-]{1,60}:|file:)[0-9a-f]{64}")
ID = re.compile(r"[a-zA-Z0-9_-]{12,80}")
HASH = re.compile(r"[0-9a-f]{64}")
MAX_TIME = 253402300799


def reject() -> None:
    raise ApiError(422, "invalid_sync_object", "同步内容不完整或超出范围，请检查版本和数据。")


def fields(row: object, *keys: str) -> None:
    if not isinstance(row, dict) or set(row) != set(keys):
        reject()


def text(value: Any, limit: int, *, blank: bool = False) -> str:
    if (not isinstance(value, str) or len(value) > limit or (not blank and not value.strip())
            or any(ord(c) < 32 and c not in "\n\r\t" or 0xd800 <= ord(c) <= 0xdfff for c in value)):
        reject()
    return value


def integer(value: Any, hi: int = 2**53 - 1, lo: int = 0) -> int:
    if type(value) is not int or not lo <= value <= hi:
        reject()
    return value


def real(value: Any, low: float, high: float) -> None:
    if type(value) not in (int, float) or not low <= value <= high or not math.isfinite(value):
        reject()


def day(value: str) -> None:
    try:
        if dt.date.fromisoformat(value).isoformat() != value:
            reject()
    except (ValueError, TypeError):
        reject()


def canonical(value: Any) -> str:
    return json.dumps(value, separators=(",", ":"), ensure_ascii=False, sort_keys=True, allow_nan=False)


def fingerprint(value: Any) -> str:
    return hashlib.sha256(canonical(value).encode()).hexdigest()


def _word(row: dict, action: str) -> None:
    fields(row, "surface", "state", "origin", "days", "lapses", "review")
    if not re.fullmatch(r"[a-zA-Z]+(?:['’-][a-zA-Z]+)*", text(row["surface"], 96)):
        reject()
    if row["state"] not in ("learning", "mastered", "known"):
        reject()
    if row["origin"] not in ("manual", "algorithm", "unknown"):
        reject()
    if action == "manual" and row["origin"] != "manual":
        reject()
    integer(row["lapses"], 1000000)
    days = row["days"]
    if not isinstance(days, list) or len(days) > 31:
        reject()
    for entry in days:
        day(entry)
    if days != sorted(set(days)):
        reject()
    review = row["review"]
    if row["state"] == "known" and review is not None:
        reject()
    if action == "review" and review is None:
        reject()
    if review is not None:
        fields(review, "rule", "due", "last", "ease", "interval", "repetitions", "outcome", "day", "offset")
        integer(review["rule"], 1, 1)
        integer(review["due"], MAX_TIME)
        integer(review["interval"], 365000)
        integer(review["repetitions"], 1000000)
        real(review["ease"], 1, 10)
        integer(review["offset"], 840, -840)
        if review["outcome"] not in ("none", "remembered", "forgot"):
            reject()
        if review["last"] is not None:
            integer(review["last"], MAX_TIME)
            day(review["day"])
        elif review["day"] is not None or action == "review":
            reject()


def _example(key: str, row: dict) -> None:
    fields(row, "word", "surface", "sentence", "sense", "origin", "source", "paragraph")
    match = EXAMPLE.fullmatch(key)
    if not match or match[1] != row["word"]:
        reject()
    text(row["surface"], 96)
    text(row["sentence"], 2048)
    text(row["sense"], 512, blank=True)
    if row["origin"] not in ("none", "user", "ai", "dictionary"):
        reject()
    if row["source"] is not None and not POSITION.fullmatch(text(row["source"], 140)):
        reject()
    if row["paragraph"] is not None:
        integer(row["paragraph"], 100000000)
    anchor = [row["word"], row["source"], row["paragraph"], row["sentence"]]
    if match[2] != fingerprint(anchor):
        reject()


def _position(row: dict) -> None:
    fields(row, "parser", "section", "paragraph", "offset", "anchor", "page", "fraction")
    integer(row["parser"], 1, 1)
    integer(row["section"], 1000000)
    integer(row["paragraph"], 100000000)
    integer(row["offset"], 10000000)
    if not HASH.fullmatch(text(row["anchor"], 64)):
        reject()
    if row["page"] is None:
        if row["fraction"] is not None:
            reject()
    else:
        integer(row["page"], 1000000)
        real(row["fraction"], 0, 1)


def validate_operation(op: dict) -> None:
    fields(op, "op_id", "kind", "key", "base", "action", "payload")
    if not ID.fullmatch(text(op["op_id"], 80)):
        reject()
    integer(op["base"])
    kind = text(op["kind"], 8)
    key = text(op["key"], 164)
    action, row = op["action"], op["payload"]
    pattern = {"word": WORD, "example": EXAMPLE, "position": POSITION}.get(kind)
    if not pattern or not pattern.fullmatch(key) or (kind == "word" and len(key) > 99):
        reject()
    if action == "delete":
        if row is not None:
            reject()
        return
    if action not in ("put", "resolve") and (kind != "word" or action not in ("manual", "review", "observe", "reset")):
        reject()
    if kind == "word":
        _word(row, action)
        if action == "reset" and (row["days"] or row["lapses"]):
            reject()
    elif kind == "example":
        _example(key, row)
    else:
        _position(row)


def changes_allowed(kind: str, grant) -> bool:
    return (kind == "word" or kind == "example" and bool(grant["allow_examples"])
            or kind == "position" and bool(grant["allow_positions"]))


def merge(op: dict, current: dict | None) -> tuple[str, dict | None]:
    """Compare server revisions. Device wall clocks never choose the winning snapshot."""
    incoming, action, kind = op["payload"], op["action"], op["kind"]
    revision = current["revision"] if current else 0
    body = current["payload"] if current else None
    if op["base"] > revision:
        return "conflict", body
    if action == "review" and op["base"] < revision:
        return "conflict", body
    if current and incoming == body:
        return "unchanged", body
    if current and body is None and action not in ("resolve", "delete"):
        return "conflict", None
    if not current and action in ("review", "observe"):
        return "conflict", None
    if kind == "word" and incoming and body:
        if action == "reset":
            if op["base"] != revision:
                return "conflict", body
            reset = dict(body, days=[], lapses=0)
            return ("unchanged" if reset == body else "applied"), reset
        if current["last_action"] == "reset" and op["base"] < revision:
            return "conflict", body
        days = sorted(set(incoming["days"]) | set(body["days"]))[-31:]
        if action == "observe":
            observed = dict(body, days=days)
            return ("unchanged" if observed == body else "applied"), observed
        # A standalone "I know this word" from an offline device is not
        # consent to remove a saved card and its examples on another device.
        # An explicit card removal is a put against the exact base revision.
        if action == "manual" and incoming["state"] == "known" and body["state"] != "known":
            incoming = dict(incoming, state="mastered", review=body["review"])
        incoming = dict(incoming, days=days)
        if (action == "manual" and op["base"] < revision
                and (current["last_action"] == "review" or body["origin"] == "algorithm")):
            return "applied", incoming
    if kind == "example" and incoming and body:
        if body["origin"] == "user" and incoming["origin"] != "user" and action != "resolve":
            return "conflict", body
        if incoming["origin"] == "user" and body["origin"] != "user":
            return "applied", incoming
    if op["base"] != revision:
        return "conflict", body
    return "applied", incoming
