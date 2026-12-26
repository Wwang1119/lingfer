"""Account-scoped, versioned, opt-in learning sync. No model, mail or file storage."""
from __future__ import annotations

import json
import sqlite3
import time
import uuid
from contextlib import closing
from typing import Any

from .db import immediate_transaction, open_connection
from .erasures import record_erasure
from .service import ApiError, AuthService
from .sync_rules import (
    MAX_BATCH, MAX_PAGE, PROTOCOL, canonical, changes_allowed, fields, fingerprint,
    integer, merge, reject, text, validate_operation,
)


def _snapshot(row) -> dict[str, Any] | None:
    if row is None:
        return None
    return {"kind": row["kind"], "key": row["object_key"], "revision": row["revision"],
            "sequence": row["sequence"], "last_action": row["last_action"],
            "payload": json.loads(row["payload"]) if row["payload"] is not None else None}


def _current(conn, owner, kind, key):
    return _snapshot(conn.execute("""
        SELECT kind, object_key, revision, sequence, last_action, payload
        FROM sync_objects WHERE user_id=? AND kind=? AND object_key=?
        """, (owner, kind, key)).fetchone())


def _reset_required():
    raise ApiError(409, "generation_changed", "云端副本已变更。请先导出本机待同步记录，再重新确认合并。")


def _grant(conn, owner, session):
    row = conn.execute("SELECT * FROM sync_grants WHERE user_id=? AND session_id=?",
                       (owner, session)).fetchone()
    if row is None:
        raise ApiError(403, "sync_disabled", "此会话尚未开启学习同步。")
    return row


def _write(conn, owner: str, kind: str, key: str, action: str, payload: dict | None,
           revision: int, sequence: int, now: int):
    conn.execute("""
        INSERT INTO sync_objects (user_id, kind, object_key, revision, sequence, last_action, payload, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT (user_id, kind, object_key) DO UPDATE SET
        revision=excluded.revision, sequence=excluded.sequence, payload=excluded.payload,
        last_action=excluded.last_action, updated_at=excluded.updated_at
        """, (owner, kind, key, revision, sequence, action,
              canonical(payload) if payload is not None else None, now))


def _cascade_examples(conn, owner, key, sequence, now):
    children = conn.execute("""
        SELECT object_key, revision FROM sync_objects WHERE user_id=? AND kind='example'
        AND object_key>=? AND object_key<? AND payload IS NOT NULL
        """, (owner, key + "@", key + "A")).fetchall()
    for child in children:
        sequence += 1
        _write(conn, owner, "example", child["object_key"], "delete", None,
               child["revision"] + 1, sequence, now)
    return sequence


