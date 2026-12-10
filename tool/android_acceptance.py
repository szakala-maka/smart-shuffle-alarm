"""Exercise the real Android engine through a shell-protected debug-only seam.

Always pass a serial. Reboots are opt-in for dedicated CI devices. This does not
verify audible output on physical hardware; it verifies native playback events
and the alarm foreground service on the chosen emulator.
"""
import argparse
import copy
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tempfile
import time
import xml.etree.ElementTree as ET
import zipfile

from android_audio_policy import await_audio_policy, evaluate_audio_policy
from android_adb_readiness import ensure_adb_root
from android_keyguard_readiness import await_pin_entry

PACKAGE = "org.smartshuffle.smart_shuffle_alarm"
PLAN_PATH = f"/data/user_de/0/{PACKAGE}/files/native_alarm_plan_v1.json"
CUSTOM_PATH = f"/data/user/0/{PACKAGE}/files/qa-direct-boot.wav"
# An intentionally public test credential, used only on explicitly disposable CI AVDs.
TEST_PIN = "739126"
parser = argparse.ArgumentParser()
parser.add_argument("--serial", required=True)
parser.add_argument("--apk", type=Path, required=True)
parser.add_argument("--reboot", action="store_true")
parser.add_argument("--direct-boot", action="store_true",
                    help="Reboot with a temporary PIN; verify playback before first unlock")
parser.add_argument("--disposable-ci", action="store_true",
                    help="Authorize reboot/PIN changes on this disposable CI emulator only")
parser.add_argument("--output", type=Path, default=Path("build/qa/android-acceptance.json"))
args = parser.parse_args()
if (args.reboot or args.direct_boot) and not (
        args.disposable_ci and os.environ.get("CI", "").lower() == "true"):
    parser.error("--reboot/--direct-boot require --disposable-ci and CI=true")
evidence = {"serial": args.serial, "startedAt": datetime.now(timezone.utc).isoformat(),
            "verificationLevel": "emulator-tested", "checks": [],
            "requested": {"reboot": args.reboot, "directBoot": args.direct_boot}}
fixture_template = None
scenario_number = 0
current_alarm_id = "qa-alarm"
root_state_reads = False
credential_may_exist = False
installed = False
custom_file_created = False
device_temp = "/data/local/tmp/smart-shuffle-qa-direct-boot.wav"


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


def check_audio_policy(phase):
    if evidence.get("api", 0) < 37:
        return
    # API37 can silently suppress a background player even after start() returns.
    # Retain framework evidence before each reboot clears the previous log buffer.
    args.output.parent.mkdir(parents=True, exist_ok=True)
    packages = shell("cmd", "package", "list", "packages", "--user", "0", "-U", PACKAGE)
    match = re.search(rf"^package:{re.escape(PACKAGE)} uid:(\d+)\s*$", packages, re.M)
    if not match:
        raise RuntimeError(f"Cannot identify alarm playback UID: {packages}")
    native = state()
    active = [entry for entry in native.get("active", []) if entry.get("alarmId") == current_alarm_id]
    if len(active) != 1 or len(native.get("active", [])) != 1:
        raise RuntimeError("Audio observation requires exactly the expected active alarm")
    offset = re.fullmatch(r"([+-])(\d{2})(\d{2})", shell("date", "+%z"))
    if not offset:
        raise RuntimeError("Cannot interpret native audio diagnostic timezone")
    offset_minutes = (int(offset[2]) * 60 + int(offset[3])) * (1 if offset[1] == "+" else -1)
    stopped_context = {"currentStartMs": active[0]["fireAtMs"],
                       "offsetMinutes": offset_minutes, "events": native.get("events", [])}
    transcript = []

    def observe():
        dump = shell("dumpsys", "audio", timeout=5)
        logs = adb("logcat", "-d", "-v", "epoch", "-s", "AudioHardening:*", timeout=5)
        transcript.append(f"Observation {len(transcript) + 1}\n{dump}\n{logs}")
        (args.output.parent / f"audio-policy-{phase}.txt").write_text(
            "\n\n".join(transcript), encoding="utf-8")
        return evaluate_audio_policy(dump, logs, PACKAGE, int(match.group(1)), stopped_context)

    observation = await_audio_policy(observe)
    check(f"API37 alarm audio has no hardening rejection ({phase})",
          observation["passed"], observation)


