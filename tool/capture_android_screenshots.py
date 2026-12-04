"""Capture real app screens through semantic readiness on an explicit emulator."""
import argparse
from pathlib import Path
import re
import shlex
import subprocess
import time
import xml.etree.ElementTree as ET

parser = argparse.ArgumentParser()
parser.add_argument("--serial", required=True)
parser.add_argument("--apk", type=Path, required=True)
parser.add_argument("--grant-permissions", action="store_true",
                    help="Grant this test app's alarm/notification permissions before capture")
parser.add_argument("--output", type=Path, default=Path("docs/screenshots"))
args = parser.parse_args()
package = "org.smartshuffle.smart_shuffle_alarm"
dump_path = "/data/local/tmp/smart-shuffle-screenshots.xml"


def adb(*arguments, binary=False):
    result = subprocess.run(["adb", "-s", args.serial, *arguments], capture_output=True,
                            check=True, timeout=30)
    return result.stdout if binary else result.stdout.decode().strip()


def shell(*arguments):
    return adb("shell", shlex.join(str(a) for a in arguments))


def ready(label):
    deadline = time.monotonic() + 120
    last_error = None
    while time.monotonic() < deadline:
        try:
            # UIAutomator can return success without writing XML during a
            # transition. Never accept a stale dump from the previous screen.
            shell("rm", "-f", dump_path)
            shell("uiautomator", "dump", dump_path)
            root = ET.fromstring(shell("cat", dump_path))
            nodes = [n for n in root.iter("node") if n.get("package") == package]
            matches = [n for n in nodes if any(label in n.get(key, "")
                       for key in ("text", "content-desc"))]
            if matches:
                return matches[0]
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired, ET.ParseError) as error:
            last_error = error
        time.sleep(.5)
    raise TimeoutError(f"App label did not appear: {label}; last dump error: {last_error}")


def tap(label):
    node = ready(label)
    left, top, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
    shell("input", "tap", (left + right) // 2, (top + bottom) // 2)


def capture(name, label):
    ready(label)
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / name).write_bytes(adb("exec-out", "screencap", "-p", binary=True))
    print(f"Captured {name}", flush=True)


try:
    adb("install", "-r", "-t", str(args.apk))
    if args.grant_permissions:
        api = int(shell("getprop", "ro.build.version.sdk"))
        if api >= 31:
            shell("appops", "set", package, "SCHEDULE_EXACT_ALARM", "allow")
        if api >= 33:
            shell("pm", "grant", package, "android.permission.POST_NOTIFICATIONS")
        if api >= 34:
            shell("appops", "set", package, "USE_FULL_SCREEN_INTENT", "allow")
    shell("am", "start", "-W", "-n", package + "/.MainActivity")
    capture("alarms-light.png", "Your alarms")
    tap("Sounds")
    capture("sounds-light.png", "Import sound")
    tap("Alarms")
    tap("Add alarm")
    capture("alarm-editor-light.png", "Save alarm")
    shell("input", "keyevent", "KEYCODE_BACK")
    ready("Your alarms")
finally:
    shell("rm", "-f", dump_path)