class LearningSync:
    def __init__(self, auth: AuthService):
        self.auth = auth

    def request(self, method: str, route: str, token: str, data: dict, protocol: str = "1") -> dict:
        if not self.auth.config.enable_learning_sync:
            raise ApiError(404, "not_found", "学习同步暂未开放。")
        if protocol != str(PROTOCOL):
            raise ApiError(426, "upgrade_required", "请升级语渡后再进行学习同步。")
        read = (method, route) in (("GET", "status"), ("GET", "pull"))
        writes = (("POST", "enable"), ("POST", "disable"), ("POST", "push"), ("DELETE", "cloud"))
        if not read and (method, route) not in writes:
            raise ApiError(404, "not_found", "同步接口不存在。")
        if route == "push":
            fields(data, "generation", "operations")
            ops = data["operations"]
            if not isinstance(ops, list) or not 1 <= len(ops) <= MAX_BATCH:
                reject()
            for op in ops:
                validate_operation(op)
            if data["generation"] is not None:
                text(data["generation"], 32)
            if len(canonical(data).encode()) > 256 * 1024:
                raise ApiError(413, "payload_too_large", "请分批上传。")
        try:
            with closing(open_connection(self.auth.config.db_path)) as conn:
                started = time.perf_counter()
                if read:
                    conn.execute("BEGIN")
                    try:
                        result = self._handle(conn, route, token, data)
                    finally:
                        conn.rollback()
                else:
                    with immediate_transaction(conn):
                        waited = time.perf_counter() - started
                        result = self._handle(conn, route, token, data)
                    if self.lock_observer is not None:
                        self.lock_observer(waited)
                return result
        except sqlite3.OperationalError as err:
            if getattr(err, "sqlite_errorcode", None) == getattr(sqlite3, "SQLITE_FULL", 13):
                raise ApiError(507, "storage_full", "云端容量不足，请保留本机数据。") from err
            raise ApiError(503, "sync_unavailable", "学习同步繁忙，请稍后重试。", 5) from err

    # Optional in-process benchmark hook, no account or payload information.
    lock_observer = None

    def _handle(self, conn, route, token, data):
        user, session = self.auth.require_session(conn, token)
        owner, sid, now = user["id"], session["id"], self.auth.current_time()
        space = conn.execute("SELECT * FROM sync_spaces WHERE user_id=?", (owner,)).fetchone()
        generation = space["generation"] if space else None
        bound = space["sequence"] if space else 0
        if not isinstance(data, dict):
            reject()
        result = {"protocol": PROTOCOL, "user_id": owner, "generation": generation}

        if route == "status":
            fields(data)
            grant = conn.execute("SELECT * FROM sync_grants WHERE user_id=? AND session_id=?", (owner, sid)).fetchone()
            return dict(result, enabled=grant is not None,
                        examples=bool(grant and grant["allow_examples"]),
                        positions=bool(grant and grant["allow_positions"]))
        if route == "enable":
            fields(data, "generation", "examples", "positions")
            if data["generation"] != generation:
                _reset_required()
            if type(data["examples"]) is not bool or type(data["positions"]) is not bool:
                reject()
            if not space:
                generation = uuid.uuid4().hex
                conn.execute("INSERT INTO sync_spaces(user_id, generation, created_at) VALUES (?,?,?)",
                             (owner, generation, now))
            conn.execute("""
                INSERT INTO sync_grants(session_id, user_id, allow_examples, allow_positions, updated_at)
                VALUES(?, ?, ?, ?, ?) ON CONFLICT(session_id) DO UPDATE SET
                allow_examples=excluded.allow_examples, allow_positions=excluded.allow_positions,
                updated_at=excluded.updated_at
                """, (sid, owner, data["examples"], data["positions"], now))
            return dict(result, generation=generation, enabled=True,
                        examples=data["examples"], positions=data["positions"])
        if route == "disable":
            fields(data)
            conn.execute("DELETE FROM sync_grants WHERE user_id=? AND session_id=?", (owner, sid))
            return dict(result, enabled=False)

        if not generation or data.get("generation") != generation:
            _reset_required()
        if route == "cloud":
            fields(data, "generation", "confirm")
            if data["confirm"] is not True:
                reject()
            # Write the independent restore fence before the primary commit.
            new_generation = uuid.uuid4().hex
            record_erasure(conn, self.auth.config.db_path, owner, new_generation, now)
            conn.execute("DELETE FROM sync_spaces WHERE user_id=?", (owner,))
            conn.execute("INSERT INTO sync_spaces(user_id, generation, created_at) VALUES (?,?,?)",
                         (owner, new_generation, now))
            return dict(result, deleted=True, generation=new_generation, enabled=False)
        grant = _grant(conn, owner, sid)
        if route == "pull":
            return self._pull(conn, owner, data, grant, bound, result)
        return self._push(conn, owner, data, grant, bound, now, result)

    @staticmethod
    def _pull(conn, owner, data, grant, bound, result):
        if set(data) - {"generation", "cursor", "limit"}:
            reject()
        limit = integer(data.get("limit", MAX_PAGE), MAX_PAGE, 1)
        cursor = text(data.get("cursor", ""), 64, blank=True)
        after = 0
        if cursor:
            generation, dot, number = cursor.partition(".")
            if (not dot or generation != result["generation"] or not number.isascii()
                    or not number.isdigit() or int(number) > bound):
                _reset_required()
            after = int(number)

        rows = conn.execute("""
            SELECT * FROM sync_objects WHERE user_id=? AND sequence>?
            AND (kind='word' OR (kind='example' AND ?) OR (kind='position' AND ?))
            ORDER BY sequence LIMIT ?
            """, (owner, after, grant["allow_examples"], grant["allow_positions"], limit + 1))
        changes, total = [], 0
        more = False
        for row in rows:
            entry = _snapshot(row)
            total += len(canonical(entry).encode())
            if len(changes) == limit or total > 384 * 1024:
                more = True
                break
            changes.append(entry)
        position = changes[-1]["sequence"] if more else bound
        return dict(result, cursor=f"{result['generation']}.{position}", changes=changes, more=more)

    @staticmethod
    def _push(conn, owner, data, grant, sequence, now, result):
        outcomes = []
        for op in data["operations"]:
            kind, key, op_id = op["kind"], op["key"], op["op_id"]
            if not changes_allowed(kind, grant):
                raise ApiError(403, "scope_disabled", "当前会话未授权同步这些内容。")
            digest = fingerprint(op)
            seen = conn.execute("SELECT * FROM sync_receipts WHERE user_id=? AND op_id=?",
                                (owner, op_id)).fetchone()
            if seen:
                if seen["digest"] != digest:
                    raise ApiError(409, "operation_reused", "同步操作编号重复且内容不同。")
                outcomes.append({"op_id": op_id, "status": seen["outcome"], "replayed": True,
                                 "revision": seen["revision"], "sequence": seen["sequence"]})
                if seen["outcome"] == "conflict":
                    outcomes[-1]["current"] = _current(conn, owner, kind, key)
                continue
            current = _current(conn, owner, kind, key)
            revision = current["revision"] if current else 0
            latest = current["sequence"] if current else 0
            status, payload = merge(op, current)
            if kind == "example" and payload and status == "applied":
                parent = _current(conn, owner, "word", payload["word"])
                if not parent or not parent["payload"] or parent["payload"]["state"] == "known":
                    status = "conflict"
            if status == "applied":
                revision += 1
                sequence += 1
                latest = sequence
                action = op["action"]
                if action == "observe" and current:
                    action = current["last_action"]
                _write(conn, owner, kind, key, action, payload, revision, latest, now)
                # "known" is a standalone reading preference. Only a saved
                # learning or mastered card owns examples and a review plan.
                if kind == "word" and (payload is None or (
                        payload["state"] == "known" and current
                        and current["payload"] and current["payload"]["state"] != "known")):
                    sequence = _cascade_examples(conn, owner, key, sequence, now)
            conn.execute("""
                INSERT INTO sync_receipts(user_id, op_id, digest, outcome, revision, sequence, created_at)
                VALUES(?, ?, ?, ?, ?, ?, ?)
                """, (owner, op_id, digest, status, revision, latest, now))
            outcomes.append({"op_id": op_id, "status": status, "replayed": False,
                             "revision": revision, "sequence": latest})
            if status == "conflict":
                outcomes[-1]["current"] = current
        conn.execute("UPDATE sync_spaces SET sequence=? WHERE user_id=?", (sequence, owner))
        return dict(result, outcomes=outcomes)
