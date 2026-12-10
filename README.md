<img src="assets/icon.svg" width="64" height="64" alt="">

# Smart Shuffle Alarm

Cross-platform Flutter alarm clock with intelligent audio shuffling. Android and
iOS source, MIT licensed, no analytics. The app is under active development;
this repository is not yet a verified alarm replacement.

- Recurring and one-time alarms, configurable snooze, vibration and per-alarm
  settings that inherit your defaults.
- Bundled and imported audio, collections, previews, weights and actual playback
  history.
- Random, no-repeat, sequential, weighted, daily and smart shuffle, with six
  selection frequencies.
- Optional licensed Commons downloads with attribution and an offline cache.
  Ringing never requires a network connection.
- Android native exact alarms and playback independently of Dart; iOS 26+
  AlarmKit with notification alarms on iOS 15–25.

<img src="docs/screenshots/alarms-light.png" width="270" alt="Alarm list with next wake-up, Add alarm, library, history and settings navigation">
<img src="docs/screenshots/sounds-light.png" width="270" alt="Sound library with import, licensed discovery and collections">
<img src="docs/screenshots/alarm-editor-light.png" width="270" alt="Alarm editor with time, label, recurrence, time zone and Save alarm">

Captured from the running Android API 36 app. See the progress log for the
separate build, unit-test and native-delivery verification results.

- [Requirements](docs/REQUIREMENTS.md)
- [Progress and verification levels](docs/PROGRESS.md)
- [Requirement acceptance audit](docs/ACCEPTANCE.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Android behavior and checks](docs/ANDROID.md)
- [Android home-screen widgets](docs/WIDGET.md)
- [iOS limitations and AlarmKit assessment](docs/IOS.md)
- [Contributing](CONTRIBUTING.md)

Use Flutter **3.50.1** (`.flutter-version`), then `flutter pub get`.
Run `flutter analyze --fatal-infos` and `flutter test` before building.
Download the [signed Android release APK](https://github.com/szakala-maka/smart-shuffle-alarm/releases/download/v0.1.0/smart-shuffle-alarm-android-release-signed-0.1.0%2B1.apk),
ready to install, and `SHA256SUMS-signed.txt` from the
[v0.1.0 prerelease](https://github.com/szakala-maka/smart-shuffle-alarm/releases/tag/v0.1.0).
The signed AAB is also available. Original unsigned/debug builds are retained;
remove an older CI debug preview before switching to the permanent release key
(uninstalling removes that preview's local alarms/settings).
The iOS ZIP is for the macOS/Xcode simulator, not a distributable IPA. See the
[acceptance record](docs/ACCEPTANCE.md) for verification and limitations.

Android force-stop suppresses alarms until the app is opened again. Prepared
sound choices have a finite horizon, so open the app regularly to renew them.
iOS notification alarms can be silenced by Silent mode or Focus; see the
platform guides for AlarmKit, audio and scheduling limits. Physical-device
ringing has not been verified.

For builds, signing and artifact names, see [Releasing](docs/RELEASING.md).
Please report reproducible problems using the issue templates, including the
OS version, permission status and whether the app was closed or force-stopped.
