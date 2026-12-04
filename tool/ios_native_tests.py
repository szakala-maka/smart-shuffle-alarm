"""Run RunnerTests on an available iOS 26+ CI simulator; requires macOS/Xcode."""
import json
from pathlib import Path
import re
import subprocess

inventory = json.loads(subprocess.check_output(
    ["xcrun", "simctl", "list", "devices", "available", "--json"], text=True))
candidates = []
for runtime, devices in inventory["devices"].items():
    version = re.search(r"\.iOS-(\d+)-(\d+)", runtime)
    if not version or int(version[1]) < 26:
        continue
    for device in devices:
        if device.get("isAvailable") and device["name"].startswith("iPhone"):
            candidates.append(((int(version[1]), int(version[2])), device["udid"]))
if not candidates:
    raise SystemExit("RunnerTests requires an available iPhone simulator with iOS 26+")
simulator = max(candidates)[1]
result = Path("build/qa/ios-native-tests.xcresult")
result.parent.mkdir(parents=True, exist_ok=True)
subprocess.run([
    "xcodebuild", "-workspace", "ios/Runner.xcworkspace", "-scheme", "Runner",
    "-destination", f"platform=iOS Simulator,id={simulator}",
    "-only-testing:RunnerTests", "-resultBundlePath", str(result.resolve()),
    "CODE_SIGNING_ALLOWED=NO", "test",
], check=True)
