#!/usr/bin/env python3
"""Build the Lingfer trial reading catalogue from reviewed, pinned editions.

Default verification uses only tracked files. Rebuild uses the source directory
or --fetch, never a moving "latest" download and never a paragraph quota.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import re
import sqlite3
import urllib.request
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET
from xml.sax.saxutils import escape

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
BOOKS = ROOT / "assets/books"
LOCK = json.loads((HERE / "editions.json").read_text())
ORIGINALS = {Path(b["asset"]).name: b for b in json.loads(
    (ROOT / "assets/licenses/public-domain-books.json").read_text())["books"]}
WORD_RE = re.compile(r"[A-Za-z]+(?:['’\-][A-Za-z]+)*")
# name, English title, Chinese search title, author, Chinese search name, genre,
# count of reading sections, approximate minimum word count, reader-facing summary.
BOOKSHELF = [
    ("gift-of-the-magi", "The Gift of the Magi", "麦琪的礼物", "O. Henry", "欧·亨利", "生活", 1, 1900,
     "圣诞节前，德拉只有一元八角七分。她想给丈夫挑一件配得上他的礼物。"),
    ("happy-prince", "The Happy Prince", "快乐王子", "Oscar Wilde", "奥斯卡·王尔德", "童话", 1, 2900,
     "一只准备南飞的燕子停在雕像脚下，发现镀金的王子正在流泪。"),
    ("sherlock-scandal", "A Scandal in Bohemia", "波希米亚丑闻", "Arthur Conan Doyle", "阿瑟·柯南·道尔", "推理", 1, 7800,
     "一张照片牵动王室的命运。华生回到贝克街，见证福尔摩斯遇到一位特别的对手。"),
    ("alice-in-wonderland", "Alice’s Adventures in Wonderland", "爱丽丝梦游仙境", "Lewis Carroll", "刘易斯·卡罗尔", "童话", 12, 25000,
     "一只看怀表的白兔把爱丽丝引向地底。十二章奇遇里藏着双关和文字游戏。"),
    ("wizard-of-oz", "The Wonderful Wizard of Oz", "绿野仙踪", "L. Frank Baum", "莱曼·弗兰克·鲍姆", "冒险", 25, 37000,
     "龙卷风过后，多萝西踏上黄砖路，和三位伙伴一起寻找回家的办法。"),
    ("time-machine", "The Time Machine", "时间机器", "H. G. Wells", "赫伯特·乔治·威尔斯", "科幻", 13, 30000,
     "一名旅行者在晚餐时讲起遥远未来。留意他怎样用观察和推测拼起谜底。"),
    ("sherlock-adventures", "The Adventures of Sherlock Holmes", "福尔摩斯历险记", "Arthur Conan Doyle", "阿瑟·柯南·道尔", "推理", 12, 100000,
     "从贝克街的访客到乡间庄园的密室，十二个独立案件。首篇与《波希米亚丑闻》相同。"),
    ("pride-and-prejudice", "Pride and Prejudice", "傲慢与偏见", "Jane Austen", "简·奥斯汀", "生活", 61, 118000,
     "伊丽莎白与达西从误解走到相知。可以从舞会上的短对话读起。"),
    ("peter-pan", "Peter and Wendy", "彼得·潘与温迪", "J. M. Barrie", "詹姆斯·马修·巴里", "冒险", 17, 42000,
     "跟着温迪和彼得飞向梦幻岛，从叙述者的玩笑里体会成长与离别。"),
    ("around-world-80-days", "Around the World in Eighty Days", "八十天环游地球", "Jules Verne", "儒勒·凡尔纳", "冒险", 37, 58000,
     "福格为一场赌约启程。跟着火车和轮船跨越时区，边读边核对剩余天数。"),
    ("great-gatsby", "The Great Gatsby", "了不起的盖茨比", "F. Scott Fitzgerald", "菲茨杰拉德", "生活", 11, 46000,
     "从邻居尼克的视角，走入长岛灯火通明的宴会，寻找远处绿灯的含义。"),
    ("frankenstein", "Frankenstein", "弗兰肯斯坦", "Mary Shelley", "玛丽·雪莱", "科幻", 32, 71000,
     "北极探险者在冰原上救起一位陌生人。信件和多层叙述逐步揭开他的经历。"),
    ("walden", "Walden", "瓦尔登湖", "Henry David Thoreau", "亨利·戴维·梭罗", "随笔", 18, 105000,
     "梭罗记录湖畔生活中的劳作、独处和四季。十八篇随笔可分篇阅读。"),
]
NAMES = {"gift-of-the-magi": "gift_of_the_magi.epub", "alice-in-wonderland": "alice_in_wonderland.epub",
         "sherlock-scandal": "sherlock_holmes_selected.epub"}
SHELF = {"sherlock-adventures": "sherlock_holmes_adventures.txt",
         "sherlock-scandal": "sherlock_holmes_adventures.txt",
         "alice-in-wonderland": "alice_in_wonderland.txt", "pride-and-prejudice": "pride_and_prejudice.txt"}


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def pinned_parts(key: str, source_dir: Path, fetch: bool):
    spec = LOCK[key]
    for filename, blob in spec["parts"]:
        path = source_dir / key / filename
        if fetch and not path.exists():
            url = "https://raw.githubusercontent.com/{repo}/{revision}/src/epub/text/".format(**spec)
            with urllib.request.urlopen(url + filename, timeout=30) as response:
                raw = response.read(2_000_001)
            if len(raw) > 2_000_000:
                raise ValueError(f"Oversized chapter {path}")
        else:
            raw = path.read_bytes()
        # Compare to the pinned Git blob ID, including Git's object header.
        if hashlib.sha1(f"blob {len(raw)}\0".encode() + raw).hexdigest() != blob:
            raise ValueError(f"Unrecognized chapter {path}")
        if not path.exists():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(raw)
        yield ET.fromstring(raw)


def flatten(node: ET.Element) -> str:
    text = node.text or ""
    for child in node:
        if child.tag.endswith("}br"):
            text += " "
        elif not (child.tag.endswith("}a") and "noteref" in " ".join(child.attrib.values())):
            text += flatten(child)
        text += child.tail or ""
    return text


def from_publisher(root: ET.Element):
    """Keep prose, quotations, poetry and tables in document order."""
    title = " ".join(flatten(root.find(".//{*}title")).split())
    paragraphs = []

    def visit(node):
        tag = node.tag.split("}")[-1]
        if tag in {"hgroup", "figure", "nav", "script", "style"}:
            return
        if tag in {"p", "tr", "cite", "h3", "h4", "h5", "h6"}:
            text = "  ".join(flatten(n) for n in node) if tag == "tr" else flatten(node)
            text = " ".join(text.replace("\u2060", "").replace("\u00ad", "").split())
            if text and (tag in {"p","tr"} or text not in title):
                paragraphs.append(text)
        else:
            for child in node:
                visit(child)
    visit(root.find(".//{*}body"))
    if not title or not paragraphs:
        raise ValueError(f"Empty section {title}")
    return title, paragraphs


def from_legacy(key):
    name = SHELF[key]
    data = (BOOKS / name).read_bytes()
    if sha(data) != ORIGINALS[name]["assetSha256"]:
        raise ValueError(f"Modified legacy source {name}")
    text = data.decode("utf-8-sig")
    is_holmes = name.startswith("sherlock")
    if name.startswith("pride"):
        text = text[text.index("Chapter I.]"):].replace("Chapter I.]", "CHAPTER I.", 1)
        text = text.partition("CHISWICK PRESS:")[0].replace("Chapter XLVI.", "CHAPTER XLVI.")
        text = re.sub(r"\[Illustration[^\]]*\]", "", text, flags=re.S)
    if key == "alice-in-wonderland":
        text = text[text.index("\nCHAPTER I.\n"):]
    text = text.replace("_", "").removesuffix("THE END\n")
    blocks = [" ".join(block.split()) for block in re.split(r"\n\s*\n", text)]
    chapters = []
    for paragraph in blocks:
        if not paragraph or paragraph == "THE END":
            continue
        if is_holmes:
            heading = re.fullmatch(r"[IVXL]+\. [A-Z][A-Z’\- ]+", paragraph)
        else:
            heading = re.fullmatch(r"CHAPTER [IVXL]+\.?(?: .+)?", paragraph)
        if heading:
            if key == "sherlock-scandal" and chapters:
                break
            chapters.append((paragraph, []))
        elif chapters:
            chapters[-1][1].append(paragraph)
    return chapters


def score_cet4_gloss_per_1k(text: str, conn: sqlite3.Connection, stopwords: set[str]) -> float:
    tokens = [m.group(0).lower() for m in WORD_RE.finditer(text)]
    if not tokens:
        return 0.0
    hard = 0
    cache: dict[str, int] = {}
    for tok in tokens:
        if len(tok) < 3 or tok in stopwords:
            continue
        if tok not in cache:
            lemma_row = conn.execute("SELECT lemma FROM forms WHERE form = ?", (tok,)).fetchone()
            lemma = lemma_row[0] if lemma_row else tok
            row = conn.execute("SELECT level, short_zh FROM words WHERE word = ?", (lemma,)).fetchone()
            cache[tok] = row[0] if (row and row[1]) else 0
        if cache[tok] > 3:
            hard += 1
    return round(hard * 1000.0 / len(tokens), 1)


def emit_epub(key, title, author, chapters):
    """Deterministic, self-contained EPUB 2 with NCX navigation and no remote references."""
    out = io.BytesIO()
    manifest, spine, nav = [], [], []
    uid = f"urn:lingfer:trial:{key}"

    def put(name, value, compress=True):
        entry = zipfile.ZipInfo(name, date_time=(2000, 1, 1, 0, 0, 0))
        entry.compress_type = zipfile.ZIP_DEFLATED if compress else zipfile.ZIP_STORED
        entry.create_system = 3
        z.writestr(entry, value.encode("utf-8"))
    with zipfile.ZipFile(out, "w") as z:
        put("mimetype", "application/epub+zip", False)
        put("META-INF/container.xml", """<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0">
