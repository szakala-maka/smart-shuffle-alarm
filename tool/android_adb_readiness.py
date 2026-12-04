"""Bounded recovery of a disposable CI emulator's adbd after reboot/root restart."""
import re
import subprocess
import time


def ensure_adb_root(adb, timeout=60, clock=None, pause=None):
    """Return only after `id -u` proves root; callers must authorize the device.

    wait-for-device can return before the reboot/root transport is stable. A
    root request can itself restart adbd and close the connection. Retry those
    transport failures, never root denial or an unknown command failure.
    """
    clock = clock or time.monotonic
    pause = pause or time.sleep
    deadline = clock() + timeout
    attempts = 0
    last_error = None

    def command(*arguments):
        remaining = deadline - clock()
        if remaining <= 0:
            raise TimeoutError(f"adbd did not become root: {last_error}")
        return adb(*arguments, timeout=min(10, remaining))

    while clock() < deadline:
        attempts += 1
        try:
            command("wait-for-device")
            if command("shell", "id -u").strip() == "0":
                return attempts
            result = command("root")
            if "cannot run as root" in result.lower():
                raise RuntimeError(result)
        except subprocess.TimeoutExpired as error:
            last_error = error
        except RuntimeError as error:
            message = str(error).lower()
            transient = any(token in message for token in (
                "device offline", "no devices/emulators found", "closed",
                "connection reset", "connection refused", "transport error",
                "protocol fault")) or re.search(r"device .+ not found", message)
            if not transient:
                raise
            last_error = error
        pause(min(.5, max(0, deadline - clock())))
    raise TimeoutError(f"adbd did not become root after {attempts} attempts: {last_error}")
