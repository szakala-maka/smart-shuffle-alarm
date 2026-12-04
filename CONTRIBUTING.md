# Contributing

Use Flutter 3.50.1 stable (Dart 3.14), the committed pubspec.lock, JDK 17 and
Android SDK 37 (platform package `android-37.0`). Minimum supported Android API
is 26; iOS deployment target is 15. Use an iOS 26+ SDK to compile AlarmKit.
macOS and Xcode are required to compile iOS.

1. Read `docs/PROGRESS.md` and the relevant platform guide.
2. Make a short-lived `feature/*` or `fix/*` branch from `main`.
3. Use Conventional Commits; add tests for behavior changes.
4. Run `dart run build_runner build` after Drift schema changes.
5. Run `dart format lib test integration_test`, `flutter analyze --fatal-infos`,
   and `flutter test`. Describe device checks separately from unit tests.
6. Open a PR; merge by squash only after required CI passes.

Never commit signing files, tokens, imported audio, APKs/AABs/IPAs or raw user
data. Licensed bundled original audio is source material, not a build artifact.
No telemetry. Do not claim force-stop recovery or iOS Clock parity.

Use explicit emulator serials. The workstation's emulators and Chrome are shared
with other projects; never reboot or wipe one without establishing ownership.