<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>""")
        for n, (heading, paragraphs) in enumerate(chapters, 1):
            filename = f"ch{n}.xhtml"
            if not paragraphs:
                raise ValueError(f"{key} empty chapter {n}")
            manifest.append(f'<item id="ch{n}" href="{filename}" media-type="application/xhtml+xml"/>')
            spine.append(f'<itemref idref="ch{n}"/>')
            nav.append(f'<navPoint id="p{n}" playOrder="{n}"><navLabel><text>{escape(heading)}</text></navLabel>'
                       f'<content src="{filename}"/></navPoint>')
            body = "\n".join(f"<p>{escape(t)}</p>" for t in paragraphs)
            put("OEBPS/" + filename, f"""<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="en">
<head><title>{escape(heading)}</title></head><body><h1>{escape(heading)}</h1>
{body}</body></html>""")
        put("OEBPS/toc.ncx", f"""<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
<head><meta name="dtb:uid" content="{uid}"/><meta name="dtb:depth" content="1"/>
<meta name="dtb:totalPageCount" content="0"/><meta name="dtb:maxPageNumber" content="0"/></head>
<docTitle><text>{escape(title)}</text></docTitle><navMap>{''.join(nav)}</navMap></ncx>""")
        put("OEBPS/content.opf", f"""<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="id" version="2.0">
