<img src="assets/icon.svg" width="64" height="64" alt="">

# smart-alarm-clock

Created in [T3 Code](https://t3.codes).

## Smart Shuffle Alarm

Cross-platform Flutter alarm clock with intelligent audio shuffling. Android and
iOS source, MIT licensed, no analytics. The app is under active development;
this repository is not yet a verified alarm replacement.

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
