# Research Log

## 2026-12-04 — Integrated implementation checkpoint

- **Unit-tested at module handoff:** domain `flutter test test/domain`51 passed with selection programs; application `flutter test test/application --reporter expanded`22 passed; online backend `flutter test --no-pub test/online --concurrency=1`34 passed. Root integration changes after these results must pass the final combined suite.
- Full direct Dart SDK `dart analyze` returned No issues after main/online integration. `dart format --output=none --set-exit-if-changed lib test integration_test tool/commons_smoke.dart`59 files, zero changes. Python py_compile passed for six operational scripts; git diff --check passed.
- **Integration-tested (live search only):** `dart run tool/commons_smoke.dart` succeeded with one compatible licensed Commons result; no live audio download/production decoder verification claimed.
- First `flutter build apk --debug --target-platform android-x64` failed after13m41s on UI Switch semanticLabel/nullable preview source then actively being edited. Those errors were fixed and static analysis passed; no successful platform build claimed.
- UI widget run and root cache-aware test run failed with Windows errno112 while copying Flutter test dill files. Root stopped only the precisely matched root test processes and removed their exact known temp directory. Further heavy local checks were stopped. This is a resource failure, not a pass and not proof of test correctness.
-17 JVM native selection tests, five root cache-boundary/orphan tests,14 widget flows, device importer/codec/CRUD and killed-process/snooze/dismiss/fallback/reboot scripts are prepared but runtime not tested. CI workflows cover Android26/36 and macOS SDK26+; the first iOS run47320088483 was still queued.
- Main bootstrap CI47317773052 and PR bootstrap quality CI47320088455 succeeded for their exact earlier snapshots. These do not validate the final integrated source.
- Official Android release page and SDK repository feed fetched: highest stable numeric platform in feed36, matching pinned Flutter3.50.1 default and host SDK. Source: https://developer.android.com/about/versions and https://dl.google.com/android/repository/repository2-1.xml .
- Source policies/limits: actual playback identity beats selected identity; dismiss/manual state points to next choice; finite selection programs hold last local sound on exhaustion; iOS notification horizon/custom sound/Focus limits remain documented in platform docs. Physical devices not tested.

## 2026-12-04 — Bootstrap verification

- **Unit-tested:** `flutter test test/domain` — 45 passed (domain worker), covering all shuffle modes/frequencies, changed/empty/unavailable pools, inheritance, planner snapshots, daily stability, smart recency, weight distribution, recurrence and DST.
- **Integration-tested:** root `flutter test test/data test/domain test/widget_test.dart --reporter compact` — 48 passed. Includes two real SQLite tests for reconnect persistence/collection isolation and transactional rollback. The widget test exercises only Flutter's generated template.
- `dart analyze lib/features/alarms/domain lib/features/audio/domain test/domain` — no issues (domain worker). Full analysis during active application edits found its unfinished export; do not treat as clean whole-project analysis.
- `dart run build_runner build` — succeeded, generated committed Drift schema.
- `flutter --version`, `dart --version`, `flutter doctor -v`: Flutter3.50.1 stable, Dart3.14.0, JDK17, SDK36, two API36 emulators. Xcode unavailable on Windows; physical devices not tested.
- `python tool/github.py repo view ...` reports PUBLIC; unauthenticated PowerShell web fetch returned HTTP200. `git push -u origin main` succeeded at bootstrap SHA in CURRENT_STATE. CI run: https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47317773052 — result not yet verified.
- Initial Android debug build started; no successful build/emulator ringing claim yet.

This file records experiments, observations, investigations, literature checks, evidence, failures, and interpretation.

Do not use this file for untested brainstorming. Put untested ideas in `HYPOTHESIS_LAB.md`.

Do not use this file for final current truth. Promote supported conclusions into `CURRENT_STATE.md` only when warranted.

## Entry template

```md
## RES-YYYY-MM-DD-001 - Short title

- date:
- question:
- hypothesis / expectation:
- method:
- inputs / sources:
- result:
- interpretation:
- confidence: high | medium | low
- limitations:
- changed my mind about:
- next test:
- related hypotheses:
- related decisions:
- should update current state?: yes | no | unsure
- human_brief_update: yes | no
- human_brief_reason:
```

## Research entries

Add the first project-specific research entry when an experiment, investigation, observation, source check, or failed attempt teaches something worth preserving.
