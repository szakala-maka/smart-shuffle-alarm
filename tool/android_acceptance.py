"""Exercise the real Android engine through a shell-protected debug-only seam.

Always pass a serial. Reboots are opt-in for dedicated CI devices. This does not
verify audible output on physical hardware; it verifies native playback events
and the alarm foreground service on the chosen emulator.
"""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import shlex
import subprocess
import time

PACKAGE = "org.smartshuffle.smart_shuffle_alarm"
parser = argparse.ArgumentParser()
parser.add_argument("--serial", required=True)
parser.add_argument("--apk", type=Path, required=True)
parser.add_argument("--reboot", action="store_true")
parser.add_argument("--output", type=Path, default=Path("build/qa/android-acceptance.json"))
args = parser.parse_args()
evidence = {"serial": args.serial, "startedAt": datetime.now(timezone.utc).isoformat(),
            "verificationLevel": "emulator-tested", "checks": []}


def adb(*arguments, check=True, timeout=120):
    result = subprocess.run(["adb", "-s", args.serial, *arguments], capture_output=True,
                            text=True, timeout=timeout)
    if check and result.returncode:
        raise RuntimeError(f"adb {arguments[0]} failed: {result.stderr} {result.stdout}")
    return result.stdout.strip()


def shell(*arguments, **kwargs):
    return adb("shell", shlex.join(str(a) for a in arguments), **kwargs)


def check(name, condition, details=None):
    evidence["checks"].append({"name": name, "passed": bool(condition), "details": details})
    print(f"{'PASS' if condition else 'FAIL'} {name}", flush=True)
    if not condition:
        raise AssertionError(name)


def state():
    return json.loads(shell("run-as", PACKAGE, "cat", "files/native_alarm_plan_v1.json"))


def fixture(command, payload=None, alarm_id="qa-alarm"):
    arguments = ["am", "broadcast", "--user", "0", "-a", PACKAGE + ".QA", "-n",
                 PACKAGE + "/.DebugAlarmFixtureReceiver", "--es", "command", command,
                 "--es", "alarmId", alarm_id]
    if payload is not None:
        arguments += ["--es", "payload", json.dumps(payload, separators=(",", ":"))]
    result = shell(*arguments)
    if "result=1" not in result:
        raise RuntimeError(f"Debug fixture {command} failed: {result}")
    return result


def plan(seconds=12, missing=False):
    at_ms = int(time.time() * 1000) + seconds * 1000
    at = datetime.fromtimestamp(at_ms / 1000, timezone.utc)
    recurrence = {"hour": at.hour, "minute": at.minute, "weekdays": [], "timeZone": "UTC",
                  "oneShotDate": at.date().isoformat()}
    entry = {"id": f"qa-alarm:{at_ms}", "alarmId": "qa-alarm", "fireAtMs": at_ms,
             "label": "Native acceptance", "soundUris": ["asset:///sounds/gentle.wav"],
             "snoozeMinutes": 1, "vibration": False,
             "snoozeSoundUris": [["asset:///sounds/bright.wav"]], "recurrence": recurrence}
    if missing:
        entry["soundUris"] = ["file:///definitely-missing-smart-shuffle.wav",
                               "asset:///sounds/gentle.wav"]
    return {"entries": [entry], "alarms": [{"id": "qa-alarm", "enabled": True,
              "label": "Native acceptance", "recurrence": recurrence}]}


def wait_for(predicate, timeout=45):
    deadline = time.monotonic() + timeout
    last = None
    while time.monotonic() < deadline:
        last = state()
        if predicate(last):
            return last
        time.sleep(0.75)
    raise TimeoutError(f"Native state condition timed out; active={last.get('active') if last else None}")


def played(snapshot):
    return [e for e in snapshot.get("events", []) if e.get("type") == "ring" and e.get("soundUri")]


