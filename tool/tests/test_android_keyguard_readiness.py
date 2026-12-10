from pathlib import Path
import subprocess
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from android_keyguard_readiness import await_pin_entry


LOCKED = '<hierarchy><node resource-id="com.android.systemui:id/lockscreen" /></hierarchy>'
PIN = '<hierarchy><node resource-id="com.android.systemui:id/pinEntry" /></hierarchy>'


class KeyguardReadinessTest(unittest.TestCase):
    def fixture(self, observe, timeout=30):
        elapsed = [0.0]
        calls = []
        saved = []

        def shell(*args, **kwargs):
            calls.append(args)
            self.assertGreater(kwargs["timeout"], 0)
            self.assertLessEqual(kwargs["timeout"], max(0, timeout - elapsed[0]))
            if args[0] == "cat":
                return observe(calls)
            return ""

        def pause(seconds):
            elapsed[0] += seconds

        return shell, lambda: elapsed[0], pause, calls, saved

    def test_existing_pin_field_needs_no_gesture(self):
        shell, clock, pause, calls, saved = self.fixture(lambda _: PIN)
        result = await_pin_entry(shell, 320, 640, clock=clock, pause=pause, on_ui=saved.append)
        self.assertEqual(result, {"observations": 1, "gestures": 0})
        self.assertFalse(any(call[0] == "input" for call in calls))
        self.assertEqual(saved, [PIN])

    def test_missed_first_swipe_is_retried_before_entering_any_pin(self):
        def observe(calls):
            swipes = sum(call[:2] == ("input", "swipe") for call in calls)
            return PIN if swipes >= 2 else LOCKED

        shell, clock, pause, calls, saved = self.fixture(observe)
        result = await_pin_entry(shell, 320, 640, clock=clock, pause=pause, on_ui=saved.append)
        self.assertEqual(result["gestures"], 2)
        self.assertGreater(clock(), 2)
        self.assertEqual(saved[-1], PIN)
        self.assertFalse(any(call[:2] == ("input", "text") for call in calls))

    def test_both_existing_resource_id_forms_are_supported(self):
        shell, clock, pause, _, _ = self.fixture(lambda _: PIN.replace("pinEntry", "pin_entry"))
        self.assertEqual(await_pin_entry(shell, 320, 640, clock=clock, pause=pause)["gestures"], 0)

    def test_malformed_dump_then_ready_panel_recovers(self):
        sequence = iter(["not xml", PIN])
        shell, clock, pause, _, saved = self.fixture(lambda _: next(sequence))
        result = await_pin_entry(shell, 320, 640, clock=clock, pause=pause, on_ui=saved.append)
        self.assertEqual(result["observations"], 2)
        self.assertEqual(saved, ["not xml", PIN])

    def test_transient_dump_timeout_recovers(self):
        failed = [False]
        shell, clock, pause, calls, _ = self.fixture(lambda _: PIN)

        def transient(*args, **kwargs):
            if args[0] == "uiautomator" and not failed[0]:
                failed[0] = True
                raise subprocess.TimeoutExpired("uiautomator", 1)
            return shell(*args, **kwargs)

        self.assertEqual(await_pin_entry(transient, 320, 640, clock=clock, pause=pause)["observations"], 2)
        self.assertFalse(any(call[:2] == ("input", "text") for call in calls))

    def test_visible_pin_label_without_resource_id_does_not_pass(self):
        xml = '<hierarchy><node text="Enter PIN" class="android.widget.EditText" /></hierarchy>'
        shell, clock, pause, calls, _ = self.fixture(lambda _: xml, timeout=2)
        with self.assertRaisesRegex(TimeoutError, "no PIN entry resource"):
            await_pin_entry(shell, 320, 640, timeout=2, clock=clock, pause=pause)
        self.assertEqual(clock(), 2)
        self.assertFalse(any(call[:2] == ("input", "text") for call in calls))

    def test_all_commands_respect_remaining_deadline(self):
        elapsed = [0.0]

        def slow(*args, **kwargs):
            self.assertLessEqual(kwargs["timeout"], 2 - elapsed[0])
            elapsed[0] += kwargs["timeout"]
            return ""

        with self.assertRaises(TimeoutError):
            await_pin_entry(slow, 320, 640, timeout=2, clock=lambda: elapsed[0],
                            pause=lambda seconds: None)
        self.assertEqual(elapsed[0], 2)


if __name__ == "__main__":
    unittest.main()
