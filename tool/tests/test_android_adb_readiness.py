import subprocess
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from android_adb_readiness import ensure_adb_root


class AdbReadinessTest(unittest.TestCase):
    def run_sequence(self, sequence, timeout=5):
        elapsed = [0.0]
        calls = []

        def adb(*args, **kwargs):
            calls.append(args)
            self.assertGreater(kwargs["timeout"], 0)
            self.assertLessEqual(kwargs["timeout"], timeout)
            expected, result = sequence.pop(0)
            self.assertEqual(args[0], expected)
            if isinstance(result, BaseException):
                raise result
            return result

        def pause(seconds):
            elapsed[0] += seconds

        result = ensure_adb_root(adb, timeout=timeout, clock=lambda: elapsed[0], pause=pause)
        self.assertFalse(sequence)
        return result, calls

    def test_already_root_is_proven_without_restarting_adbd(self):
        result, calls = self.run_sequence([("wait-for-device", ""), ("shell", "0")])
        self.assertEqual(result, 1)
        self.assertNotIn(("root",), calls)

    def test_root_restart_requires_new_verified_connection(self):
        result, _ = self.run_sequence([
            ("wait-for-device", ""), ("shell", "2000"), ("root", "restarting adbd as root"),
            ("wait-for-device", ""), ("shell", "0")])
        self.assertEqual(result, 2)

    def test_recorded_closed_root_then_offline_transport_recovers(self):
        result, _ = self.run_sequence([
            ("wait-for-device", ""), ("shell", "2000"),
            ("root", RuntimeError("adb root failed: adb: unable to connect for root: closed")),
            ("wait-for-device", RuntimeError("adb: device offline")),
            ("wait-for-device", ""), ("shell", "0")])
        self.assertEqual(result, 3)

    def test_transport_timeout_then_root_is_retried(self):
        result, _ = self.run_sequence([
            ("wait-for-device", subprocess.TimeoutExpired("adb", 1)),
            ("wait-for-device", ""), ("shell", "0")])
        self.assertEqual(result, 2)

    def test_denial_and_unknown_errors_are_fatal(self):
        for error in ("adbd cannot run as root in production builds", "permission denied"):
            with self.subTest(error=error), self.assertRaisesRegex(RuntimeError, error):
                result = error if "cannot run as root" in error else RuntimeError(error)
                self.run_sequence([("wait-for-device", ""), ("shell", "2000"), ("root", result)])

    def test_permanent_offline_transport_has_finite_deadline(self):
        elapsed = [0.0]
        calls = []

        def adb(*args, **kwargs):
            calls.append(args)
            raise RuntimeError("adb: device offline")

        def pause(seconds):
            elapsed[0] += seconds

        with self.assertRaises(TimeoutError):
            ensure_adb_root(adb, timeout=2, clock=lambda: elapsed[0], pause=pause)
        self.assertEqual(elapsed[0], 2)
        self.assertEqual(len(calls), 4)


if __name__ == "__main__":
    unittest.main()
