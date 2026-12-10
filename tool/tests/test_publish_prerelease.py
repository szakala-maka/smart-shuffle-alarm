"""Publication must never silently fall back to unsigned Android artifacts."""
from contextlib import contextmanager
import hashlib
import os
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "publish_prerelease.py"


@contextmanager
def release_files(*, version="0.1.0+1", tag="v0.1.0", variants=("signed",)):
    previous = Path.cwd()
    with tempfile.TemporaryDirectory() as temporary:
        root = Path(temporary)
        (root / "pubspec.yaml").write_text(f"version: {version}\n")
        artifacts = root / "artifacts"
        artifacts.mkdir()
        names = [f"smart-shuffle-alarm-android-debug-{version}.apk",
                 f"smart-shuffle-alarm-ios-simulator-unsigned-{version}.zip"]
        names.extend(f"smart-shuffle-alarm-android-release-{variant}-{version}.{extension}"
                     for variant in variants for extension in ("apk", "aab"))
        for name in names:
            (artifacts / name).write_bytes(name.encode())
        try:
            os.chdir(root)
            with patch.dict(os.environ, {"RELEASE_TAG": tag}), patch("subprocess.run") as publish:
                yield artifacts, publish
        finally:
            os.chdir(previous)


class PrereleaseSigningTests(unittest.TestCase):
    def test_signed_release_publishes_only_four_applications_and_correct_hashes(self):
        with release_files() as (artifacts, publish):
            runpy.run_path(str(SCRIPT))
            publish.assert_called_once()
            arguments = publish.call_args.args[0]
            self.assertEqual(arguments[:4], ["gh", "release", "create", "v0.1.0"])
            self.assertIn("--prerelease", arguments)
            self.assertIn("--verify-tag", arguments)
            self.assertTrue(publish.call_args.kwargs["check"])
            checksums = (artifacts / "SHA256SUMS.txt").read_text().splitlines()
            self.assertEqual(len(checksums), 4)
            expected = {path.name for path in artifacts.iterdir() if path.name != "SHA256SUMS.txt"}
            recorded = set()
            for line in checksums:
                digest, name = line.split("  ", 1)
                self.assertEqual(digest, hashlib.sha256((artifacts / name).read_bytes()).hexdigest())
                self.assertIn(str(Path("artifacts") / name), arguments)
                recorded.add(name)
            self.assertEqual(recorded, expected)

    def test_unsigned_release_is_rejected_without_publication_or_checksums(self):
        with release_files(variants=("unsigned",)) as (artifacts, publish):
            with self.assertRaisesRegex(SystemExit, "Signed Android release APK/AAB"):
                runpy.run_path(str(SCRIPT))
            publish.assert_not_called()
            self.assertFalse((artifacts / "SHA256SUMS.txt").exists())

    def test_mixed_signing_variants_are_rejected(self):
        with release_files(variants=("signed", "unsigned")) as (_, publish):
            with self.assertRaises(SystemExit):
                runpy.run_path(str(SCRIPT))
            publish.assert_not_called()

    def test_missing_signed_apk_or_bundle_is_rejected(self):
        for extension in ("apk", "aab"):
            with self.subTest(extension=extension), release_files() as (artifacts, publish):
                (artifacts / f"smart-shuffle-alarm-android-release-signed-0.1.0+1.{extension}").unlink()
                with self.assertRaises(SystemExit):
                    runpy.run_path(str(SCRIPT))
                publish.assert_not_called()

    def test_missing_debug_or_simulator_artifact_is_rejected(self):
        for variant, extension in (("android-debug", "apk"), ("ios-simulator-unsigned", "zip")):
            with self.subTest(variant=variant), release_files() as (artifacts, publish):
                (artifacts / f"smart-shuffle-alarm-{variant}-0.1.0+1.{extension}").unlink()
                with self.assertRaises(SystemExit):
                    runpy.run_path(str(SCRIPT))
                publish.assert_not_called()

    def test_mismatched_tag_is_rejected(self):
        with release_files(tag="v0.1.1") as (_, publish):
            with self.assertRaisesRegex(SystemExit, "Tag does not match"):
                runpy.run_path(str(SCRIPT))
            publish.assert_not_called()

    def test_stable_publication_still_requires_explicit_authorization(self):
        with release_files(version="1.0.0+1", tag="v1.0.0") as (_, publish):
            with self.assertRaisesRegex(SystemExit, "Stable publication requires explicit"):
                runpy.run_path(str(SCRIPT))
            publish.assert_not_called()


if __name__ == "__main__":
    unittest.main()
