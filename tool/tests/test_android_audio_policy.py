"""Regression cases for actual API37 exemptions and silent playback rejection."""
from pathlib import Path
from datetime import datetime, timezone
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from android_audio_policy import await_audio_policy, diagnostic_time_ms, evaluate_audio_policy


PACKAGE = "org.smartshuffle.smart_shuffle_alarm"
UID = 10235
PLAYER = ("  AudioPlaybackConfiguration piid:119 deviceIds:[2] "
          "type:android.media.MediaPlayer u/pid:10235/4824 state:started "
          "attr:AudioAttributes: usage=USAGE_ALARM content=CONTENT_TYPE_MUSIC "
          "sessionId:145 mutedState:none FormatInfo{sampleRate=22050}")
FOCUS = (f"AudioHardening focus request for req 4 would be ignored for {PACKAGE} ({UID}), "
         "android.media.AudioManager@1375271listener@412b856, level: full usage: 4 exemption: 4")
PLAYBACK = (f"AudioHardening background playback would be muted for {PACKAGE} ({UID}), "
            "level: full, reason: 4, usage: USAGE_ALARM")


def inspect(player=PLAYER, diagnostics="", override=0, logs="", context=None):
    dump = f"AudioService Dumpsys\n  players:\n{player}\n\n  mHardeningOverride={override}\n{diagnostics}"
    return evaluate_audio_policy(dump, logs, PACKAGE, UID, context)


