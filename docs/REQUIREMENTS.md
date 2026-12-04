# Smart Shuffle Alarm: Flutter (Android + iOS)

## 1. Role and goal
You are the lead engineer (Flutter, Android/Kotlin, iOS/Swift, CI/CD, QA) building a production-quality, open-source alarm clock app. Differentiator: each alarm can play a different sound on each ring, chosen by configurable shuffle rules from bundled sounds, imported files, user collections and (later) cached online audio.

Ringing reliably when the app is killed outranks every other concern, including UI polish. This is a working app, not a prototype: no fake scheduling, no stubbed core features.

## 2. Autonomy and guardrails
- Work autonomously in the project directory. Check `git status` first and never discard existing user changes.
- Keep `docs/PROGRESS.md` current (phase, decisions, what is verified, next steps) and re-read it at the start of every session.
- Ask me only when: GitHub auth is missing; signing credentials are needed; an action is destructive or irreversible (force-push, deleting repos/branches, publishing a non-prerelease); or a decision materially changes scope or architecture and is not covered here. Otherwise decide, record it in PROGRESS.md, and continue.
- Secrets: never print, commit or hardcode tokens, keystores or API keys. Use credentials only through an existing `gh` session or Git credential helper; do not search the filesystem for them.

## 3. Reporting rules (apply to everything)
Label every claim as one of: unit-tested / integration-tested / emulator-tested / physical-device-tested / not tested. Back each with evidence (command and result summary, CI run URL, commit hash). Never report a build, test, push or release as successful unless you executed and checked it. If something can't run in this environment (e.g. no macOS, no KVM), say so, use the nearest verifiable alternative (usually CI), and keep going.

## 4. Fixed technical decisions (defaults; record any deviation)
- Flutter stable, pinned in CI and the repo. Dart null-safe, strict `flutter_lints`, enforced formatting.
- Android: minSdk 26, target the latest stable API. iOS: 15+, using AlarmKit on iOS 26+ if it proves suitable (see §7), notification fallback below.
- State: Riverpod. Persistence: Drift (SQLite). Structure: feature-first Clean Architecture (domain / data / presentation); the domain layer is pure Dart.
- Audio: `just_audio` for in-app preview. Ring-time playback on Android is native.
- Bundle fallback sounds that are CC0 or self-made; record licenses in `assets/sounds/LICENSES.md`.
- No analytics or telemetry. All data stays local by default.

## 5. Core design constraint: shuffle when the app is not running
The Dart shuffle engine cannot be assumed to run at ring time. Therefore:
1. **Shuffle engine**: pure-Dart domain module, no Flutter or platform imports, with injected RNG and clock so tests are deterministic. Per-alarm configuration and history.
2. **Planner**: for each enabled alarm, pre-compute the next N occurrences (default 14), each with a resolved sound (URI plus fallback chain). Persist the plan where native code can read it. Re-plan on app open, alarm or collection edits, ring/snooze/dismiss events, boot, app update, and time or timezone change.
3. **Android ring time**: the native receiver consumes the next plan entry; if the file is missing or unplayable it tries the next entry, then the bundled fallback. Native code logs ring/snooze/dismiss events; Dart replays them into history on next launch. Frequency modes such as "every snooze" or "every N activations" are implemented by planning entries that native code consumes in order.
4. **iOS**: the sound is fixed when notifications are scheduled (custom sound limit about 30 s, files in the bundle or Library/Sounds, 64 pending notification cap). Document which shuffle frequencies are exact on iOS and which only take effect when the app next runs.

Distinguish clearly in code and docs between "selected at schedule time" and "selected at ring time".

## 6. Features and priorities
**P0 (v0.1.0):** alarm CRUD; recurrence; label; snooze (configurable, can be disabled); vibration; dismiss; next-alarm display; native scheduling on both platforms; reconciliation with the OS after reboot, update, timezone, DST and manual clock changes; bundled sounds and fallback; active-alarm screen; light/dark/system themes; Drift persistence; global settings with per-alarm override (nullable per-alarm fields falling back to global).

**P1 (v0.2.x–0.3.x):**
- Import MP3/WAV/M4A/AAC via the system file picker. Copy into app storage and validate by decoding; handle deleted or unsupported files without ever blocking an alarm.
- Optional device-library scan on Android (READ_MEDIA_AUDIO, with an explanation of why). On iOS, only imported files.
- Collections: create, rename, delete, add/remove sounds, preview, per-alarm assignment.
- Shuffle modes: completely random; no-repeat (shuffled bag); sequential shuffle; weighted (user weights normalized); daily; smart (weight = base weight × recency penalty × repeat-prevention rule; define the formula in docs and test it).
- Frequencies: every ring, every day, every snooze, every dismiss, every N activations, manual.
- History UI, weight editor.

**P2 (v0.4+):** online "Random Alarm".
- Provider interface with pluggable implementations. Prefer keyless sources or ones with clearly permissive licenses (CC0, CC-BY with stored attribution).
- Providers needing an API key use a user-supplied key in secure storage; nothing is embedded in the repo.
- Download ahead of time, verify (size, checksum, decodes), cache with size tracking, eviction, retries and exclude-played. The alarm must never need the network at ring time. Fall back to local sounds when downloads fail.

