"""Bounded PIN-panel discovery for the explicitly disposable CI emulator."""
import subprocess
import time
import xml.etree.ElementTree as ET


def await_pin_entry(shell, width, height, timeout=30, clock=None, pause=None, on_ui=None):
    """Retry presentation gestures, never type credentials or bypass keyguard.

    A wake/swipe can be consumed before System UI is ready. Observe the actual
    PIN resource ID before returning; a missed first swipe must not turn every
    later observation into a passive timeout. Callers authorize the device.
    """
    clock = clock or time.monotonic
    pause = pause or time.sleep
    deadline = clock() + timeout
    observations = 0
    gestures = 0
    next_gesture = clock()
    last_error = "PIN field not observed"
    path = "/data/local/tmp/smart-shuffle-qa-ui.xml"

    def command(*arguments, limit=15):
        remaining = deadline - clock()
        if remaining <= 0:
            raise TimeoutError(f"Keyguard PIN entry did not become ready: {last_error}")
        return shell(*arguments, timeout=min(limit, remaining))

    while clock() < deadline:
        try:
            observations += 1
            command("rm", "-f", path, limit=3)
            command("uiautomator", "dump", path)
            raw = command("cat", path, limit=3)
            if on_ui:
                on_ui(raw)
            nodes = ET.fromstring(raw).iter("node")
            if any(node.get("resource-id", "").endswith((":id/pinEntry", ":id/pin_entry"))
                   for node in nodes):
                return {"observations": observations, "gestures": gestures}
            last_error = "UI hierarchy has no PIN entry resource"
        except (RuntimeError, subprocess.TimeoutExpired, ET.ParseError) as error:
            last_error = str(error)
        if clock() < deadline and clock() >= next_gesture:
            try:
                command("input", "keyevent", "KEYCODE_WAKEUP", limit=3)
                command("input", "swipe", width // 2, int(height * .85),
                        width // 2, int(height * .2), 300, limit=3)
                gestures += 1
            except (RuntimeError, subprocess.TimeoutExpired) as error:
                last_error = str(error)
            next_gesture = clock() + 2
        pause(min(.5, max(0, deadline - clock())))
    raise TimeoutError(f"Keyguard PIN entry did not become ready after {observations} observations "
                       f"and {gestures} gestures: {last_error}")
