# Bundled audio

`gentle.wav`, `bright.wav`, and `pulse.wav` are original synthesized tones created
for this project with `tool/generate_sounds.py`. No sampled or third-party audio
is used. The authors dedicate these recordings to the public domain under
CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/

Each is mono PCM WAV, 22,050 Hz, under 30 seconds. Android additionally has a
native system-alarm fallback when files cannot be decoded. iOS sounds are
copied into Library/Sounds before scheduling.
