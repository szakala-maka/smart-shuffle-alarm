# Device acceptance tests

Native scheduling and ring tests must use an explicitly selected emulator serial.
See `docs/ANDROID.md`; never reboot an emulator in use by another project.
`app_flow_test.dart` uses the real platform decoder to import WAV, MP3, M4A and
AAC, then schedules the private imported WAV, waits for its actual native ring
event, dismisses it, and exercises collections, alarm CRUD and deleted-file
fallback. The three-minute test bound includes the next safe minute boundary.
The compressed samples are tiny self-authored tones, embedded only in
the test entrypoint. Regenerate them with `python tool/generate_codec_fixtures.py`
(requires FFmpeg); the generator fully decodes each stream before embedding it.

Run `flutter test integration_test/app_flow_test.dart -d <serial> --no-pub`.
The host `test/application`, `test/online` and `test/presentation` suites cover
persistence, replay, cache policy and UI with injected platform boundaries.
`tool/android_acceptance.py` separately verifies actual native playback outside
Dart, with reboot and temporary-PIN scenarios restricted to disposable CI.

A simulator build alone does not verify physical ringing, silent/Focus behavior
or reboot. Record executed results separately from prepared test coverage.
