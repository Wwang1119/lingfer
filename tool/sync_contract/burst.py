"""Additional loopback scenarios: simultaneous authentication, offline reconnects and full recovery."""
from __future__ import annotations

import concurrent.futures
import http.client
import json
import tempfile
import threading
import time
from pathlib import Path

from server.auth.server import LingferAuthHTTPServer
from server.auth.sync_rules import MAX_BATCH
from server.auth.tests.synthetic import synthetic_service, word, lemma
from .capacity import seed
from .load import p95


def measure(root: Path, clients=50):
    auth = synthetic_service(root)
    locks = []
    httpd = LingferAuthHTTPServer(("127.0.0.1", 0), auth)
    httpd.learning.lock_observer = locks.append
    server = threading.Thread(target=httpd.serve_forever, daemon=True)
    server.start()
    connections = [http.client.HTTPConnection(*httpd.server_address, timeout=15) for _ in range(clients)]
    stats = {}

    def request(index, route, data=None, token=""):
        headers = {"Content-Type": "application/json", "X-Lingfer-Sync": "1"}
        if token:
            headers["Authorization"] = "Bearer " + token
        body = json.dumps(data).encode() if data is not None else None
        connection = connections[index]
        connection.request("POST" if body else "GET", "/v1/" + route, body, headers)
        response = connection.getresponse()
        content = response.read()
        if response.status != 200:
            raise RuntimeError(f"Unexpected status {response.status}")
        return json.loads(content), len(content)

    try:
        with concurrent.futures.ThreadPoolExecutor(clients) as pool:
            def burst(name, operation):
                barrier = threading.Barrier(clients)
                locks.clear()

                def worker(index):
                    barrier.wait(timeout=20)
                    start = time.monotonic()
                    result, size = operation(index)
                    return result, size, time.monotonic() - start

                outcomes = list(pool.map(worker, range(clients)))
                stats[name] = dict(ok=len(outcomes), response_bytes=sum(n for _, n, _ in outcomes),
                                   p95_ms=p95([t for _, _, t in outcomes]), lock_p95_ms=p95(locks))
                return [result for result, _, _ in outcomes]

            emails = ["reader%d@example.com" % i for i in range(clients)]
            challenges = burst("challenge", lambda i: request(i, "auth/email/challenges", {"email": emails[i]}))
            fake_mail = {mail.to_email: mail.code for mail in auth._mailer.outbox}
            sessions = burst("verify", lambda i: request(i, "auth/email/verify", {
                "email": emails[i], "challenge_id": challenges[i]["challenge_id"], "code": fake_mail[emails[i]],
            }))
            tokens = [s["session"]["access_token"] for s in sessions]
            owners = [s["user"]["id"] for s in sessions]
            if len(set(owners)) != clients:
                raise AssertionError("Owner mismatch")
            grants = burst("enable", lambda i: request(i, "sync/enable", {
                "examples": False, "positions": False, "generation": None}, tokens[i]))
            packets = [{"generation": grants[i]["generation"],
                        "operations": [word(lemma(i * MAX_BATCH + j)) for j in range(MAX_BATCH)]}
                       for i in range(clients)]
            for c in connections:
                c.close()
            pushes = burst("reconnect", lambda i: request(i, "sync/push", packets[i], tokens[i]))
            replay = burst("replay", lambda i: request(i, "sync/push", packets[i], tokens[i]))
            pulls = burst("pull", lambda i: request(i, "sync/pull?generation=" + grants[i]["generation"], None, tokens[i]))
            for i, result in enumerate(pulls):
                expected = {op["key"] for op in packets[i]["operations"]}
                if result["user_id"] != owners[i] or {r["key"] for r in result["changes"]} != expected:
                    raise AssertionError("Mismatch after burst")
                if any(o["status"] != "applied" or o["revision"] != 1 for o in pushes[i]["outcomes"]):
                    raise AssertionError("Unexpected write result")
                if any(not o["replayed"] or o["revision"] != 1 for o in replay[i]["outcomes"]):
                    raise AssertionError("Replay advanced a revision")
        token, generation = seed(httpd.learning, clients + 1, 5000, True)
        total = count = 0
        times = []
        started = time.monotonic()
        route = "sync/pull?generation=" + generation
        while True:
            t = time.monotonic()
            reply, size = request(0, route, None, token)
            times.append(time.monotonic() - t)
            count += len(reply["changes"])
            total += size
            if not reply["more"]:
                break
            route = "sync/pull?generation=" + generation + "&cursor=" + reply["cursor"]
        if count != 10030:
            raise AssertionError("Missing rows after heavy restore")
        stats["heavy"] = dict(rows=count, seconds=round(time.monotonic()-started, 3), pages=len(times),
                              p95_ms=p95(times), response_body_bytes=total)
        stats["discrepancies"] = 0
        return stats
    finally:
        for c in connections:
            c.close()
        httpd.shutdown()
        server.join()
        httpd.server_close()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        print(json.dumps(measure(Path(directory)), sort_keys=True))
