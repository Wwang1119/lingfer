#!/usr/bin/env python3
"""Build or validate a matching pair of Lingfer mobile candidates without publishing."""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "artifacts/mobile"
PROXY = "https://api.lingfer.cn/v1/ai"
AUTH = "https://api.lingfer.cn"
FIELDS = ("DEEPSEEK_PROXY_URL", "APP_SECRET", "AUTH_BASE_URL", "LINGFER_DEV_CHANNEL", "LINGFER_CATALOG_BASE_URL", "LINGFER_LEARNING_SYNC")
SIGNING = tuple("LINGFER_ANDROID_" + s for s in ("KEYSTORE", "STORE_PASSWORD", "KEY_ALIAS", "KEY_PASSWORD"))
LEGACY = "ORG_GRADLE_PROJECT_lingferLegacyCandidate"


class ConfigError(ValueError):
    """Only static, credential-free errors should reach the console."""


def flag(value, name):
    if value in ("false", False):
        return False
    if value in ("true", True):
        return True
    raise ConfigError(f"{name} 只接受 true 或 false。")


def validate_url(raw, setting):
    try:
        parsed = urlsplit(raw)
        valid = parsed.scheme == "https" and parsed.hostname and parsed.username is None and (
            parsed.port is None or 0 < parsed.port <= 65535)
    except ValueError:
        valid = False
    if not valid or any(c in raw for c in "?#\\") or any(c.isspace() or ord(c) < 32 for c in raw):
        raise ConfigError(f"{setting} 需要有效的 HTTPS 地址，不能含凭据、查询参数或片段。")


def validate(values, mode, online, server_key=""):
    if not isinstance(values, dict) or set(values) - set(FIELDS):
        raise ConfigError("配置文件含不支持的字段。请使用客户端模板，模型密钥只留在服务端。")
    dev = flag(values.get("LINGFER_DEV_CHANNEL", "false"), "LINGFER_DEV_CHANNEL")
    if mode == "release" and dev:
        raise ConfigError("正式包必须关闭 LINGFER_DEV_CHANNEL。")
    settings = {key: values.get(key, "") for key in FIELDS}
    settings["LINGFER_DEV_CHANNEL"] = str(dev).lower()
    sync = flag(values.get("LINGFER_LEARNING_SYNC", "false"), "LINGFER_LEARNING_SYNC")
    if sync and (mode == "release" or not settings["AUTH_BASE_URL"]):
        raise ConfigError("学习同步仅供配置独立账号服务的内测候选包使用。")
    settings["LINGFER_LEARNING_SYNC"] = str(sync).lower()
    if not all(isinstance(v, str) for v in settings.values()):
        raise ConfigError("服务地址与客户端令牌应为字符串。")
    proxy, secret = settings["DEEPSEEK_PROXY_URL"], settings["APP_SECRET"]
    auth, mirror = settings["AUTH_BASE_URL"], settings["LINGFER_CATALOG_BASE_URL"]
    if mode == "release" or online or proxy or secret:
        if not proxy:
            raise ConfigError("联网释义缺少 DEEPSEEK_PROXY_URL。")
        if not secret:
            raise ConfigError("联网释义缺少 APP_SECRET。")
        validate_url(proxy, "DEEPSEEK_PROXY_URL")
        if proxy != PROXY:
            raise ConfigError("DEEPSEEK_PROXY_URL 必须与应用的联网同意入口一致。自建测试地址请用开发面板。")
        if (not re.fullmatch(r"[!-~]+", secret) or secret.lower().startswith(("sk-", "sk_", "your-"))
                or secret == server_key or len(secret) > 1024):
            raise ConfigError("APP_SECRET 需要独立的客户端令牌，请勿填写模型密钥、空白字符或占位符。")
    if auth:
        validate_url(auth, "AUTH_BASE_URL")
        if mode == "release" and auth != AUTH:
            raise ConfigError("正式包 AUTH_BASE_URL 只能留空或使用正式服务。")
    if mirror:
        validate_url(mirror, "LINGFER_CATALOG_BASE_URL")
        if not mirror.endswith("/") or mode == "release":
            raise ConfigError("书目镜像只供内测，目录地址需带尾斜杠。")
    return settings