def state():
    # run-as normally chdirs into CE storage and can fail before first unlock.
    # Only the explicitly disposable, rooted CI scenario uses a root DP read.
    raw = shell("cat", PLAN_PATH) if root_state_reads else shell("run-as", PACKAGE, "cat", PLAN_PATH)
    return json.loads(raw)


def status(command="status"):
    result = fixture(command)
    match = re.search(r'data="(.*)"(?:, extras:.*)?$', result, re.MULTILINE)
    if not match:
        raise RuntimeError(f"Missing JSON fixture status: {result}")
    return json.loads(match.group(1))


def start_ready(allow_active=False):
    """Wait for real Flutter semantics; am start completion alone includes splash."""
    result = shell("am", "start", "-W", "-n", PACKAGE + "/.MainActivity")
    # ActivityManager can time out waiting for the first debug Flutter frame
    # while the launched process continues starting. Observe that same launch.
    if "Error:" in result or not any(value in result for value in ("Status: ok", "Status: timeout")):
        raise RuntimeError(f"Activity launch failed: {result}")
    deadline = time.monotonic() + 120
    last_error = None
    while time.monotonic() < deadline:
        try:
            shell("uiautomator", "dump", "/data/local/tmp/smart-shuffle-qa-ui.xml", timeout=15)
            raw = shell("cat", "/data/local/tmp/smart-shuffle-qa-ui.xml")
            nodes = ET.fromstring(raw).iter("node")
            labels = [node.get(key, "") for node in nodes for key in ("text", "content-desc")
                      if node.get("package") == PACKAGE]
            home_ready = any("Alarm list" in label for label in labels)
            active_ready = allow_active and any(
                label.strip() in ("Dismiss", "Dismiss alarm") for label in labels)
            if home_ready or active_ready:
                args.output.parent.mkdir(parents=True, exist_ok=True)
                (args.output.parent / "home-ui.xml").write_text(raw, encoding="utf-8")
                return
        except (RuntimeError, ET.ParseError, subprocess.TimeoutExpired) as error:
            last_error = str(error)
        time.sleep(0.5)
    raise TimeoutError(f"Flutter home semantics did not become ready: {last_error}")


def user_state():
    users = shell("dumpsys", "user")
    # Restrict the match to user 0, not another profile's State line.
    match = re.search(r"UserInfo\{0:[^\n]*\n(?:(?!\s*UserInfo\{)[\s\S])*?State:\s*(\w+)", users)
    if not match:
        raise RuntimeError(f"Cannot determine user 0 lock state: {users}")
    return match.group(1), users


def await_user(expected, timeout=120):
    deadline = time.monotonic() + timeout
    last = None
    while time.monotonic() < deadline:
        try:
            last, dump = user_state()
            if last == expected:
                return dump
        except (RuntimeError, subprocess.TimeoutExpired) as error:
            # adb can reconnect before system_server exposes the user service.
            last = str(error)
        time.sleep(1)
    raise TimeoutError(f"User 0 did not reach {expected}: {last}")


def unlock_test_user(phase="scenario"):
    # Leave any show-when-locked native alarm activity before opening the bouncer.
    shell("input", "keyevent", "KEYCODE_HOME")
    shell("input", "keyevent", "KEYCODE_WAKEUP")
    size = shell("wm", "size")
    sizes = re.findall(r"(\d+)x(\d+)", size)
    if not sizes:
        raise RuntimeError(f"Cannot determine lock screen size: {size}")
    width, height = map(int, sizes[-1])

    def save_ui(raw):
        args.output.parent.mkdir(parents=True, exist_ok=True)
        (args.output.parent / f"keyguard-ui-{phase}.xml").write_text(raw, encoding="utf-8")

    readiness = await_pin_entry(shell, width, height, on_ui=save_ui)
    evidence.setdefault("keyguardReadiness", []).append({"phase": phase, **readiness})
    shell("input", "text", TEST_PIN)
    shell("input", "keyevent", "KEYCODE_ENTER")
    return await_user("RUNNING_UNLOCKED", timeout=45)


