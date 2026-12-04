<img src="assets/icon.svg" width="64" height="64" alt="">

# smart-alarm-clock

## Smart Shuffle Alarm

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

- [Requirements](docs/REQUIREMENTS.md)
- [Progress and verification levels](docs/PROGRESS.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Android behavior and checks](docs/ANDROID.md)
- [iOS limitations and AlarmKit assessment](docs/IOS.md)
- [Contributing](CONTRIBUTING.md)

Use Flutter **3.50.1** (`.flutter-version`), then `flutter pub get`.
Run `flutter analyze --fatal-infos` and `flutter test` before building.
Unsigned Android release builds and iOS simulator apps are CI artifacts;
a simulator app is not a distributable IPA.

Android force-stop suppresses alarms until the app is opened again. Prepared
sound choices have a finite horizon, so open the app regularly to renew them.
iOS notification alarms can be silenced by Silent mode or Focus; see the
platform guides for AlarmKit, audio and scheduling limits. Physical-device
ringing has not been verified.

For builds, signing and artifact names, see [Releasing](docs/RELEASING.md).
Please report reproducible problems using the issue templates, including the
OS version, permission status and whether the app was closed or force-stopped.