def load_config(path):
    if path is None:
        return {key: os.environ[key] for key in FIELDS if key in os.environ}

    def unique(pairs):
        obj = dict(pairs)
        if len(pairs) != len(obj):
            raise ConfigError("配置文件包含重复字段。")
        return obj
    try:
        return json.loads(path.read_text(), object_pairs_hook=unique)
    except (json.JSONDecodeError, UnicodeError, OSError) as exc:
        raise ConfigError("无法读取客户端 JSON 配置，请核对文件路径和格式。") from exc


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def metadata():
    match = re.search(r"^version:\s+([0-9.]+)\+([0-9]+)\s*$", (ROOT / "pubspec.yaml").read_text(), re.M)
    if not match:
        raise ConfigError("无法解析 pubspec.yaml 中的版本信息。")
    name, number = match.groups()
    return name, number, git("rev-parse", "HEAD")


def prepare(args):
    try:
        minimum = int(os.environ.get("MIN_FREE_DISK_MB", "4096"))
    except ValueError as exc:
        raise ConfigError("MIN_FREE_DISK_MB 应为非负整数。") from exc
    available = shutil.disk_usage(ROOT).free // (1024 * 1024)
    settings = validate(load_config(args.config), args.mode,
                        flag(os.environ.get("EXPECT_ONLINE_AI", "true"), "EXPECT_ONLINE_AI"),
                        os.environ.get("DEEPSEEK_API_KEY", ""))
    if minimum < 0 or available < minimum:
        raise ConfigError(f"磁盘可用 {available} MB，本次检查的下限为 {minimum} MB。")
    if args.latin_ocr_only and args.action != "android":
        raise ConfigError("精简识字模型选项仅适用于 Android。")
    if args.action == "android":
        settings["LINGFER_LATIN_OCR_ONLY"] = str(args.latin_ocr_only).lower()
    if args.legacy_android and (args.mode != "candidate" or args.action != "android"):
        raise ConfigError("旧版调试证书只能显式用于 Android 内测覆盖检查。")
    if args.action == "android" and args.mode == "release":
        if not all(os.environ.get(k) for k in SIGNING):
            raise ConfigError("Android 正式构建需要完整的发布签名配置。")
        if not Path(os.environ[SIGNING[0]]).is_absolute() or not Path(os.environ[SIGNING[0]]).is_file():
            raise ConfigError("发布签名文件路径无效。")
    name, number, revision = metadata()
    settings.update(LINGFER_BUILD_NAME=name, LINGFER_BUILD_NUMBER=number, LINGFER_GIT_SHA=revision,
                    LINGFER_INTERNAL_BUILD=str(args.mode == "candidate").lower())
    print(f"检查通过  {args.mode}  {name}+{number}  {revision[:10]}  剩余 {available} MB  "
          f"AI={'configured' if settings['APP_SECRET'] else 'offline'}  "
          f"auth={'configured' if settings['AUTH_BASE_URL'] else 'hidden'}  "
          f"dev={settings['LINGFER_DEV_CHANNEL']}", flush=True)
    return settings


def identifier(settings):
    return f"git-{settings['LINGFER_GIT_SHA']}-dev-{settings['LINGFER_DEV_CHANNEL']}"


def check_dictionary(read):
    base = "assets/lexicon/"
    expected = (ROOT / base / "manifest.json").read_bytes()
    if read(base + "manifest.json") != expected:
        raise ConfigError("安装包中的词典版本不符。")
    document = json.loads(expected)
    if document.get("version") != 1 or set(document.get("files", {})) != {
        "lexicon.db", "stopwords.txt", "LICENSE-ECDICT",
    }:
        raise ConfigError("离线词典清单无效。")
    for name, entry in document["files"].items():
        data = read(base + name)
        if len(data) != entry["bytes"] or hashlib.sha256(data).hexdigest() != entry["sha256"]:
            raise ConfigError("安装包中的离线词典、停用词或授权文件不完整。")


def check_catalog(read):
    check_dictionary(read)
    rows = json.loads((ROOT / "assets/books/booklist.json").read_text())
    for row in rows:
        if hashlib.sha256(read(row["bundledAsset"])).hexdigest() != row["sha256"]:
            raise ConfigError("安装包中书目资源缺失或摘要不符。")
    if read("assets/books/booklist.json") != (ROOT / "assets/books/booklist.json").read_bytes():
        raise ConfigError("安装包中的书目版本不符。")
    return len(rows)