class AudioPolicyTest(unittest.TestCase):
    def test_foreground_unmuted_player_without_diagnostics(self):
        self.assertTrue(inspect()["passed"])

    def test_recorded_alarm_exemption_is_not_enforcement(self):
        result = inspect(diagnostics="12-04 16:19:52:769 " + FOCUS + "\n" + PLAYBACK)
        self.assertTrue(result["passed"])
        self.assertEqual(len(result["exemptedDiagnostics"]), 2)

    def test_logcat_tag_and_duplicate_exemption(self):
        self.assertTrue(inspect(diagnostics=PLAYBACK,
                                logs=PLAYBACK.replace("AudioHardening ", "AudioHardening: "))["passed"])

    def test_actual_blocking_and_unknown_diagnostics_fail_closed(self):
        cases = [FOCUS.replace("would be ignored", "ignored"),
                 PLAYBACK.replace("would be muted", "muted"),
                 FOCUS.replace("full", "partial"), PLAYBACK.replace("full", "partial"),
                 FOCUS.replace("exemption: 4", "exemption: 0"),
                 PLAYBACK.replace("reason: 4", "reason: 0"),
                 PLAYBACK.replace("USAGE_ALARM", "USAGE_MEDIA"),
                 PLAYBACK.replace(str(UID), "10236"),
                 f"AudioHardening unknown restriction for {PACKAGE}"]
        for line in cases:
            with self.subTest(line=line):
                result = inspect(diagnostics=line)
                self.assertFalse(result["passed"])
                self.assertEqual(result["rejectedDiagnostics"], [line])

    def test_exemption_needs_matching_current_routed_unmuted_player(self):
        cases = ["", PLAYER.replace(str(UID), "10236"),
                 PLAYER.replace("state:started", "state:paused"),
                 PLAYER.replace("USAGE_ALARM", "USAGE_MEDIA"),
                 PLAYER.replace("mutedState:none", "mutedState:app_ops"),
                 PLAYER.replace("deviceIds:[2]", "deviceIds:[]")]
        for player in cases:
            with self.subTest(player=player):
                self.assertFalse(inspect(player, PLAYBACK)["passed"])

    def test_historical_started_player_cannot_substitute_for_current_player(self):
        self.assertFalse(inspect("", "### Playback activity\n" + PLAYER)["passed"])

    def test_a_second_muted_alarm_player_fails(self):
        self.assertFalse(inspect(PLAYER + "\n" + PLAYER.replace("mutedState:none", "mutedState:app_ops"))["passed"])

    def test_disabled_forced_or_unknown_policy_fails(self):
        for override in (1, 2, 3, "unknown"):
            with self.subTest(override=override):
                self.assertFalse(inspect(override=override)["passed"])

    def test_other_package_diagnostics_do_not_reject_our_player(self):
        self.assertTrue(inspect(diagnostics=PLAYBACK.replace(PACKAGE, "another.alarm"))["passed"])

    def await_sequence(self, sequence, timeout=1):
        elapsed = [0.0]
        calls = []

        def observe():
            result = sequence[min(len(calls), len(sequence) - 1)]
            calls.append(result)
            return result

        def pause(seconds):
            elapsed[0] += seconds

        return await_audio_policy(observe, timeout=timeout, clock=lambda: elapsed[0], pause=pause)

    def test_unrouted_started_player_must_eventually_publish_a_route(self):
        result = self.await_sequence([inspect(PLAYER.replace("deviceIds:[2]", "deviceIds:[]")), inspect()])
        self.assertTrue(result["passed"])
        self.assertEqual(result["attempts"], 2)
        self.assertEqual(len(result["observations"]), 2)

    def test_permanently_missing_route_still_fails_with_all_observations(self):
        result = self.await_sequence([inspect(PLAYER.replace("deviceIds:[2]", "deviceIds:[]"))])
        self.assertFalse(result["passed"])
        self.assertEqual(result["attempts"], 5)

    def test_rejection_mute_or_policy_override_is_never_retried(self):
        failures = [inspect(diagnostics=PLAYBACK.replace("would be muted", "muted")),
                    inspect(PLAYER.replace("mutedState:none", "mutedState:app_ops")),
                    inspect(override=1)]
        for failure in failures:
            with self.subTest(failure=failure):
                result = self.await_sequence([failure, inspect()])
                self.assertFalse(result["passed"])
                self.assertEqual(result["attempts"], 1)

    def test_missing_current_player_can_settle_without_using_history(self):
        result = self.await_sequence([inspect(""), inspect()])
        self.assertTrue(result["passed"])
        self.assertEqual(result["attempts"], 2)

    def teardown_context(self):
        return {"currentStartMs": 1796405425007, "offsetMinutes": 0,
                "events": [{"type": "ring", "atMs": 1796405397692},
                           {"type": "dismiss", "atMs": 1796405403962},
                           {"type": "ring", "atMs": 1796405425064}]}

    def teardown_line(self):
        return "12-04 17:30:04:262 " + PLAYBACK.replace("would be muted", "muted").replace("reason: 4", "reason: 0")

    def test_recorded_mute_after_committed_dismiss_is_separate_from_current_player(self):
        result = inspect(diagnostics=self.teardown_line(), context=self.teardown_context())
        self.assertTrue(result["passed"])
        self.assertEqual(result["stoppedPlayerDiagnostics"], [self.teardown_line()])
        self.assertFalse(result["rejectedDiagnostics"])

    def test_no_journal_context_means_genuine_mute_remains_fatal(self):
        self.assertFalse(inspect(diagnostics=self.teardown_line())["passed"])

    def test_precommit_mute_requires_recorded_native_stop_request(self):
        context = self.teardown_context()
        line = self.teardown_line().replace("17:30:04:262", "17:30:03:850")
        self.assertFalse(inspect(diagnostics=line, context=context)["passed"])
        context["events"][1]["actionRequestedAtMs"] = 1796405403750
        result = inspect(diagnostics=line, context=context)
        self.assertTrue(result["passed"])
        self.assertEqual(result["stoppedPlayerDiagnostics"], [line])

    def test_mute_before_native_stop_request_remains_fatal(self):
        context = self.teardown_context()
        context["events"][1]["actionRequestedAtMs"] = 1796405403750
        line = self.teardown_line().replace("17:30:04:262", "17:30:03:700")
        self.assertFalse(inspect(diagnostics=line, context=context)["passed"])

    def test_invalid_or_unbounded_native_stop_metadata_cannot_hide_mute(self):
        for requested in (1796405404000, 1796405401000, "1796405403750", True, None):
            with self.subTest(requested=requested):
                context = self.teardown_context()
                context["events"][1]["actionRequestedAtMs"] = requested
                self.assertFalse(inspect(diagnostics=self.teardown_line(), context=context)["passed"])

    def test_new_ring_after_request_but_before_commit_prevents_teardown(self):
        context = self.teardown_context()
        context["events"][1]["actionRequestedAtMs"] = 1796405403750
        context["events"].append({"type": "ring", "atMs": 1796405403800})
        line = self.teardown_line().replace("17:30:04:262", "17:30:03:850")
        self.assertFalse(inspect(diagnostics=line, context=context)["passed"])

    def test_request_metadata_never_excuses_current_activation_mute(self):
        context = self.teardown_context()
        context["events"].append({"type": "dismiss", "atMs": 1796405425100,
                                   "actionRequestedAtMs": 1796405424900})
        line = self.teardown_line().replace("17:30:04:262", "17:30:25:200")
        self.assertFalse(inspect(diagnostics=line, context=context)["passed"])

    def test_mute_before_stop_after_grace_or_during_current_activation_is_fatal(self):
        for stamp in ("17:30:03:900", "17:30:06:100", "17:30:25:100"):
            with self.subTest(stamp=stamp):
                line = self.teardown_line().replace("17:30:04:262", stamp)
                self.assertFalse(inspect(diagnostics=line, context=self.teardown_context())["passed"])

    def test_intervening_ring_prevents_teardown_classification(self):
        context = self.teardown_context()
        context["events"].append({"type": "ring", "atMs": 1796405404100})
        self.assertFalse(inspect(diagnostics=self.teardown_line(), context=context)["passed"])

    def test_unknown_partial_or_other_uid_diagnostic_is_never_teardown(self):
        for line in (self.teardown_line().replace("full", "partial"),
                     self.teardown_line().replace(str(UID), "10236"),
                     self.teardown_line().replace("reason: 0", "reason: 1")):
            with self.subTest(line=line):
                self.assertFalse(inspect(diagnostics=line, context=self.teardown_context())["passed"])

    def test_unparseable_timestamp_does_not_hide_mute(self):
        line = self.teardown_line().split(" ", 2)[2]
        self.assertFalse(inspect(diagnostics=line, context=self.teardown_context())["passed"])

    def test_epoch_and_device_timezone_timestamps_correlate_to_native_clock(self):
        context = self.teardown_context()
        epoch_line = self.teardown_line().replace("12-04 17:30:04:262", "1796405404.262")
        self.assertTrue(inspect(diagnostics=epoch_line, context=context)["passed"])
        context["offsetMinutes"] = 120
        local_line = self.teardown_line().replace("17:30:04:262", "19:30:04:262")
        self.assertTrue(inspect(diagnostics=local_line, context=context)["passed"])

    def test_diagnostic_date_selects_correct_year_across_new_year(self):
        reference = round(datetime(2027, 1, 1, 0, 0, 20, tzinfo=timezone.utc).timestamp() * 1000)
        expected = round(datetime(2026, 12, 31, 23, 59, 59, 700000, tzinfo=timezone.utc).timestamp() * 1000)
        self.assertEqual(diagnostic_time_ms("12-31 23:59:59:700 AudioHardening", reference), expected)


if __name__ == "__main__":
    unittest.main()
