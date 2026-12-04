"""Idempotently create the requirements' feature tracking issues/milestones."""
import json
import subprocess
from github import session

gh, env = session()
repository = "szakala-maka/smart-shuffle-alarm"


def api(path, payload=None):
    command = [gh, "api", path]
    if payload is not None:
        command += ["--method", "POST", "--input", "-"]
    result = subprocess.run(command, env=env, input=json.dumps(payload) if payload else None,
                            capture_output=True, text=True, check=True)
    return json.loads(result.stdout)


prefix = f"repos/{repository}"
milestones = {m["title"]: m["number"] for m in api(prefix + "/milestones?state=all")}
for title in ("v0.1.0", "v0.2.0", "v0.3.0", "v0.4.0"):
    if title not in milestones:
        milestones[title] = api(prefix + "/milestones", {"title": title})["number"]

features = [
    ("P0", "v0.1.0", "Alarm CRUD, labels and recurrence", "Create, edit, delete, toggle alarms; persist and compute next occurrence including DST and timezone policy."),
    ("P0", "v0.1.0", "Native Android exact alarm and active playback", "Exact AlarmManager scheduling, killed-process delivery, USAGE_ALARM native foreground playback and lock-screen controls."),
    ("P0", "v0.1.0", "Snooze, dismiss and vibration", "Configurable/disabled snooze, notification actions, vibration, active screen and durable event replay."),
    ("P0", "v0.1.0", "Boot, update and clock reconciliation", "Reconcile plans after reboot/unlock, package update, timezone, DST and manual time changes; disclose OS force-stop suppression."),
    ("P0", "v0.1.0", "iOS native scheduling and AlarmKit", "Evaluate official Apple docs; AlarmKit26+ if suitable, local notification fallback15+; permission and physical-device limits documented."),
    ("P0", "v0.1.0", "Bundled sounds and guaranteed fallback chain", "Original/CC0 audio with license; missing or undecodable sound falls through to native fallback without blocking delivery."),
    ("P0", "v0.1.0", "Drift persistence and settings inheritance", "SQLite alarms/settings/plans/history, nullable per-alarm overrides, atomic outbox and idempotent native events."),
    ("P0", "v0.1.0", "Next alarm, themes and accessibility", "Real next alarm display, light/dark/system preference, accessible editor and permission/battery guidance."),
    ("P0", "v0.1.0", "CI, platform acceptance and prerelease artifacts", "Pinned checks and unsigned platform builds; emulator API26 and latest; release only after tests pass, honest verification levels."),
    ("P1", "v0.2.0", "Validated audio import and preview", "System MP3/WAV/M4A/AAC picker, private-storage copy, decode validation, preview and deleted-file fallback."),
    ("P1", "v0.2.0", "Sound collections", "Create/rename/delete collections; membership edits and per-alarm assignment replan correctly."),
    ("P1", "v0.3.0", "Shuffle modes and weighted smart selection", "Random, no-repeat, sequential, weighted, daily, smart with deterministic tests and defined recency formula."),
    ("P1", "v0.3.0", "Shuffle frequencies and native consumption", "Every ring/day/snooze/dismiss/N/manual via persisted selection programs, no Dart requirement at ring time."),
    ("P1", "v0.3.0", "Playback history and weight editor", "Only actual observed playback enters history; UI weight changes and replay are tested."),
    ("P2", "v0.4.0", "Licensed online audio providers and offline cache", "Pluggable providers, license/attribution, checksums/size/decode validation, eviction/retries/exclude played; no network at ring."),
]
existing = {i["title"]: i["html_url"] for i in api(prefix + "/issues?state=all&per_page=100")}
for priority, milestone, name, acceptance in features:
    title = f"{priority}: {name}"
    url = existing.get(title)
    if not url:
        issue = api(prefix + "/issues", {
            "title": title, "milestone": milestones[milestone],
            "body": f"{acceptance}\n\nSource: docs/REQUIREMENTS.md.\n\nValidation must distinguish unit-tested, integration-tested, emulator-tested, physical-device-tested and not tested. See docs/PROGRESS.md for current evidence.",
        })
        url = issue["html_url"]
    print(url, flush=True)