def android_tools():
    sdk = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    if not sdk:
        properties = (ROOT / "android/local.properties").read_text()
        match = re.search(r"^sdk\.dir=(.*)$", properties, re.M)
        sdk = match[1].strip() if match else ""
    versions = [p for p in (Path(sdk) / "build-tools").glob("*") if (p / "aapt").is_file()]
    if not versions:
        raise ConfigError("找不到 Android SDK build-tools。")
    return max(versions, key=lambda p: tuple(map(int, re.findall(r"\d+", p.name))))


def check_android_ocr(entries, latin_only):
    """Assert actual ML Kit 16.0.1 assets, including shared CJK/Latin models."""
    names = set(entries)
    root = "assets/mlkit-google-ocr-models/"
    line = root + "gocr/gocr_models/line_recognition_legacy_mobile/"
    scripts = {"Latn", "Hani", "Jpan"}
    expected = {"Latn"} if latin_only else scripts
    for script in scripts:
        for model in ("conv_model.fb", "lstm_model.fb", "assets.extra/LabelMap.pb"):
            if (line + script + "_ctc/optical/" + model in names) != (script in expected):
                raise ConfigError("Android 离线识字模型与构建选项不符。")
    for lang in ("chinese", "japanese"):
        engine = root + f"taser_tflite_gocr{lang}_and_latin_mbv2_aksara_layout_gcn_mobile_engine.binarypb"
        if (engine in names) == latin_only:
            raise ConfigError("Android 识字引擎文件与构建选项不符。")


def verify_android(path, settings, sign):
    tools = android_tools()
    def inspect(*args):
        return subprocess.check_output([tools / "aapt", "dump", *args], text=True, stderr=subprocess.DEVNULL)
    badging = inspect("badging", path)
    expected = (f"package: name='com.wang.lingfer' versionCode='{settings['LINGFER_BUILD_NUMBER']}' "
                f"versionName='{settings['LINGFER_BUILD_NAME']}'")
    if expected not in badging or "application-debuggable" in badging:
        raise ConfigError("Android 应用标识、版本或调试状态不符。")
    if settings["LINGFER_INTERNAL_BUILD"] == "true" and "native-code: 'arm64-v8a'\n" not in badging:
        raise ConfigError("Android 内测包的 CPU 架构不符。")
    if identifier(settings) not in inspect("xmltree", path, "AndroidManifest.xml"):
        raise ConfigError("Android 包的提交标识或开发通道不符。")
    check = subprocess.run([tools / "apksigner", "verify", "--print-certs", path],
                           capture_output=True, text=True)
    if sign == "unsigned":
        if check.returncode == 0 or "DOES NOT VERIFY" not in check.stderr:
            raise ConfigError("本地包签名状态不符，或无法检查签名。")
    elif check.returncode or ("Android Debug" in check.stdout) != (sign == "legacy"):
        raise ConfigError("Android 签名验证失败或签名类型与构建目标不符。")
    with zipfile.ZipFile(path) as package:
        check_android_ocr((f.filename for f in package.infolist() if f.file_size > 0),
                          settings["LINGFER_LATIN_OCR_ONLY"] == "true")
        count = check_catalog(lambda name: package.read("assets/flutter_assets/" + name))
    return count


def verify_ios(path, settings):
    info = plistlib.loads((path / "Info.plist").read_bytes())
    expected = {
        "CFBundleIdentifier": "com.wang.yudu",
        "CFBundleShortVersionString": settings["LINGFER_BUILD_NAME"],
        "CFBundleVersion": settings["LINGFER_BUILD_NUMBER"],
        "LingferBuildID": identifier(settings),
        "LingferDevChannelEnabled": settings["LINGFER_DEV_CHANNEL"] == "true",
    }
    if any(info.get(key) != value for key, value in expected.items()):
        raise ConfigError("iOS 应用标识、构建版本、提交或开发通道不符。")
    assets = path / "Frameworks/App.framework/flutter_assets"
    return check_catalog(lambda name: (assets / name).read_bytes())


