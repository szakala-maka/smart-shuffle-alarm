"""Regression cases for actual API37 exemptions and silent playback rejection."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from android_audio_policy import evaluate_audio_policy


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


def inspect(player=PLAYER, diagnostics="", override=0, logs=""):
    dump = f"AudioService Dumpsys\n  players:\n{player}\n\n  mHardeningOverride={override}\n{diagnostics}"
    return evaluate_audio_policy(dump, logs, PACKAGE, UID)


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


if __name__ == "__main__":
    unittest.main()
