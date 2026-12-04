"""Publish only pre-1.0 versions after all workflow dependencies succeed."""
from pathlib import Path
import hashlib
import os
import re
import subprocess

version = re.search(r"^version:\s*(\S+)", Path("pubspec.yaml").read_text(), re.M)[1]
tag = os.environ["RELEASE_TAG"]
if tag != "v" + version.split("+")[0]:
    raise SystemExit("Tag does not match pubspec version")
if not version.startswith("0."):
    raise SystemExit("Stable publication requires explicit human authorization")
directory = Path('artifacts')
debug = directory / f'smart-shuffle-alarm-android-debug-{version}.apk'
simulator = directory / f'smart-shuffle-alarm-ios-simulator-unsigned-{version}.zip'
pairs = [[directory / f'smart-shuffle-alarm-android-{variant}-{version}.{extension}'
          for extension in ('apk', 'aab')]
         for variant in ('release-signed', 'release-unsigned')]
pairs = [pair for pair in pairs if all(path.is_file() for path in pair)]
if not debug.is_file() or not simulator.is_file() or len(pairs) != 1:
    raise SystemExit("Expected debug APK, unsigned release APK/AAB, unsigned simulator ZIP")
assets = [debug, *pairs[0], simulator]
checksums = directory / 'SHA256SUMS.txt'
checksums.write_text(''.join(f'{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n'
                            for path in assets))
subprocess.run(["gh", "release", "create", tag, "--verify-tag", "--prerelease",
                "--generate-notes", "--title", f"Smart Shuffle Alarm {tag}",
                *[str(path) for path in assets], str(checksums)], check=True)