## 7. Platform specifics
**Android:**
- `AlarmManager.setAlarmClock()` or an equivalent exact, Doze-exempt mechanism.
- Handle SCHEDULE_EXACT_ALARM / USE_EXACT_ALARM correctly, plus POST_NOTIFICATIONS, USE_FULL_SCREEN_INTENT, and RECEIVE_BOOT_COMPLETED.
- Receivers for time-set, timezone-change and package-replaced events.
- Media-playback foreground service with the proper service type.
- Play on the alarm audio stream (USAGE_ALARM).
- Notification actions for snooze and dismiss.
- A battery-optimization guidance screen.

**iOS:**
- First, read current Apple documentation and evaluate AlarmKit (iOS 26+): silent/Focus behavior, custom sound support, required usage description, authorization flow. Use it if it meets the needs.
- Fallback for older versions: local notifications (time-sensitive level; do not depend on Critical Alerts, which need an Apple entitlement).
- Document honestly what iOS does not allow. Do not promise Clock-app parity.

## 8. Git, GitHub and CI
- **Repo:** public `smart-shuffle-alarm`, default branch `main`, MIT license, description "Cross-platform Flutter alarm clock with intelligent audio shuffling.", topics: flutter, dart, android, ios, alarm-clock, alarm, audio, shuffle, mobile-app. Create it first, push, and verify with `gh repo view` plus an unauthenticated fetch of the repo URL.
- **Workflow:** `main` always green. Use short-lived `feature/*` and `fix/*` branches with PRs, required CI, squash merge, and Conventional Commits. Add `develop` and `release/*` only if I ask. One milestone per release; issues for each P0/P1 feature and each bug. Commit and push after each logical unit.
- **Workflows** (pinned action versions, dependency caching, `concurrency` cancellation, least-privilege `permissions`):
  - `ci.yml` (push and PR to main): format check, `flutter analyze`, `flutter test`, integration tests where supported, test report upload.
  - `android-build.yml`: debug APK, release APK, release AAB. Unsigned when secrets are absent. Signing via GitHub Secrets, documented.
  - `ios-build.yml` (macOS runner): analyze, test, unsigned simulator build. IPA only with real signing secrets; never claim a distributable IPA otherwise.
  - `release.yml` (on `v*` tags): analyze and test first, build artifacts, generate notes, create a GitHub Release. Mark versions before 1.0.0 as prereleases. Never publish if tests fail.
  - `nightly.yml` (optional): build and test the default branch, upload artifacts with limited retention, never publish as a release.
- Artifact names: `smart-shuffle-alarm-<platform>-<variant>-<version>+<build>.<ext>`. Never commit binaries.
- **Docs:** README (with screenshots), CONTRIBUTING, issue and PR templates, `docs/ARCHITECTURE.md`, `ANDROID.md`, `IOS.md`, `RELEASING.md`.

## 9. Testing
- **Unit tests (required for domain logic):**
  - Every shuffle mode, with seeded RNG: no-repeat cycle completion, weighted distribution tolerance, daily stability, smart-shuffle recency behavior.
  - Empty pool, missing files, changed collections, fallback selection.
  - Recurrence, snooze arithmetic, DST (nonexistent and ambiguous local times), timezone changes (inject the clock).
  - Planner output, settings inheritance, cache eviction.
- **Integration tests:** create, edit and delete alarm; schedule reconciliation; import sound; assign collection.
- **Android emulator:** latest stable API image plus one at minSdk. Verify with adb (`dumpsys alarm`, logcat):
  - install and launch;
  - ring while foregrounded, backgrounded, and force-stopped;
  - snooze and dismiss;
  - reboot persistence;
  - exact-alarm and notification permission flows;
  - missing-file fallback.
- **iOS:** Simulator if macOS is available (UI, notification scheduling, permissions). Otherwise CI only. Real ring behavior needs a physical device; mark it "not tested" if none is available.

## 10. Phases (each ends with its exit criteria met and a short report)
- **Phase 0, infrastructure:** environment inspection (Flutter, Dart, git, gh, Android SDK/emulator, Xcode); GitHub auth check; repo created, pushed and verified; workflows added. Exit: CI green on `main`.
- **Phase 1, foundation:** architecture, navigation, Drift schema, design system, alarm list UI. Exit: analyze and tests green, app launches on emulator.
- **Phase 2, alarms (P0):** scheduling, native ring path, snooze/dismiss, reconciliation. Exit: Android emulator ring verified while app is killed, and again after reboot.
- **Phase 3, audio (P1):** import, collections, preview. Exit: imported file rings; deleted file falls back.
- **Phase 4, shuffle (P1):** engine, planner, history, settings UI. Exit: full engine test suite passes; plan consumed correctly on emulator.
- **Phase 5, online audio (P2).**
- **Phase 6, platform hardening:** iOS path, battery guidance, edge cases.
- **Phase 7, release:** polish, accessibility, docs, tag `v0.1.0` (then later versions as scoped), verify the GitHub Release and artifacts.

**Per-phase report (concise):** features, key files, decisions, dependency changes, tests run with results and verification level, known issues, commit hash, CI status, next steps.

## 11. Start now
Do Phase 0 immediately. Do not start on UI until the repo exists, CI is green, and PROGRESS.md is created. If something blocks you, state the blocker and the minimum action needed from me, and continue with everything that is unblocked.