def reboot_device():
    adb("reboot")
    adb("wait-for-device", timeout=180)


def enable_ci_root():
    # adbd's service.adb.root setting need not survive a reboot.
    attempts = ensure_adb_root(adb)
    evidence.setdefault("adbRootAttempts", []).append(attempts)
    check("Disposable AVD provides root for pre-unlock DP evidence", shell("id", "-u") == "0")


def seed_custom_sound():
    global custom_file_created
    with zipfile.ZipFile(args.apk) as archive, tempfile.TemporaryDirectory() as temporary:
        source = Path(temporary) / "custom.wav"
        source.write_bytes(archive.read("assets/flutter_assets/assets/sounds/gentle.wav"))
        adb("push", str(source), device_temp)
    shell("run-as", PACKAGE, "cp", device_temp, CUSTOM_PATH)
    custom_file_created = True
    shell("rm", "-f", device_temp)


def custom_plan(seconds=20):
    payload = plan(seconds=seconds)
    entry = payload["entries"][0]
    uri = "file://" + CUSTOM_PATH
    entry["soundUris"] = [uri]
    program = entry["selectionProgram"]
    program["initialSoundUris"] = [uri]
    for choice in program["choices"]:
        choice["soundUris"] = [uri]
    return payload


def fixture(command, payload=None, alarm_id=None):
    alarm_id = alarm_id or current_alarm_id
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
    global scenario_number, current_alarm_id
    scenario_number += 1
    current_alarm_id = f"qa-alarm-{scenario_number}"
    at_ms = int(time.time() * 1000) + seconds * 1000
    at = datetime.fromtimestamp(at_ms / 1000, timezone.utc)
    recurrence = {"hour": at.hour, "minute": at.minute, "weekdays": [], "timeZone": "UTC",
                  "oneShotDate": at.date().isoformat()}
    payload = copy.deepcopy(fixture_template)
    entry = payload["entries"][0]
    entry.update(id=f"{current_alarm_id}:{at_ms}", alarmId=current_alarm_id,
                 fireAtMs=at_ms, recurrence=recurrence)
    program = entry["selectionProgram"]
    program["id"] = f"{current_alarm_id}:program:{at_ms}"
    if missing:
        entry["soundUris"] = ["file:///definitely-missing-smart-shuffle.wav",
                               "asset:///sounds/gentle.wav"]
        program["choices"][0]["soundUris"] = list(entry["soundUris"])
    payload["alarms"][0].update(id=current_alarm_id, recurrence=recurrence,
                                 selectionProgram=program)
    return payload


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
    dart = shutil.which("dart") or "dart"
    if str(dart).lower().endswith((".bat", ".cmd")):
        sdk_dart = Path(dart).parent / "cache/dart-sdk/bin/dart.exe"
        if sdk_dart.is_file():
            dart = str(sdk_dart)
    generated = subprocess.run([dart, "run", "tool/native_fixture.dart"],
                               capture_output=True, text=True, timeout=90, check=True)
    fixture_template = json.loads(generated.stdout)
    check("Native fixtures use the Dart planner selection program",
          len(fixture_template["entries"][0]["selectionProgram"]["choices"]) == 16)
    if args.reboot or args.direct_boot:
        check("Reboot target is an explicitly disposable CI emulator",
              args.serial.startswith("emulator-") and
              shell("getprop", "ro.kernel.qemu") == "1")
    adb("install", "-r", "-t", str(args.apk))
    installed = True
    api = int(shell("getprop", "ro.build.version.sdk"))
    evidence["api"] = api
    if api >= 33:
        shell("pm", "grant", PACKAGE, "android.permission.POST_NOTIFICATIONS")
    if 31 <= api <= 32:
        shell("appops", "set", PACKAGE, "SCHEDULE_EXACT_ALARM", "allow")
    if api >= 34:
        shell("appops", "set", PACKAGE, "USE_FULL_SCREEN_INTENT", "allow")
    start_ready()
    capabilities = status()
    evidence["nativeStatus"] = capabilities
    check("Native status declares device-protected Direct Boot support",
          capabilities.get("planStorage") == "device_protected" and
          capabilities.get("directBootSupported") is True and
          capabilities.get("requiresFirstUnlockAfterBoot") is False and
          capabilities.get("customSoundsRequireFirstUnlock") is True)
    check("Native status honestly declares force-stop unsupported",
          capabilities.get("forceStopSupported") is False)
    fixture("schedule", {"entries": [], "alarms": []})
    widget = status("widget")
    evidence["widgetRendering"] = widget
    check("Three native home widgets are registered and RemoteViews render in 24 configurations",
          widget.get("providerFound") is True and len(widget.get("providers", [])) == 3 and
          len(widget.get("rendered", [])) == 24 and
          {case.get("variant") for case in widget["rendered"]} == {"CLOCK", "NEXT_ALARM", "CLOCK_AND_ALARM"} and
          set(widget.get("alarmStates", [])) == {"NONE", "NEXT", "SNOOZED", "RINGING", "NOT_SCHEDULED"} and
          widget.get("model") == "NONE", widget)
    if 31 <= api <= 32:
        shell("appops", "set", PACKAGE, "SCHEDULE_EXACT_ALARM", "deny")
        fixture("schedule", plan(seconds=90))
        denied = status()
        check("Revoked exact-alarm access keeps a pending plan and reports failure",
              denied.get("exactAlarms") is False and denied.get("pendingCount", 0) > 0 and
              bool(denied.get("schedulingErrors")), denied.get("schedulingErrors"))
        shell("appops", "set", PACKAGE, "SCHEDULE_EXACT_ALARM", "allow")
        fixture("reconcile")
        check("Granting exact-alarm access reconciles native registration",
              status().get("exactAlarms") is True and PACKAGE in shell("dumpsys", "alarm"))
        fixture("schedule", {"entries": [], "alarms": []})
    elif api >= 33:
        # USE_EXACT_ALARM is a normal install-time permission for this alarm clock.
        # Denying the legacy special-access app-op must not silently disable it.
        shell("appops", "set", PACKAGE, "SCHEDULE_EXACT_ALARM", "deny")
        fixture("schedule", plan(seconds=90))
        granted = status()
        check("Dedicated alarm permission schedules without legacy special access",
              granted.get("exactAlarmPermission") == "use_exact_alarm" and
              granted.get("exactAlarms") is True and
              granted.get("scheduledAlarmCount", 0) > 0 and
              not granted.get("schedulingErrors"))
        fixture("schedule", {"entries": [], "alarms": []})
    if api >= 33:
        shell("pm", "revoke", PACKAGE, "android.permission.POST_NOTIFICATIONS")
        check("Revoked notification permission is reported",
              status().get("notificationPermission") is False)
        shell("pm", "grant", PACKAGE, "android.permission.POST_NOTIFICATIONS")
        check("Granted notification permission is reported",
              status().get("notificationPermission") is True)
    # Permission revocation may terminate the package process.
    start_ready()
    for location in ("foreground", "background"):
        if location == "background":
            shell("input", "keyevent", "KEYCODE_HOME")
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                activities = shell("dumpsys", "activity", "activities")
                if not any(PACKAGE in line for line in activities.splitlines()
                           if "mResumedActivity" in line or "topResumedActivity" in line):
                    break
                time.sleep(0.25)
        before = len(played(state()))
        fixture("schedule", plan(seconds=15))
        activities = shell("dumpsys", "activity", "activities")
        resumed = "\n".join(line for line in activities.splitlines()
                            if any(key in line for key in
                                   ("mResumedActivity", "topResumedActivity", "mFocusedActivity")))
        check(f"App is {location} before ring", bool(resumed) and
              ((PACKAGE in resumed) == (location == "foreground")), resumed)
        snapshot = wait_for(lambda s: len(played(s)) > before)
        check(f"Real native playback with app {location}", bool(snapshot.get("active")))
        check_audio_policy(f"{location}-ring")
        # Keep Flutter paused when the native alarm activity finishes, avoiding
        # a lifecycle reconciliation racing the next isolated native fixture.
        shell("input", "keyevent", "KEYCODE_HOME")
        fixture("dismiss")
    # Force-stop is different from ordinary process death: Android cancels alarms
    # and suppresses receivers until the user explicitly launches the app again.
    payload = plan(seconds=15)
    trigger = payload["entries"][0]["fireAtMs"]
    before = len(played(state()))
    fixture("schedule", payload)
    shell("am", "force-stop", "--user", "0", PACKAGE)
    package_dump = shell("dumpsys", "package", PACKAGE)
    user_line = next((line for line in package_dump.splitlines() if "User 0:" in line), "")
    check("Android marks force-stopped package stopped", "stopped=true" in user_line, user_line)
    while int(time.time() * 1000) < trigger + 8000:
        snapshot = state()  # Read only; never broadcast/relaunch during suppression.
        check_no_ring = len(played(snapshot)) == before and not snapshot.get("active")
        if not check_no_ring:
            check("Force-stop suppresses alarm playback", False, snapshot)
        time.sleep(0.75)
    snapshot = state()
    package_dump = shell("dumpsys", "package", PACKAGE)
    user_line = next((line for line in package_dump.splitlines() if "User 0:" in line), "")
    check("Package stays force-stopped throughout suppression window", "stopped=true" in user_line, user_line)
    check("Force-stop suppresses alarm playback through trigger plus eight seconds",
          len(played(snapshot)) == before and not snapshot.get("active"))
    # Relaunch revokes Android's stopped state. A late alarm may now legitimately
    # recover into native/Flutter active controls rather than the home screen.
    start_ready(allow_active=True)
    fixture("dismiss")
    fixture("schedule", {"entries": [], "alarms": []})
    before = len(played(state()))
    fixture("schedule", plan(seconds=30))
    check("Exact alarm registered with OS", PACKAGE in shell("dumpsys", "alarm"))
    shell("input", "keyevent", "KEYCODE_HOME")
    # ActivityManager's background transition and kill are asynchronous. If
    # necessary, SIGKILL our exact debuggable process without setting stopped=true.
    deadline = time.monotonic() + 5
    while shell("pidof", PACKAGE, check=False) and time.monotonic() < deadline:
        shell("am", "kill", PACKAGE)
        time.sleep(0.25)
    pids = shell("pidof", PACKAGE, check=False).split()
    for pid in pids:
        if not pid.isdecimal():
            raise RuntimeError("Unexpected app PID")
        shell("run-as", PACKAGE, "kill", "-9", pid)
    deadline = time.monotonic() + 3
    while shell("pidof", PACKAGE, check=False) and time.monotonic() < deadline:
        time.sleep(0.1)
    check("Process is killed before ring", not shell("pidof", PACKAGE, check=False))
    snapshot = wait_for(lambda s: len(played(s)) > before)
    check("Native playback while Dart process killed", bool(snapshot.get("active")))
    check("Native program counted the actual killed-process activation",
          snapshot["programs"][current_alarm_id]["state"]["activations"] == 1)
    check("Foreground alarm playback service running", "AlarmPlaybackService" in
          shell("dumpsys", "activity", "services", PACKAGE))
    check_audio_policy("process-death-ring")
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
    check("Native program counted snooze as the second activation",
          snapshot["programs"][current_alarm_id]["state"]["activations"] == 2)
    check_audio_policy("snooze-ring")
    fixture("dismiss")
    check("Dismiss clears active playback", not state().get("active"))
    before = len(played(state()))
    fixture("schedule", plan(missing=True))
    snapshot = wait_for(lambda s: len(played(s)) > before)
    check("Missing primary file reaches fallback playback", played(snapshot)[-1]["soundUri"].endswith("gentle.wav"))
    check("Fallback event journaled", any(e.get("type") == "fallback" for e in snapshot.get("events", [])))
    check_audio_policy("missing-file-fallback")
    fixture("dismiss")
    if args.reboot:
        before = len(played(state()))
        fixture("schedule", plan(seconds=120))
        reboot_device()
        deadline = time.monotonic() + 180
        while shell("getprop", "sys.boot_completed", check=False) != "1":
            if time.monotonic() > deadline:
                raise TimeoutError("Reboot did not complete")
            time.sleep(1)
        shell("input", "keyevent", "KEYCODE_WAKEUP")
        shell("input", "keyevent", "KEYCODE_MENU")
        snapshot = wait_for(lambda s: len(played(s)) > before, timeout=160)
        check("Alarm rings after emulator reboot/unlock", bool(snapshot.get("active")))
        check_audio_policy("reboot-ring")
        fixture("dismiss")
    if args.direct_boot:
        check("Disposable AVD uses file-based encryption",
              shell("getprop", "ro.crypto.type") == "file")
        enable_ci_root()
        root_state_reads = True
        check("User is unlocked before installing temporary PIN",
              user_state()[0] == "RUNNING_UNLOCKED")
        # Empty old credential must verify. Never replace an existing credential.
        verified = shell("locksettings", "verify", "--user", "0", "--old", "")
        check("Disposable AVD starts without a lock credential",
              "verified successfully" in verified.lower() or "has no password" in verified.lower(), verified)
        seed_custom_sound()
        # Prove this exact CE file is playable first, so locked fallback cannot
        # pass merely because the fixture URI was malformed or always unreadable.
        before = len(played(state()))
        fixture("schedule", custom_plan())
        snapshot = wait_for(lambda s: len(played(s)) > before)
        check("Custom CE file plays before reboot", played(snapshot)[-1]["soundUri"] == "file://" + CUSTOM_PATH)
        fixture("dismiss")
        credential_may_exist = True  # Also clean up if the shell command times out.
        result = shell("locksettings", "set-pin", "--user", "0", TEST_PIN)
        check("Temporary disposable-CI PIN installed", "pin set" in result.lower(), result)
        before = len(played(state()))
        payload = custom_plan(seconds=150)
        locked_alarm_id = current_alarm_id
        fixture("schedule", payload)
        evidence["directBootTriggerMs"] = payload["entries"][0]["fireAtMs"]
        reboot_device()
        enable_ci_root()
        # Do not wait for BOOT_COMPLETED or send a fixture broadcast: neither is
        # evidence of LOCKED_BOOT_COMPLETED, and both can hide a broken receiver.
        locked_dump = await_user("RUNNING_LOCKED", timeout=120)
        check("User 0 remains locked before native alarm", user_state()[0] == "RUNNING_LOCKED")
        evidence["directBootUserBefore"] = locked_dump
        snapshot = wait_for(lambda s: len(played(s)) > before, timeout=180)
        evidence["directBootUserAtPlayback"] = await_user("RUNNING_LOCKED", timeout=5)
        ring = played(snapshot)[-1]
        check("Actual generated fallback playback before first unlock",
              bool(snapshot.get("active")) and ring.get("alarmId") == locked_alarm_id and
              ring["soundUri"] == "native-fallback://self-made", ring)
        check("Direct Boot fallback is journaled", any(
            event.get("type") == "fallback" and event.get("alarmId") == locked_alarm_id and
            event.get("soundUri") == "native-fallback://self-made"
            for event in snapshot.get("events", [])))
        check("Alarm foreground service runs before unlock", "AlarmPlaybackService" in
              shell("dumpsys", "activity", "services", PACKAGE))
        check_audio_policy("locked-boot-ring")
        evidence["directBootLockedSnapshot"] = snapshot
        evidence["directBootUserAfterUnlock"] = unlock_test_user()
        # The same generated-tone activation must remain audible across unlock,
        # before any dismiss request or replacement player can mask a restriction.
        check_audio_policy("unlock-transition-ring")
        fixture("dismiss")
        # A new activation must read the real CE file after unlock.
        before = len(played(state()))
        fixture("schedule", custom_plan())
        snapshot = wait_for(lambda s: len(played(s)) > before)
        check("Custom CE sound plays after first unlock",
              played(snapshot)[-1]["soundUri"] == "file://" + CUSTOM_PATH)
        check_audio_policy("unlocked-custom-ring")
        fixture("dismiss")
    evidence["result"] = "passed"
