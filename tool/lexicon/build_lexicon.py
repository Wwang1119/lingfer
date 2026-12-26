#!/usr/bin/env python3
"""
Builds `assets/lexicon/lexicon.db` (< 15 MB) and `assets/lexicon/LICENSE-ECDICT`
from skywind3000/ECDICT (MIT License) per `docs/PLAN.md` Section 4 & Task T2.3.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import re
import sqlite3
import tempfile
import urllib.request
from pathlib import Path

ECDICT_CSV_URL = "https://raw.githubusercontent.com/skywind3000/ECDICT/master/ecdict.csv"
ECDICT_LICENSE_URL = "https://raw.githubusercontent.com/skywind3000/ECDICT/master/LICENSE"

WORD_RE = re.compile(r"^[a-z]+(?:-[a-z]+)*$")
POS_PREFIX_RE = re.compile(
    r"^(?:\[[^\]]+\]\s*|(?:n|v|vt|vi|adj|adv|prep|conj|pron|int|interj|num|art|aux|pl|abbr)\.\s*)+",
    re.IGNORECASE,
)
SPLIT_DELIM_RE = re.compile(r"[,，;；/、]|(?:\s*\([^)]*\)\s*)")
CJK_RE = re.compile(r"[\u4e00-\u9fff]+")

TAG_LEVEL_MAP = {
    "zk": 1,
    "gk": 2,
    "cet4": 3,
    "cet6": 4,
    "ky": 5,
    "ielts": 5,
    "toefl": 6,
    "gre": 7,
}


def compute_level(tags_str: str, frq: int) -> tuple[int, bool]:
    tags = [t.strip().lower() for t in tags_str.split() if t.strip()]
    matched_levels = [TAG_LEVEL_MAP[t] for t in tags if t in TAG_LEVEL_MAP]
    if matched_levels:
        return min(matched_levels), True
    if frq > 20000:
        return 8, False
    return 0, False


def extract_short_zh(translation: str) -> str:
    if not translation:
        return ""
    for raw_line in translation.replace("\\n", "\n").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("["):
            continue
        cleaned = POS_PREFIX_RE.sub("", line).strip()
        # Strip leading parenthetical notes like "(古)" or "（口）"
        cleaned = re.sub(r"^(?:\([^)]*\)|（[^）]*）)\s*", "", cleaned)
        parts = [p.strip() for p in re.split(r"[,，;；/]", cleaned) if p.strip()]
        for part in parts:
            part = re.sub(r"(?:\([^)]*\)|（[^）]*）)", "", part).strip()
            cjk_chunks = CJK_RE.findall(part)
            if cjk_chunks:
                candidate = "".join(cjk_chunks)
                return candidate[:6]
    return ""


def parse_exchange(word: str, exchange_str: str) -> list[tuple[str, str]]:
    """Returns `(inflected_form, base_lemma)` pairs from ECDICT exchange field."""
    if not exchange_str:
        return []
    pairs: list[tuple[str, str]] = []
    base_lemma: str | None = None
    items = [seg.strip() for seg in exchange_str.split("/") if ":" in seg]
    for item in items:
        key, val = item.split(":", 1)
        val = val.strip().lower()
        if key == "0" and WORD_RE.match(val):
            base_lemma = val
    if base_lemma and base_lemma != word:
        pairs.append((word, base_lemma))
    for item in items:
        key, val = item.split(":", 1)
        val = val.strip().lower()
        if key in {"p", "d", "i", "3", "r", "t", "s"} and WORD_RE.match(val) and val != word:
            pairs.append((val, base_lemma or word))
    return pairs


def manifest_for(out_dir: Path) -> str:
    database = out_dir / "lexicon.db"
    connection = sqlite3.connect(database.resolve().as_uri() + "?mode=ro&immutable=1", uri=True)
    try:
        if connection.execute("PRAGMA quick_check").fetchall() != [("ok",)]:
            raise ValueError("Dictionary integrity check failed")
        words = connection.execute("SELECT count(*) FROM words").fetchone()[0]
        forms = connection.execute("SELECT count(*) FROM forms").fetchone()[0]
        if words == 0 or forms == 0 or database.stat().st_size >= 15 * 1024 * 1024:
            raise ValueError("Dictionary is incomplete or too large")
    finally:
        connection.close()
    files = {}
    for name in ("lexicon.db", "stopwords.txt", "LICENSE-ECDICT"):
        content = (out_dir / name).read_bytes()
        if not content:
            raise ValueError(f"Empty dictionary asset {name}")
        files[name] = {"bytes": len(content), "sha256": hashlib.sha256(content).hexdigest()}
    return json.dumps(dict(version=1, words=words, forms=forms, files=files), indent=2) + "\n"


def build_lexicon(repo_root: Path) -> None:
    target = repo_root / "assets" / "lexicon"
    target.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target) as staging:
        out_dir = Path(staging)
        _write_database(out_dir)
        (out_dir / "stopwords.txt").write_bytes((target / "stopwords.txt").read_bytes())
        (out_dir / "manifest.json").write_text(manifest_for(out_dir), encoding="utf-8")
        for name in ("LICENSE-ECDICT", "lexicon.db", "manifest.json"):
            (out_dir / name).replace(target / name)


def _write_database(out_dir: Path) -> None:
    cache_dir = Path(tempfile.gettempdir()) / "lingfer_ecdict_cache"
    cache_dir.mkdir(parents=True, exist_ok=True)

    csv_path = cache_dir / "ecdict.csv"
    license_path = out_dir / "LICENSE-ECDICT"

    if not csv_path.exists() or csv_path.stat().st_size < 10_000_000:
        print(f"Downloading {ECDICT_CSV_URL} ...")
        urllib.request.urlretrieve(ECDICT_CSV_URL, csv_path)
    urllib.request.urlretrieve(ECDICT_LICENSE_URL, license_path)

    observed_tags: set[str] = set()
    words_rows: dict[str, tuple[str, str, int, int, str, str]] = {}
    forms_map: dict[str, str] = {}

    with csv_path.open("r", encoding="utf-8", errors="replace", newline="") as f:
        reader = csv.DictReader(f)
        for row in reader:
            raw_word = (row.get("word") or "").strip()
            if not WORD_RE.match(raw_word):
                continue
            tag_str = (row.get("tag") or "").strip()
            for t in tag_str.split():
                observed_tags.add(t.lower())

            try:
                frq = int(row.get("frq") or 0)
            except ValueError:
                frq = 0

            has_any_tag = bool(tag_str)
            in_frq_range = 1 <= frq <= 60000
            if not (has_any_tag or in_frq_range):
                continue

            translation = (row.get("translation") or "").replace("\\n", "\n").strip()
            if not translation:
                continue

            level, _ = compute_level(tag_str, frq)
            short_zh = extract_short_zh(translation)
            phonetic = (row.get("phonetic") or "").strip()
            full_lines = [ln.strip() for ln in translation.splitlines() if ln.strip()][:3]
            full_zh = "\n".join(full_lines)

            words_rows[raw_word] = (
                raw_word,
                phonetic,
                level,
                frq,
                short_zh,
                full_zh,
            )

            exchange_str = (row.get("exchange") or "").strip()
            for form, lemma in parse_exchange(raw_word, exchange_str):
                if form not in forms_map:
                    forms_map[form] = lemma

    print("Observed ECDICT tags:", sorted(observed_tags))
    required_tags = set(TAG_LEVEL_MAP.keys())
    missing = required_tags - observed_tags
    assert not missing, f"Missing expected exam tags: {missing}"

    # Keep only forms whose target lemma exists in words_rows
    valid_forms = [
        (form, lemma)
        for form, lemma in sorted(forms_map.items())
        if lemma in words_rows
    ]

    db_path = out_dir / "lexicon.db"
    conn = sqlite3.connect(str(db_path))
    try:
        conn.execute("PRAGMA page_size = 4096;")
        conn.execute("PRAGMA journal_mode = OFF;")
        conn.execute("PRAGMA synchronous = OFF;")
        conn.execute(
            """
            CREATE TABLE words (
              word TEXT PRIMARY KEY NOT NULL,
              phonetic TEXT NOT NULL,
              level INTEGER NOT NULL,
              frq INTEGER NOT NULL,
              short_zh TEXT NOT NULL,
              full_zh TEXT NOT NULL
            ) WITHOUT ROWID;
            """
        )
        conn.execute(
            """
            CREATE TABLE forms (
              form TEXT PRIMARY KEY NOT NULL,
              lemma TEXT NOT NULL
            ) WITHOUT ROWID;
            """
        )
        conn.executemany(
            "INSERT INTO words (word, phonetic, level, frq, short_zh, full_zh) VALUES (?, ?, ?, ?, ?, ?);",
            [words_rows[k] for k in sorted(words_rows.keys())],
        )
        conn.executemany(
            "INSERT INTO forms (form, lemma) VALUES (?, ?);",
            valid_forms,
        )
        conn.commit()
        conn.execute("VACUUM;")
    finally:
        conn.close()

    size_mb = db_path.stat().st_size / (1024 * 1024)
    level_counts: dict[int, int] = {}
    for _, _, lvl, _, _, _ in words_rows.values():
        level_counts[lvl] = level_counts.get(lvl, 0) + 1

    print(f"Built {db_path}: {size_mb:.2f} MB")
    print(f"Total words: {len(words_rows)}, Total forms: {len(valid_forms)}")
    print("Level distribution:", dict(sorted(level_counts.items())))
    assert size_mb < 15.0, f"lexicon.db exceeded 15 MB limit: {size_mb:.2f} MB"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--refresh-manifest", action="store_true", help="Hash existing local assets only")
    mode.add_argument("--verify", action="store_true", help="Verify existing local assets offline")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    directory = root / "assets" / "lexicon"
    manifest = directory / "manifest.json"
    if args.refresh_manifest:
        manifest.write_text(manifest_for(directory), encoding="utf-8")
    elif args.verify:
        current = manifest_for(directory)
        if current != manifest.read_text(encoding="utf-8"):
            raise SystemExit("Packaged dictionary differs from its manifest.")
        result = json.loads(current)
        print(f"Verified {result['words']} entries and {result['forms']} forms offline.")
    else:
        build_lexicon(root)
