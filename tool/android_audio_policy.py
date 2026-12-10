"""Interpret API37 framework diagnostics without mistaking exemptions for failures."""
import re
import time
from datetime import datetime, timedelta, timezone


def diagnostic_time_ms(line, reference_ms, offset_minutes=0):
    epoch = re.match(r"^(\d{10})\.(\d{3,6})\s", line)
    if epoch:
        return int(epoch[1]) * 1000 + int(epoch[2][:3])
    stamp = re.match(r"^(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})[:.](\d{3})\s", line)
    if not stamp:
        return None
    zone = timezone(timedelta(minutes=offset_minutes))
    year = datetime.fromtimestamp(reference_ms / 1000, zone).year
    month, day, hour, minute, second, millis = map(int, stamp.groups())
    candidates = []
    for candidate_year in (year - 1, year, year + 1):
        try:
            value = datetime(candidate_year, month, day, hour, minute, second,
                             millis * 1000, tzinfo=zone)
            candidates.append(round(value.timestamp() * 1000))
        except ValueError:
            pass
    return min(candidates, key=lambda value: abs(value - reference_ms)) if candidates else None


def stopped_player_teardown(line, package, uid, context):
    """Require a journaled, bounded native stop request before the old-player mute."""
    if not context:
        return False
    pattern = (rf"AudioHardening:? background playback muted for {re.escape(package)} \({uid}\), "
               r"level: full, reason: 0, usage: USAGE_ALARM$")
    if not re.search(pattern, line):
        return False
    current_start = context["currentStartMs"]
    at = diagnostic_time_ms(line, current_start, context["offsetMinutes"])
    if at is None or at >= current_start:
        return False
    events = context["events"]
    for event in events:
        if event.get("type") not in ("dismiss", "snooze"):
            continue
        committed = event.get("atMs")
        stop = event.get("actionRequestedAtMs", committed)
        # A stop can queue behind store/program work. New journals preserve the
        # actual request time; legacy journals retain the stricter commit bound.
        # Never invent a pre-commit grace period without that native evidence.
        if (type(stop) is not int or type(committed) is not int or
                not stop <= committed <= stop + 2000 or not stop <= at <= stop + 2000):
            continue
        # A new ring after the stop reopens playback, even for another alarm.
        if not any(other.get("type") == "ring" and isinstance(other.get("atMs"), int)
                   and stop <= other["atMs"] <= at for other in events):
            return True
    return False


def await_audio_policy(observe, timeout=5, clock=None, pause=None):
    """Allow route publication to settle; never retry an actual policy failure."""
    clock = clock or time.monotonic
    pause = pause or time.sleep
    deadline = clock() + timeout
    observations = []
    while True:
        result = observe()
        observations.append(result)
        muted = any("mutedState:none " not in player
                    for player in result["activeAlarmPlayers"])
        remaining = deadline - clock()
        if (result["passed"] or result["rejectedDiagnostics"] or
                not result["normalPolicy"] or muted or remaining <= 0):
            return {**result, "attempts": len(observations), "observations": observations}
        pause(min(.25, remaining))


def evaluate_audio_policy(dump, logs, package, uid, stopped_context=None):
    """Require an active, routed, unmuted alarm player and no actual rejection.

    In android-17.0.0_r2, HardeningEnforcer and AudioService log "would be"
    when the restriction was bypassed; exemption/reason 4 is ALARM. Accept only
    those exact forms, with this application's UID. Unknown diagnostics fail.
    """
    identity = re.escape(package) + rf" \({uid}\)"
    alarm_exemptions = (
        rf"AudioHardening:? focus request for req \d+ would be ignored for {identity}, "
        r".+, level: full usage: 4 exemption: 4",
        rf"AudioHardening:? background playback would be muted for {identity}, "
        r"level: full, reason: 4, usage: USAGE_ALARM",
    )
    diagnostics = [line.strip() for line in (dump + "\n" + logs).splitlines()
                   if "AudioHardening" in line and package in line]
    exempted, rejected, teardown = [], [], []
    for line in diagnostics:
        if any(re.search(pattern + r"$", line) for pattern in alarm_exemptions):
            target = exempted
        elif stopped_player_teardown(line, package, uid, stopped_context):
            target = teardown
        else:
            target = rejected
        target.append(line)

    # Inspect the current players section only: historical "event:started" or
    # another application's unmuted player cannot establish current playback.
    players = dump.partition("  players:")[2].split("\n\n", 1)[0].splitlines()
    current = [line.strip() for line in players
               if "AudioPlaybackConfiguration " in line and
               re.search(rf"\bu/pid:{uid}/\d+\b", line) and
               "state:started " in line and "usage=USAGE_ALARM " in line]
    audible = [line for line in current
               if "mutedState:none " in line and
               re.search(r"\bdeviceIds:\[\d+(?:,\s*\d+)*\]", line)]
    normal_policy = bool(re.search(r"^\s*mHardeningOverride=0\s*$", dump, re.M))
    return {
        "passed": not rejected and bool(audible) and len(audible) == len(current) and normal_policy,
        "uid": uid,
        "currentStartMs": stopped_context["currentStartMs"] if stopped_context else None,
        "diagnosticOffsetMinutes": stopped_context["offsetMinutes"] if stopped_context else None,
        "normalPolicy": normal_policy,
        "activeAlarmPlayers": current,
        "routedAlarmPlayers": audible,
        "exemptedDiagnostics": exempted,
        "stoppedPlayerDiagnostics": teardown,
        "rejectedDiagnostics": rejected,
    }
