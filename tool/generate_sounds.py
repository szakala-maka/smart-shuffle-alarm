"""Reproduce the project's original CC0 alarm tones using only stdlib."""
import math
from pathlib import Path
import struct
import wave

ROOT = Path(__file__).resolve().parents[1]
RATE = 22050
for name, notes in {
    "fallback": (392.0, 493.88, 587.33, 783.99),
    "gentle": (392.0, 493.88, 587.33, 783.99),
    "bright": (523.25, 659.25, 783.99, 1046.5),
    "pulse": (440.0, 440.0, 659.25, 659.25),
}.items():
    samples = bytearray()
    for frame in range(RATE * 4):
        t = frame / RATE
        local = t % 1.0
        envelope = min(local / 0.03, 1.0) * max(0.0, 1.0 - local) ** 2
        hz = notes[int(t) % len(notes)]
        value = (math.sin(2 * math.pi * hz * t) +
                 0.2 * math.sin(4 * math.pi * hz * t)) * envelope * 0.5
        samples.extend(struct.pack("<h", round(value * 26000)))
    with wave.open(str(ROOT / "assets" / "sounds" / f"{name}.wav"), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        out.writeframes(samples)