except BaseException as error:
    evidence["result"] = "failed"
    evidence["failure"] = f"{type(error).__name__}: {error}"
    if installed:
        try:
            evidence["failureSnapshot"] = state()
            evidence["failureUserState"] = shell("dumpsys", "user")
            evidence["failureServices"] = shell("dumpsys", "activity", "services", PACKAGE)
            evidence["failureActivities"] = shell("dumpsys", "activity", "activities")
        except Exception as capture_error:
            evidence["failureCaptureError"] = str(capture_error)
    raise
finally:
    cleanup_errors = []

    def cleanup(name, action):
        try:
            action()
        except Exception as cleanup_error:
            cleanup_errors.append(f"{name}: {cleanup_error}")

    if credential_may_exist:
        # A failed reboot/root request can leave adbd reconnecting. Recover this
        # authorized disposable device before attempting credential cleanup.
        cleanup("recover disposable transport", lambda: ensure_adb_root(adb, timeout=30))

        def clear_credential():
            try:
                if user_state()[0] != "RUNNING_UNLOCKED":
                    unlock_test_user(phase="cleanup")
            except Exception as unlock_error:
                # Still attempt credential removal if UI automation failed.
                evidence["cleanupUnlockError"] = str(unlock_error)
            result = shell("locksettings", "clear", "--user", "0", "--old", TEST_PIN)
            if "cleared" not in result.lower():
                raise RuntimeError(f"Temporary PIN was not cleared: {result}")
            evidence["temporaryCredentialCleared"] = True

        cleanup("remove temporary PIN", clear_credential)
    if installed:
        cleanup("dismiss playback", lambda: fixture("dismiss"))
        cleanup("clear QA schedule", lambda: fixture("schedule", {"entries": [], "alarms": []}))
        cleanup("record remaining state", lambda: evidence.update(remainingPending=len(state().get("pending", []))))
        if custom_file_created:
            cleanup("remove custom CE sound", lambda: shell("run-as", PACKAGE, "rm", "-f", CUSTOM_PATH))
        cleanup("remove temporary upload", lambda: shell("rm", "-f", device_temp))
        if evidence.get("result") == "passed":
            def capture_home():
                start_ready()
                screenshot = args.output.parent / "home.png"
                capture = subprocess.run(["adb", "-s", args.serial, "exec-out", "screencap", "-p"],
                                         capture_output=True, check=True, timeout=30)
                screenshot.write_bytes(capture.stdout)
                evidence["screenshot"] = str(screenshot)

            cleanup("capture semantically ready home", capture_home)
        # Preserve evidence without clearing global logcat or touching other apps.
        for name, arguments in (("users.txt", ("dumpsys", "user")),
                                ("alarm-services.txt", ("dumpsys", "activity", "services", PACKAGE))):
            def capture_dump(name=name, arguments=arguments):
                args.output.parent.mkdir(parents=True, exist_ok=True)
                (args.output.parent / name).write_text(shell(*arguments), encoding="utf-8")

            cleanup(f"save {name}", capture_dump)
        cleanup("remove UI dump", lambda: shell("rm", "-f", "/data/local/tmp/smart-shuffle-qa-ui.xml"))
    if cleanup_errors:
        evidence["cleanupErrors"] = cleanup_errors
        evidence["result"] = "failed"
    evidence["finishedAt"] = datetime.now(timezone.utc).isoformat()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(evidence, indent=2), encoding="utf-8")
    print(f"Evidence: {args.output.resolve()}", flush=True)
    if cleanup_errors and "failure" not in evidence:
        raise RuntimeError("Acceptance cleanup failed: " + "; ".join(cleanup_errors))