<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>{escape(title)}</dc:title>
<dc:creator>{escape(author)}</dc:creator><dc:language>en</dc:language><dc:identifier id="id">{uid}</dc:identifier></metadata>
<manifest><item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>{''.join(manifest)}</manifest>
<spine toc="ncx">{''.join(spine)}</spine></package>""")
    return out.getvalue()


def brief_opening(key, chapters):
    first = {"wizard-of-oz": 1, "great-gatsby": 2, "frankenstein": 2}.get(key, 0)
    texts = [p for p in chapters[first][1] if len(p) > 6]
    sample = ""
    for text in texts:
        if len(sample) >= 240:
            break
        sample = (sample + "\n\n" + text).strip()
    if len(sample) > 430:
        sample = sample[:425].rsplit(" ", 1)[0] + "…"
    return sample


def get_chapters(z):
    opf = ET.fromstring(z.read("OEBPS/content.opf"))
    paths = {item.get("id"): item.get("href") for item in opf.iterfind(".//{*}item")}
    nav = ET.fromstring(z.read("OEBPS/toc.ncx"))
    sections = [paths[item.get("idref")] for item in opf.iterfind(".//{*}itemref")]
    if sections != [i.get("src") for i in nav.iterfind(".//{*}content")] or len(set(sections)) != len(sections):
        raise ValueError("Navigation and reading order differ")
    result = []
    for filename in sections:
        doc = ET.fromstring(z.read("OEBPS/" + filename))
        title = doc.find(".//{*}h1").text
        paragraphs = [p.text for p in doc.iterfind(".//{*}p")]
        if not title or not paragraphs or not all(paragraphs):
            raise ValueError(f"Incomplete section {filename}")
        result.append((title, paragraphs))
    if [h for h, _ in result] != [n.text for n in nav.iterfind(".//{*}navLabel/{*}text")]:
        raise ValueError("Navigation and section titles differ")
    return result


def asset_path(key):
    return BOOKS / NAMES.get(key, f"catalog/{key}.epub")


def describe(row, data, conn, stopwords):
    key, title, title_zh, author, author_zh, genre, expected, minimum_words, summary = row
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        chapters = get_chapters(z)
    body = " ".join(t for _, ps in chapters for t in ps)
    words = len(WORD_RE.findall(body))
    if len(chapters) != expected or words < minimum_words or len(data) > 8 * 1024 * 1024:
        raise ValueError(f"Review {key}: {len(chapters)} sections, {words} words, {len(data)} bytes")
    if key in SHELF:
        orig = ORIGINALS[SHELF[key]]
        url, version = orig["source"], orig["assetSha256"]
        matches = [] if key == "sherlock-scandal" else [version]
    else:
        spec = LOCK[key]
        version = spec["revision"]
        url, matches = f"https://github.com/{spec['repo']}/tree/{version}", []
    if key == "gift-of-the-magi":
        matches.append("ca8187fe533c6a88622368c4a6d3a1c2bf1e4919f1e409f62a2e0745968052af")
    rate = score_cet4_gloss_per_1k(body, conn, stopwords)
    tier = "cet4" if rate <= 31 else ("cet6" if rate <= 44 else "ky_ielts")
    scope = {"sherlock-adventures": "全 12 篇", "walden": "全 18 篇"}.get(
        key, "单篇全文" if expected == 1 else "全书正文")
    return {
        "id": key, "title": title, "titleZh": title_zh, "author": author, "authorZh": author_zh,
        "genre": genre, "language": "法语原作 · 英译" if key == "around-world-80-days" else "英语原作",
        "translator": "George Makepeace Towle" if key == "around-world-80-days" else None,
        "scope": scope, "wordCount": words, "chapterCount": len(chapters),
        "tier": tier, "glossPer1k": rate, "summaryZh": summary,
        "preview": brief_opening(key, chapters), "bundledAsset": str(asset_path(key).relative_to(ROOT)),
        "downloadUrl": None, "sourceUrl": url, "version": version, "sha256": sha(data),
        "byteLength": len(data), "alternateHashes": matches,
        "firstParagraphSha256": sha(chapters[0][1][0].encode()),
        "lastParagraphSha256": sha(chapters[-1][1][-1].encode()),
    }


def notes(catalog):
    heading = """# 精选原著内测来源

