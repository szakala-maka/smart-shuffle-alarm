# Bundled audio

`fallback.wav`, `gentle.wav`, `bright.wav`, and `pulse.wav` are original
synthesized tones created for this project with `tool/generate_sounds.py`.
No sampled or third-party audio is used. The authors dedicate these recordings to the public domain under
CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/

Each is a four-second mono PCM WAV at 22,050 Hz. Android additionally generates
an original two-second PCM fallback in device-protected storage when planned
files cannot be decoded; that synthesized recording is also dedicated under
CC0 1.0. After unlock, an OEM alarm sound can be tried as a final platform
fallback; no OEM recording is bundled or relicensed here. iOS prepares custom
sounds in Library/Sounds before scheduling.
