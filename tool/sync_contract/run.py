"""Drive two independent Flutter clients and an unrelated account against an ephemeral loopback service."""
from __future__ import annotations

import json
import os
import subprocess
import tempfile
import threading
from contextlib import closing
from pathlib import Path

from server.auth.db import open_existing
from server.auth.server import LingferAuthHTTPServer
from server.auth.tests.synthetic import login, synthetic_service


def main():
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        service = synthetic_service(root)
        accounts = [login(service, i) for i in (1, 1, 2, 1)]
        with LingferAuthHTTPServer(("127.0.0.1", 0), service) as server:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                fixture = root / "local.json"
                fixture.touch(mode=0o600)
                fixture.write_text(json.dumps({"port": server.server_address[1], "accounts": accounts}))
                subprocess.run(["flutter", "test", "--no-pub", "--reporter", "expanded",
                                "tool/sync_contract/clients_test.dart"], check=True,
                               env={**os.environ, "LINGFER_LOCAL_FIXTURE": str(fixture)}, timeout=180)
                with closing(open_existing(service.config.db_path)) as db:
                    if db.execute("SELECT count(*) FROM sync_objects").fetchone()[0] != 0:
                        raise AssertionError("The erased cloud still has content")
                    if db.execute("SELECT count(*) FROM sync_receipts").fetchone()[0] != 0:
                        raise AssertionError("The erased cloud still has receipts")
                    print("Loopback sync verified. No residual objects or receipts.")
            finally:
                server.shutdown()
                thread.join()


if __name__ == "__main__":
    main()