仅供本地开发验收，未开放下载服务。对所有条目，目标地区的正文、译本、出版资质和分发许可仍需逐项复核。此表不构成在中国大陆或其他地区的发行授权。未使用来源站的封面、插图、字体或宣传素材，界面由应用绘制书名和作者。

- 旧版 TXT 的来源、下载日期、原文及整理后摘要见 [来源记录](../licenses/public-domain-books.json)。本地重排正文，不沿用第三方品牌或封面。来源链接指向作品信息页，遵循 [Project Gutenberg 链接指引](https://www.gutenberg.org/policy/linking.html)。
- 其余来自 Standard Ebooks。按[项目说明](https://standardebooks.org/about/standard-ebooks-and-the-public-domain)，美国公版判断及编校贡献的 CC0 声明有各自的适用范围。固定提交及每份正文的 Git 对象编号见 [版本清单](../../tool/booklist/editions.json)。
- 仅收正文，去掉出版说明、注释链接、图版和印刷信息，诗行与表格按文本重排。《波希米亚丑闻》是《福尔摩斯历险记》的第一篇，单独提供方便短读。《八十天环游地球》为 George Makepeace Towle 英译本。节数包含所保留的引言、题献或书信。
- 难度仅供参考，按本机词典统计超过四级且有短释义的词次，每千词不超过 31、44、其余分别列为四级、六级、考研／雅思。不同阅读目标的实际词注以试读为准。词数为英文分词估算。
- [书目](booklist.json)包含精确字节数、首末段与文件 SHA-256。运行 `python3 -B tool/booklist/build_booklist.py` 可离线核对。构建说明见 [工具文档](../../tool/booklist/README.md)。对外提供前需完成[对应地区的适用要求核查](https://developer.apple.com/cn/help/app-store-connect/reference/app-information/app-and-compliance-information/)。

| 作品 | 范围 | 节 | 词 | 来源与版本 | 内测 EPUB SHA-256 |
| --- | --- | ---: | ---: | --- | --- |
"""
    return heading + "".join(
        f"| {b['titleZh']} | {b['scope']} | {b['chapterCount']} | {b['wordCount']} | "
        f"[{'TXT' if b['id'] in SHELF else 'SE'} {b['version'][:10]}]({b['sourceUrl']}) | "
        f"`{b['sha256']}` |\n" for b in catalog)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", action="store_true", help="write the catalog and EPUB files")
    parser.add_argument("--fetch", action="store_true", help="retrieve absent pinned chapters during rebuild")
    parser.add_argument("--source-dir", type=Path, default=ROOT / "artifacts/book_sources")
    args = parser.parse_args()
    if args.fetch and not args.build:
        parser.error("--fetch requires --build")
    lexicon = ROOT / "assets/lexicon"
    stopwords = set((lexicon / "stopwords.txt").read_text().lower().split())
    conn = sqlite3.connect((lexicon / "lexicon.db").as_uri() + "?mode=ro&immutable=1", uri=True)
    catalog, outputs = [], {}
    try:
        for row in BOOKSHELF:
            key, title, _, author, *_ = row
            path = asset_path(key)
            if args.build:
                if key in SHELF:
                    chapters = from_legacy(key)
                else:
                    chapters = [from_publisher(r) for r in pinned_parts(key, args.source_dir, args.fetch)]
                outputs[path] = emit_epub(key, title, author, chapters)
                data = outputs[path]
            else:
                data = path.read_bytes()
            entry = describe(row, data, conn, stopwords)
            catalog.append(entry)
    finally:
        conn.close()
    outputs[BOOKS / "booklist.json"] = (json.dumps(catalog, ensure_ascii=False, indent=2) + "\n").encode()
    outputs[BOOKS / "SOURCES.md"] = notes(catalog).encode()
    registry = "// Generated by tool/booklist/build_booklist.py.\nconst catalogEpubIds = <String, String>{\n"
    for book in catalog:
        line = f"  '{book['sha256']}': '{book['id']}',"
        registry += (line if len(line) <= 80 else line.replace("': '", "':\n      '")) + "\n"
    outputs[ROOT / "lib/core/books/catalog_epub_ids.dart"] = (registry + "};\n").encode()
    for path, content in outputs.items():
        if args.build:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content)
        elif path.read_bytes() != content:
            raise ValueError(f"{path} does not match the declared editions or corpus")
    print(f"Checked {len(catalog)} editions, {sum(b['chapterCount'] for b in catalog)} sections, "
          f"{sum(b['byteLength'] for b in catalog):,} EPUB bytes")


if __name__ == "__main__":
    main()