def redact(line, settings):
    # The Flutter/Xcode tools can report their full arguments on failures.
    for key, value in settings.items():
        if key in FIELDS and key not in ("LINGFER_DEV_CHANNEL", "LINGFER_LEARNING_SYNC") and value:
            line = line.replace(value, "[redacted]").replace(
                base64.b64encode(f"{key}={value}".encode()).decode(), "[redacted]")
    if re.search("DART_DEFINES=|dart-defines=|APP_SECRET=|DEEPSEEK_API_KEY=", line, re.I):
        return "[build flags omitted]\n"
    return line


def build(args, settings):
    if git("status", "--porcelain"):
        raise ConfigError("当前工作树有未提交修改，无法准确标记候选包的提交号。")
    env = dict(os.environ)
    for key in (*FIELDS, "DEEPSEEK_API_KEY", LEGACY):
        env.pop(key, None)
    if args.mode != "release" or args.action != "android":
        for key in SIGNING:
            env.pop(key, None)
    if args.legacy_android:
        env[LEGACY] = "true"
    if args.action == "android":
        command = ["flutter", "build", "apk"]
        if args.mode == "candidate":
            command.append("--target-platform=android-arm64")
    else:
        command = ["flutter", "build", "ios"]
        command.append("--config-only" if args.action == "ios-config" else "--no-codesign")
    with tempfile.TemporaryDirectory(prefix="lingfer-defines-") as temporary:
        config = Path(temporary) / "client.json"
        config.touch(mode=0o600)
        config.write_text(json.dumps(settings, ensure_ascii=False))
        command.extend(["--release", "--no-pub", f"--dart-define-from-file={config}"])
        with subprocess.Popen(command, cwd=ROOT, env=env, text=True, errors="replace",
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as child:
            for line in child.stdout:
                print(redact(line, settings), end="", flush=True)
            if child.wait():
                raise ConfigError("Flutter 构建未完成。")
    if args.action == "ios-config":
        return
    if git("rev-parse", "HEAD") != settings["LINGFER_GIT_SHA"] or git("status", "--porcelain"):
        raise ConfigError("构建期间源代码或提交号发生变化，请核实后重新构建。")
    if args.action == "android":
        path = ROOT / "build/app/outputs/flutter-apk/app-release.apk"
        sign = "release" if args.mode == "release" else ("legacy" if args.legacy_android else "unsigned")
        count = verify_android(path, settings, sign)
    else:
        path = ROOT / "build/ios/iphoneos/Runner.app"
        sign = "unsigned"
        count = verify_ios(path, settings)
    summary = {
        "platform": args.action, "commit": settings["LINGFER_GIT_SHA"],
        "version": settings["LINGFER_BUILD_NAME"], "build": settings["LINGFER_BUILD_NUMBER"],
        "channel": args.mode, "development": settings["LINGFER_DEV_CHANNEL"] == "true",
        "learning_sync_pilot": settings["LINGFER_LEARNING_SYNC"] == "true",
        "ai_configured": bool(settings["APP_SECRET"]), "auth_configured": bool(settings["AUTH_BASE_URL"]),
        "catalog_count": count, "signing": sign, "path": str(path.relative_to(ROOT)),
    }
    if args.action == "android":
        summary["ocr_models"] = ["Latn"] if args.latin_ocr_only else ["Latn", "Hani", "Jpan"]
        summary["apk_bytes"] = path.stat().st_size
    OUTPUT.mkdir(exist_ok=True, parents=True)
    (OUTPUT / f"{args.action}.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(f"产物核验通过  {args.action}  {sign}  {count} 本  {summary['path']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("action", choices=("check", "android", "ios", "ios-config"))
    parser.add_argument("--mode", choices=("candidate", "release"), default="release")
    parser.add_argument("--config", type=Path)
    parser.add_argument("--latin-ocr-only", action="store_true",
                        help="omit bundled Chinese and Japanese OCR in the smaller Android variant")
    parser.add_argument("--legacy-android", action="store_true",
                        help="only for a requested internal upgrade of previously debug-signed installations")
    args = parser.parse_args()
    settings = prepare(args)
    if args.action != "check":
        build(args, settings)


if __name__ == "__main__":
    try:
        main()
    except ConfigError as error:
        sys.exit(f"打包检查失败  {error}")
    except (OSError, KeyError, zipfile.BadZipFile, subprocess.SubprocessError, ValueError):
        sys.exit("构建工具或产物读取失败，请检查本机工具链和输出路径。")