try:
    check("APK exists", args.apk.is_file())
    adb("install", "-r", "-t", str(args.apk))
    api = int(shell("getprop", "ro.build.version.sdk"))
    evidence["api"] = api
    if api >= 33:
        shell("pm", "grant", PACKAGE, "android.permission.POST_NOTIFICATIONS")
    if api >= 31:
        shell("appops", "set", PACKAGE, "SCHEDULE_EXACT_ALARM", "allow")
    if api >= 34:
        shell("appops", "set", PACKAGE, "USE_FULL_SCREEN_INTENT", "allow")
    shell("am", "start", "-n", PACKAGE + "/.MainActivity")
    # Give Dart startup its first reconciliation before seeding isolated native data.
    time.sleep(10)
    fixture("schedule", {"entries": [], "alarms": []})
    before = len(played(state()))
    fixture("schedule", plan())
    check("Exact alarm registered with OS", PACKAGE in shell("dumpsys", "alarm"))
    shell("input", "keyevent", "KEYCODE_HOME")
    shell("am", "kill", PACKAGE)
    check("Process is killed before ring", not shell("pidof", PACKAGE, check=False))
    snapshot = wait_for(lambda s: len(played(s)) > before)
    check("Native playback while Dart process killed", bool(snapshot.get("active")))
    check("Foreground alarm playback service running", "AlarmPlaybackService" in
          shell("dumpsys", "activity", "services", PACKAGE))
    fixture("snooze")
    snapshot = state()
    pending = [e for e in snapshot.get("pending", []) if e.get("isSnooze")]
    check("Snooze persisted natively", len(pending) == 1 and not snapshot.get("active"))
    remaining = pending[0]["fireAtMs"] - int(time.time() * 1000)
    check("Snooze uses elapsed minute", 50000 < remaining <= 61000, remaining)
    # Consumed one-shots are disabled by Dart; in-flight snoozes must survive it.
    definitions = snapshot["alarms"]
    for definition in definitions:
        definition["enabled"] = False
    fixture("schedule", {"entries": [], "alarms": definitions})
    check("Disabled one-shot retains pending snooze", any(e.get("isSnooze") for e in state()["pending"]))
    snapshot = wait_for(lambda s: len(played(s)) >= before + 2, timeout=80)
    check("Snooze rings with its planned sound", played(snapshot)[-1]["soundUri"].endswith("bright.wav"))
    fixture("dismiss")
    check("Dismiss clears active playback", not state().get("active"))
    before = len(played(state()))
    fixture("schedule", plan(missing=True))
    snapshot = wait_for(lambda s: len(played(s)) > before)
    check("Missing primary file reaches fallback playback", played(snapshot)[-1]["soundUri"].endswith("gentle.wav"))
    check("Fallback event journaled", any(e.get("type") == "fallback" for e in snapshot.get("events", [])))
    fixture("dismiss")
    if args.reboot:
        before = len(played(state()))
        fixture("schedule", plan(seconds=120))
        adb("reboot")
        adb("wait-for-device", timeout=180)
        deadline = time.monotonic() + 180
        while shell("getprop", "sys.boot_completed", check=False) != "1":
            if time.monotonic() > deadline:
                raise TimeoutError("Reboot did not complete")
            time.sleep(1)
        shell("input", "keyevent", "KEYCODE_WAKEUP")
        shell("input", "keyevent", "KEYCODE_MENU")
        snapshot = wait_for(lambda s: len(played(s)) > before, timeout=160)
        check("Alarm rings after emulator reboot/unlock", bool(snapshot.get("active")))
        fixture("dismiss")
    evidence["result"] = "passed"
finally:
    try:
        fixture("dismiss")
        fixture("schedule", {"entries": [], "alarms": []})
        # Never clear another package, global logcat or shared emulator state.
        evidence["remainingPending"] = len(state().get("pending", []))
        if evidence.get("result") == "passed":
            shell("am", "start", "-n", PACKAGE + "/.MainActivity")
            time.sleep(5)
            screenshot = args.output.parent / "home.png"
            screenshot.parent.mkdir(parents=True, exist_ok=True)
            capture = subprocess.run(["adb", "-s", args.serial, "exec-out", "screencap", "-p"],
                                     capture_output=True, check=True)
            screenshot.write_bytes(capture.stdout)
            evidence["screenshot"] = str(screenshot)
    except Exception as cleanup_error:
        evidence["cleanupError"] = str(cleanup_error)
    evidence["finishedAt"] = datetime.now(timezone.utc).isoformat()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(evidence, indent=2))
    print(f"Evidence: {args.output.resolve()}", flush=True)
