from __future__ import annotations

import concurrent.futures
import http.client
import json
import sqlite3
import tempfile
import threading
import unittest
from contextlib import closing
from pathlib import Path
from unittest.mock import patch

from server.auth.db import backup_database, open_existing, verify_sqlite_integrity
from server.auth.erasures import ledger_path, restore_database, initialize_erasures
from server.auth.learning_sync import LearningSync
from server.auth.server import LingferAuthHTTPServer
from server.auth.service import ApiError
from server.auth.sync_rules import MAX_BATCH, MAX_PAGE
from server.auth.tests.synthetic import example, lemma, login, operation, position, synthetic_service, word


class LearningSyncTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.service = synthetic_service(self.root)
        self.sync = LearningSync(self.service)
        self.db = self.service.config.db_path
        self.first, self.second, self.other = login(self.service), login(self.service), login(self.service, 2)
        self.a = self.first["session"]["access_token"]
        self.b = self.second["session"]["access_token"]
        self.c = self.other["session"]["access_token"]
        self.epoch = self.enable(self.a)["generation"]

    def enable(self, token, **settings):
        status = self.sync.request("GET", "status", token, {})
        body = dict(generation=status["generation"], examples=False, positions=False)
        return self.sync.request("POST", "enable", token, {**body, **settings})

    def push(self, token, *ops, epoch=None):
        body = {"generation": epoch or self.epoch, "operations": list(ops)}
        return self.sync.request("POST", "push", token, body)["outcomes"]

    def pull(self, token, **params):
        return self.sync.request("GET", "pull", token, {"generation": self.epoch, **params})

    def reject(self, code, fn, *args, **kwargs):
        with self.assertRaises(ApiError) as err:
            fn(*args, **kwargs)
        self.assertEqual(err.exception.code, code)

    def test_default_off_per_session_per_account_and_refresh(self):
        with tempfile.TemporaryDirectory() as path:
            helper = LearningSync(synthetic_service(Path(path), enabled=False))
            self.reject("not_found", helper.request, "GET", "status", self.a, {})
        self.reject("upgrade_required", self.sync.request, "GET", "status", self.a, {}, "0")
        self.reject("session_invalid", self.sync.request, "GET", "status", "", {})
        self.reject("sync_disabled", self.push, self.b, word())
        self.reject("scope_disabled", self.push, self.a, word(), example())
        self.reject("scope_disabled", self.push, self.a, position())
        self.assertEqual(self.pull(self.a)["changes"], [])
        self.push(self.a, word())
        other_epoch = self.enable(self.c)["generation"]
        self.assertNotEqual(other_epoch, self.epoch)
        self.reject("generation_changed", self.pull, self.c)
        self.reject("generation_changed", self.push, self.c, word())
        self.reject("generation_changed", self.pull, self.c, generation=other_epoch, cursor=self.epoch + ".0")
        self.assertEqual(self.pull(self.c, generation=other_epoch)["changes"], [])
        self.reject("invalid_sync_object", self.pull, self.a, user_id=self.other["user"]["id"])
        self.enable(self.b)
        fresh = self.service.refresh_session(refresh_token=self.second["session"]["refresh_token"], request_id="new")
        self.reject("session_invalid", self.pull, self.b)
        token = fresh["session"]["access_token"]
        self.assertEqual(len(self.pull(token)["changes"]), 1)
        self.sync.request("POST", "disable", token, {})
        self.reject("sync_disabled", self.push, token, word())
        self.service.logout(access_token=token, refresh_token="", request_id="exit")
        self.reject("session_revoked", self.pull, token)
        self.assertEqual(len(self.pull(self.a)["changes"]), 1)

    def test_single_review_with_replays_parallel_answers_and_clock_skew(self):
        self.enable(self.b)
        initial = word()
        self.push(self.a, initial)
        self.assertTrue(self.push(self.b, initial)[0]["replayed"])
        review = word(base=1, action="review", answer=True)
        second = word(base=1, action="review", answer=True)
        with concurrent.futures.ThreadPoolExecutor(6) as pool:
            tasks = [pool.submit(self.push, self.a, review) for _ in range(4)]
            tasks += [pool.submit(self.push, self.b, second)]
            results = [future.result()[0] for future in tasks]
        live = [o for o in results if not o["replayed"]]
        self.assertCountEqual([o["status"] for o in live], ["conflict", "applied"])
        conflict = next(o for o in live if o["status"] == "conflict")
        self.assertEqual(conflict["current"]["payload"]["review"]["repetitions"], 1)
        self.assertEqual(self.pull(self.b)["changes"][0]["revision"], 2)
        old_answer = word(base=1, action="review", answer=True)
        old_answer["payload"]["review"].update(due=9999999999, offset=-600)
        self.assertEqual(self.push(self.a, old_answer)[0]["status"], "conflict")
        self.assertEqual(self.pull(self.b)["changes"][0]["payload"]["review"]["due"], 1800200000)
        different = dict(initial, base=2)
        self.reject("operation_reused", self.push, self.a, word("plane"), different)
        self.assertEqual(len(self.pull(self.a)["changes"]), 1)

    def test_offline_chain_observations_and_manual_resolution(self):
        ops = [word(days=["2026-12-01"]), word(base=1, action="review", answer=True)]
        self.assertEqual([r["revision"] for r in self.push(self.a, *ops)], [1, 2])
        self.assertTrue(all(item["replayed"] for item in self.push(self.a, *ops)))
        self.enable(self.b)
        stale = word(base=1, action="manual")
        stale["payload"].update(state="known", review=None)
        self.assertEqual(self.push(self.b, stale)[0]["status"], "applied")
        automatic = word(base=2, action="review", answer=True)
        automatic["payload"].update(origin="algorithm", state="mastered")
        self.assertEqual(self.push(self.a, automatic)[0]["status"], "conflict")
        self.assertEqual(self.push(self.b, word(base=2, action="manual"))[0]["status"], "conflict")
        days = ["2026-12-01", "2026-12-02"]
        observed = word(base=1, action="observe", days=days)
        self.push(self.a, observed)
        self.assertEqual(self.push(self.a, word(base=2, action="observe", days=days))[0]["status"], "unchanged")
        state = self.pull(self.b)["changes"][0]
        self.assertEqual(state["payload"]["state"], "mastered")
        self.assertEqual(state["payload"]["review"], ops[1]["payload"]["review"])
        self.assertEqual(state["payload"]["days"], days)
        self.assertEqual(state["last_action"], "manual")

    def test_statistics_reset_rejects_pre_reset_observations_and_preserves_reviews(self):
        self.enable(self.b)
        save = word(answer=True, days=["2026-12-01"])
        save["payload"]["lapses"] = 3
        self.push(self.a, save)
        self.reject("invalid_sync_object", self.push, self.b,
                    word(base=1, action="reset", days=["2026-12-01"]))
        self.push(self.a, word(base=1, action="reset"))
        late = word(base=1, action="observe", days=["2026-12-01", "2026-12-02"])
        self.assertEqual(self.push(self.b, late)[0]["status"], "conflict")
        result = self.pull(self.b)["changes"][0]["payload"]
        self.assertEqual(result["days"], [])
        self.assertEqual(result["lapses"], 0)
        self.assertEqual(result["review"], save["payload"]["review"])

    def test_context_priority_scope_and_deletions(self):
        self.enable(self.a, examples=True, positions=True)
        self.enable(self.b)
        ai = example(origin="ai")
        user = example()
        another = example(paragraph=15)
        self.push(self.a, word(), ai, user, another, position())
        self.assertEqual(len(self.pull(self.b)["changes"]), 1)
        self.assertEqual(len(self.pull(self.a)["changes"]), 4)
        self.assertEqual(self.push(self.a, example(origin="ai", base=2))[0]["status"], "conflict")
        gone = operation("example", user["key"], None, 2, "delete")
        self.push(self.a, gone)
        self.assertEqual(self.push(self.a, example())[0]["status"], "conflict")
        self.push(self.b, operation("word", "en:bank", None, 1, "delete"))
        latest = self.pull(self.a)["changes"]
        self.assertTrue(all(r["payload"] is None for r in latest if r["kind"] != "position"))
        self.assertEqual(self.push(self.a, example(paragraph=19))[0]["status"], "conflict")
        self.assertEqual(self.push(self.a, word(base=2))[0]["status"], "conflict")
        self.assertEqual(self.push(self.a, word(base=2, action="resolve"))[0]["status"], "applied")

    def test_offline_known_mark_preserves_a_saved_example_and_review(self):
        self.enable(self.a, examples=True)
        self.enable(self.b)
        review = word(base=1, action="review", answer=True)
        self.push(self.a, word(), example(), review)
        manual = word(action="manual")
        manual["payload"].update(state="known", review=None)
        self.assertEqual(self.push(self.b, manual)[0]["status"], "applied")
        changes = {item["kind"]: item["payload"] for item in self.pull(self.a)["changes"]}
        self.assertIsNotNone(changes["example"])
        self.assertEqual(changes["word"]["state"], "mastered")
        self.assertEqual(changes["word"]["review"], review["payload"]["review"])

    def test_removing_a_mastered_card_keeps_only_a_standalone_known_marker(self):
        self.enable(self.a, examples=True)
        original = word()
        original["payload"]["state"] = "mastered"
        self.push(self.a, original, example())
        known = word(base=1)
        known["payload"].update(state="known", review=None)
        self.assertEqual(self.push(self.a, known)[0]["status"], "applied")
        self.assertTrue(self.push(self.a, known)[0]["replayed"])
        changes = self.pull(self.a)["changes"]
        self.assertEqual([c["kind"] for c in changes], ["word", "example"])
        self.assertEqual(changes[0]["payload"]["state"], "known")
        self.assertIsNone(changes[1]["payload"])
        self.assertEqual(self.push(self.a, example(paragraph=42))[0]["status"], "conflict")
        self.assertEqual(self.push(self.a, word(base=2, action="resolve"))[0]["status"], "applied")
        self.assertEqual(self.push(self.a, example(paragraph=42))[0]["status"], "applied")

    def test_pagination_retry_backward_read_and_foreign_cursor(self):
        self.enable(self.a, positions=True)
        self.enable(self.b, positions=True)
        for start in range(0, 70, 10):
            self.push(self.a, *(word(lemma(i)) for i in range(start, start + 10)))
        first = self.pull(self.a)
        self.assertTrue(first["more"])
        self.assertEqual(len(first["changes"]), MAX_PAGE)
        self.assertEqual(self.pull(self.b), first)
        self.push(self.a, position(), position(paragraph=1, base=1))
        self.assertEqual(self.push(self.b, position(paragraph=99, base=1))[0]["status"], "conflict")
        tail = self.pull(self.b, cursor=first["cursor"])
        self.assertFalse(tail["more"])
        self.assertEqual(len(tail["changes"]), 71 - MAX_PAGE)
        self.assertEqual(tail["changes"][-1]["payload"]["paragraph"], 1)
        self.assertFalse(self.pull(self.a, cursor=tail["cursor"])["changes"])
        self.reject("generation_changed", self.pull, self.a, cursor=self.epoch + ".999999")

    def test_strict_bounded_payloads_and_atomic_scope(self):
        self.enable(self.a, examples=True, positions=True)
        joined = example()
        invalid = [
            dict(word(), extra="not accepted"),
            dict(word(), key="en:abc@example.com"),
            dict(word(), base=True),
            dict(word(), op_id="too_short"),
            dict(word(), key="en:" + "z" * 97),
            dict(word(), payload=dict(word()["payload"], book="/never")),
            word(days=["2026-02-29"]), word(days=["2026-01-01"] * 2),
            dict(joined, payload=dict(joined["payload"], sentence="different")),
            dict(joined, payload=dict(joined["payload"], sense="字" * 513)),
            example(sentence="d" * 2049),
            dict(position(), payload=dict(position()["payload"], fraction=0.7)),
            dict(position(), key="not-a-content-hash"),
            dict(position(), payload=dict(position()["payload"], page=1, fraction=float("nan"))),
        ]
        for op in invalid:
            self.reject("invalid_sync_object", self.push, self.a, word("other"), op)
        self.reject("invalid_sync_object", self.push, self.a, *[word() for _ in range(MAX_BATCH + 1)])
        self.reject("invalid_sync_object", self.pull, self.a, limit=MAX_PAGE + 1)
        self.assertFalse(self.pull(self.a)["changes"])

    def test_reset_delete_account_and_restore_never_recreate_erased_data(self):
        self.enable(self.b)
        self.push(self.a, word())
        generation = self.epoch
        self.push(self.c, word("safe"), epoch=self.enable(self.c)["generation"])
        snap = self.root / "backup.db"
        backup_database(self.db, snap)
        args = {"generation": generation, "confirm": True}
        self.reject("invalid_sync_object", self.sync.request, "DELETE", "cloud", self.a, dict(args, confirm=False))
        with patch("server.auth.learning_sync.record_erasure", side_effect=sqlite3.OperationalError("full")):
            self.reject("sync_unavailable", self.sync.request, "DELETE", "cloud", self.a, args)
        self.assertEqual(len(self.pull(self.b)["changes"]), 1)
        state = self.sync.request("DELETE", "cloud", self.a, args)
        self.assertNotEqual(generation, state["generation"])
        self.reject("generation_changed", self.push, self.b, word("again"))
        self.reject("generation_changed", self.enable, self.b, generation=generation)
        self.epoch = state["generation"]
        self.reject("sync_disabled", self.pull, self.a)
        self.enable(self.a)
        self.assertEqual(self.pull(self.a)["changes"], [])
        self.push(self.a, word("new"))
        restored = self.root / "after_reset.sqlite3"
        restore_database(snap, ledger_path(self.db), restored)
        with closing(open_existing(restored)) as db:
            self.assertEqual(db.execute("SELECT object_key FROM sync_objects").fetchall(), [("en:safe",)])
            self.assertEqual(db.execute("SELECT count(*) FROM sessions").fetchone()[0], 0)
            self.assertEqual(db.execute("SELECT count(*) FROM sync_grants").fetchone()[0], 0)
        self.service.delete_account(access_token=self.a, request_id="confirm")
        self.reject("session_invalid", self.pull, self.b)
        old = self.first["user"]["id"]
        cleaned = self.root / "after_delete.sqlite3"
        restore_database(snap, ledger_path(self.db), cleaned)
        initialize_erasures(cleaned)
        for path in (self.db, cleaned):
            with closing(open_existing(path)) as db:
                self.assertEqual(db.execute("SELECT COUNT(*) FROM users WHERE id=?", (old,)).fetchone()[0], 0)
                for table in ("sessions", "sync_grants", "sync_objects", "sync_spaces", "sync_receipts"):
                    self.assertEqual(db.execute("SELECT COUNT(*) FROM " + table + " WHERE user_id=?", (old,)).fetchone()[0], 0)
                self.assertEqual(db.execute("SELECT object_key FROM sync_objects").fetchall(), [("en:safe",)])
        self.assertNotEqual(login(self.service)["user"]["id"], old)

    def test_snapshot_requires_verified_source_new_destination_and_matching_ledger(self):
        missing = self.root / "missing.db"
        snapshot, restored = self.root / "snapshot.db", self.root / "restored.db"
        self.assertFalse(verify_sqlite_integrity(missing))
        self.assertFalse(missing.exists())
        with self.assertRaises(FileNotFoundError):
            backup_database(missing, snapshot)
        self.assertFalse(snapshot.exists())
        old_barrier = self.root / "old.db"
        backup_database(ledger_path(self.db), old_barrier)
        self.sync.request("DELETE", "cloud", self.a, {"generation": self.epoch, "confirm": True})
        backup_database(self.db, snapshot)
        self.assertEqual(snapshot.stat().st_mode & 0o777, 0o600)
        with self.assertRaises(FileExistsError):
            backup_database(self.db, snapshot)
        with self.assertRaises(FileNotFoundError):
            restore_database(snapshot, missing, restored)
        with self.assertRaises(ValueError):
            restore_database(snapshot, old_barrier, restored)
        foreign = synthetic_service(self.root / "foreign").config.db_path
        with self.assertRaises(ValueError):
            restore_database(snapshot, ledger_path(foreign), restored)
        self.assertFalse(restored.exists())
        self.assertFalse(ledger_path(restored).exists())
        self.assertTrue(verify_sqlite_integrity(snapshot))
        ledger_path(self.db).rename(self.root / "elsewhere.db")
        with self.assertRaises(FileNotFoundError):
            initialize_erasures(self.db)

    def test_http_protocol_and_bounds(self):
        server = LingferAuthHTTPServer(("127.0.0.1", 0), self.service)
        self.addCleanup(server.server_close)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(server.shutdown)

        def request(method, route, body=None, protocol="1"):
            headers = {"Authorization": "Bearer " + self.a, "Content-Type": "application/json",
                       "X-Request-Id": "contains spaces"}
            if protocol:
                headers["X-Lingfer-Sync"] = protocol
            with closing(http.client.HTTPConnection(*server.server_address, timeout=5)) as conn:
                conn.request(method, "/v1/sync/" + route, None if body is None else json.dumps(body), headers)
                response = conn.getresponse()
                self.assertEqual(response.getheader("Cache-Control"), "no-store")
                self.assertTrue(response.getheader("X-Request-Id").startswith("req_"))
                return response.status, json.loads(response.read())

        self.assertEqual(request("GET", "status", protocol="")[0], 426)
        self.assertEqual(request("GET", "status")[1]["user_id"], self.first["user"]["id"])
        self.assertEqual(request("GET", "pull?limit=1&limit=1")[0], 400)
        self.assertEqual(request("POST", "push", {"body": "X" * 262144})[0], 413)
        self.assertEqual(request("POST", "push", {"generation": self.epoch, "operations": [word()]})[0], 200)
        code, page = request("GET", "pull?generation=" + self.epoch + "&limit=1")
        self.assertEqual(code, 200)
        self.assertEqual(page["changes"][0]["key"], "en:bank")
        self.assertEqual(request("DELETE", "cloud", {"generation": self.epoch, "confirm": True})[0], 200)


if __name__ == "__main__":
    unittest.main()
