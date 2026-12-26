"""Synthetic preflight checks. Never read local configuration or signing files."""
import base64
import os
import plistlib
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import mobile_build as build


class MobilePreflight(unittest.TestCase):
    def setUp(self):
        self.live = dict(DEEPSEEK_PROXY_URL=build.PROXY, APP_SECRET="example-client-only", AUTH_BASE_URL=build.AUTH)

    def test_both_packages_must_retain_dictionary_stopwords_and_license(self):
        def read(name):
            return (build.ROOT / name).read_bytes()

        build.check_dictionary(read)
        for suffix in ("manifest.json", "lexicon.db", "stopwords.txt", "LICENSE-ECDICT"):
            with self.subTest(suffix=suffix), self.assertRaises(build.ConfigError):
                build.check_dictionary(
                    lambda path: read(path)[:-1] if path.endswith(suffix) else read(path)
                )

    def test_candidate_can_be_offline_but_partial_and_release_cannot(self):
        self.assertEqual(build.validate({}, "candidate", False)["APP_SECRET"], "")
        for mode in ("release", "candidate"):
            for key in ("APP_SECRET", "DEEPSEEK_PROXY_URL"):
                with self.assertRaises(build.ConfigError):
                    build.validate({**self.live, key: ""}, mode, False)
        with self.assertRaises(build.ConfigError):
            build.validate({}, "release", False)

    def test_sync_is_an_explicit_pilot_that_requires_accounts(self):
        entry = {"LINGFER_LEARNING_SYNC": True}
        self.assertEqual(build.validate({}, "candidate", False)["LINGFER_LEARNING_SYNC"], "false")
        with self.assertRaises(build.ConfigError):
            build.validate(entry, "candidate", False)
        with self.assertRaises(build.ConfigError):
            build.validate({**self.live, **entry}, "release", True)
        self.assertEqual(build.validate({**self.live, **entry}, "candidate", True)["LINGFER_LEARNING_SYNC"], "true")

    def test_release_cannot_enable_developer_tools_or_mirror(self):
        for key, value in (("LINGFER_DEV_CHANNEL", True), ("LINGFER_DEV_CHANNEL", "1"),
                           ("LINGFER_CATALOG_BASE_URL", "https://example.invalid/")):
            with self.assertRaises(build.ConfigError):
                build.validate({**self.live, key: value}, "release", True)
        configured = build.validate({**self.live, "LINGFER_DEV_CHANNEL": True}, "candidate", True)
        self.assertEqual(configured["LINGFER_DEV_CHANNEL"], "true")

    def test_invalid_and_secret_bearing_urls_have_redacted_errors(self):
        for url in ("http://example.invalid", "https://secrets@example.invalid", "https://example.invalid:bad/",
                    "https://example.invalid/?access=secrets", "https://example.invalid/#secrets",
                    "https://example.invalid/ \n"):
            for key in ("AUTH_BASE_URL", "DEEPSEEK_PROXY_URL"):
                with self.assertRaises(build.ConfigError) as failure:
                    build.validate({**self.live, key: url}, "candidate", True)
                self.assertNotIn("secrets", str(failure.exception))
        with self.assertRaises(build.ConfigError):
            build.validate({**self.live, "DEEPSEEK_PROXY_URL": build.PROXY + "/"}, "candidate", True)

    def test_unknown_fields_and_server_credentials_are_rejected(self):
        for override in ({"DEEPSEEK_API_KEY": "not-for-app"}, {"APP_SECRET": "sk-EXAMPLE"},
                         {"APP_SECRET": "contains a space"}, {"APP_SECRET": "YOUR-CLIENT-ACCESS-TOKEN"},
                         {"APP_SECRET": "same-server-key"}, {"APP_SECRET": 42}):
            with self.assertRaises(build.ConfigError):
                build.validate({**self.live, **override}, "candidate", True, "same-server-key")
        with tempfile.TemporaryDirectory() as temp:
            file = Path(temp) / "configuration.json"
            file.write_text('{"APP_SECRET": "a", "APP_SECRET": "b"}')
            with self.assertRaises(build.ConfigError):
                build.load_config(file)

    def test_android_ocr_checks_models_and_runners_in_both_variants(self):
        root = "assets/mlkit-google-ocr-models/"
        line = root + "gocr/gocr_models/line_recognition_legacy_mobile/"
        def assets(script):
            return {line + script + "_ctc/optical/" + file for file in
                    ("conv_model.fb", "lstm_model.fb", "assets.extra/LabelMap.pb")}
        engines = {root + f"taser_tflite_gocr{lang}_and_latin_mbv2_aksara_layout_gcn_mobile_engine.binarypb"
                   for lang in ("chinese", "japanese")}
        small = assets("Latn")
        large = small | assets("Hani") | assets("Jpan") | engines
        build.check_android_ocr(small, True)
        build.check_android_ocr(large, False)
        for missing in large:
            with self.assertRaises(build.ConfigError):
                build.check_android_ocr(large - {missing}, False)
        with self.assertRaises(build.ConfigError):
            build.check_android_ocr(large, True)

    def test_wrapper_never_echoes_secrets(self):
        sample = "only-a-synthetic-credential"
        env = {"PATH": os.environ["PATH"], "MIN_FREE_DISK_MB": "0", **self.live, "APP_SECRET": sample}
        tool = [sys.executable, "-B", "tool/mobile_build.py", "check", "--mode=candidate"]
        for key, value, expected in [
            ("AUTH_BASE_URL", build.AUTH, 0), ("AUTH_BASE_URL", f"https://{sample}@example.invalid", 1),
            ("DEEPSEEK_PROXY_URL", f"https://example.invalid/?token={sample}", 1),
            ("DEEPSEEK_API_KEY", sample, 1)]:
            output = subprocess.run(tool, env={**env, key:value}, cwd=build.ROOT, text=True, capture_output=True)
            self.assertEqual(output.returncode, expected)
            self.assertNotIn(sample, output.stdout + output.stderr)
        key = self.live["APP_SECRET"]
        encoded = base64.b64encode(f"APP_SECRET={key}".encode()).decode()
        self.assertNotIn(encoded, build.redact(encoded, self.live))
        self.assertNotIn(key, build.redact(key, self.live))

    @unittest.skipUnless(sys.platform == "darwin", "requires the Xcode host tools")
    def test_ios_embeds_only_public_metadata_and_resets_on_next_build(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "Info.plist"
            path.write_bytes(plistlib.dumps({}))
            env = {"PATH": os.environ["PATH"], "TARGET_BUILD_DIR": folder, "INFOPLIST_PATH": path.name}
            for internal in (True, False):
                values = dict(self.live)
                if internal:
                    values.update(LINGFER_DEV_CHANNEL="true", LINGFER_GIT_SHA="fedcba987654")
                env["DART_DEFINES"] = ",".join(
                    base64.b64encode(f"{key}={value}".encode()).decode() for key, value in values.items())
                out = subprocess.run(["sh", "tool/ios_metadata.sh"], cwd=build.ROOT, env=env,
                                     check=True, text=True, capture_output=True)
                self.assertNotIn(self.live["APP_SECRET"], out.stdout + out.stderr + path.read_text())
                self.assertEqual(plistlib.loads(path.read_bytes()), {
                    "LingferBuildID": "git-fedcba987654-dev-true" if internal else "git-unknown-dev-false",
                    "LingferDevChannelEnabled": internal,
                })


if __name__ == "__main__":
    unittest.main()
