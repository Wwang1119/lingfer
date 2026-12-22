#!/usr/bin/python3
"""One-time local enrollment in Workbench. Never pass a secret on the command line."""
import getpass
import http.client
import json
import os
import pathlib
import re
import subprocess
import sys
import time
import warnings
from urllib.request import urlopen

def main():
    os.umask(0o077)
    warnings.simplefilter("error", getpass.GetPassWarning)
    dest = pathlib.Path("/etc/lingfer-proxy/keys/deepseek")
    if not sys.stdin.isatty() or os.geteuid() != 0 or dest.exists():
        sys.exit("Not an interactive initial activation, nothing changed.")
    for _ in range(3):
        value = getpass.getpass("DeepSeek API Key (hidden, blank to cancel): ").strip()
        if not value:
            sys.exit("Cancelled.")
        if not re.fullmatch(r"sk-[a-zA-Z0-9_.-]{16,250}", value):
            print("Invalid key format. Please try again.")
            continue
        conn = http.client.HTTPSConnection("api.deepseek.com", timeout=12)
        try:
            conn.request("GET", "/models", headers={"Authorization": "Bearer " + value})
            res = conn.getresponse()
            if res.status != 200:
                print("DeepSeek verification HTTP", res.status)
                if res.status in (401,403):
                    continue
                sys.exit("No changes made.")
            ids = {item.get("id") for item in json.loads(res.read(65536))["data"]}
            if "deepseek-flash" not in ids:
                sys.exit("Account model list needs review. Nothing saved.")
        finally:
            conn.close()
        with dest.open("x", encoding="ascii") as f:
            f.write(value)
        subprocess.run(["systemctl", "restart", "lingfer-proxy.service"], check=True)
        for _ in range(10):
            time.sleep(0.4)
            try:
                with urlopen("http://127.0.0.1:18771/healthz", timeout=2) as r:
                    if json.load(r).get("modelReady") is True:
                        print("DeepSeek verified. Private proxy ready.")
                        return
            except OSError:
                pass
        sys.exit("Key saved. Service readiness needs review.")
    sys.exit("Not activated.")
if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, EOFError):
        sys.exit("Cancelled.")
    except Exception as exc:
        sys.exit("Activation interrupted: " + type(exc).__name__)
