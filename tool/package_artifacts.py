"""Give build artifacts unambiguous platform, signing and version names."""
from pathlib import Path
import os
import re
import shutil
import sys

root = Path(__file__).resolve().parents[1]
version = re.search(r"^version:\s*(\S+)", (root / "pubspec.yaml").read_text(), re.M)[1]
destination = root / "build" / "release-assets"
destination.mkdir(parents=True, exist_ok=True)
if sys.argv[1] == "android":
    release_variant = "release-signed" if all(os.environ.get(key) for key in (
        "ANDROID_KEYSTORE_PATH", "ANDROID_KEYSTORE_PASSWORD", "ANDROID_KEY_ALIAS",
        "ANDROID_KEY_PASSWORD")) else "release-unsigned"
    for variant, source, ext in [
        ("debug", "build/app/outputs/flutter-apk/app-debug.apk", "apk"),
        (release_variant, "build/app/outputs/flutter-apk/app-release.apk", "apk"),
        (release_variant, "build/app/outputs/bundle/release/app-release.aab", "aab"),
    ]:
        path = root / source
        if not path.is_file():
            raise SystemExit(f"Missing expected build artifact: {source}")
        shutil.copy2(path, destination / f"smart-shuffle-alarm-android-{variant}-{version}.{ext}")
elif sys.argv[1] == "ios":
    source = root / "build" / "ios" / "iphonesimulator" / "Runner.app"
    if not source.is_dir():
        raise SystemExit("Simulator app missing; this is never a distributable IPA.")
    shutil.make_archive(str(destination / f"smart-shuffle-alarm-ios-simulator-unsigned-{version}"),
                        "zip", source.parent, source.name)
else:
    raise SystemExit("Usage: package_artifacts.py android|ios")
