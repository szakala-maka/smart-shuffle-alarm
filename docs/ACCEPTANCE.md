# Requirement acceptance audit

This maps the original specification to executed evidence and documented limits.
Final PR checks, merged-main builds and tagged release gates passed. The
[v0.1.0 prerelease](https://github.com/szakala-maka/smart-shuffle-alarm/releases/tag/v0.1.0)
is published and all downloaded assets were inspected. Physical-device behavior
remains not tested. Evidence details and commands are in [Progress](PROGRESS.md)
and the platform guides.

## Verified source and CI

PR #16 was squash-merged as `cc9e665ee1a78691c1619a7ab198953f2d7d4bf5`.
Its source tree is identical to verified PR head `1b15c96`. Final PR evidence:

- **Unit/integration-tested:** [quality47397327177](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47397327177), 144 Dart tests, 27 Python helper tests, zero skipped; clean format and strict analysis.
- **Build/unit-tested:** [Android47397327171](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47397327171), 55 native JVM tests and debug/release builds. Downloaded artifacts inspected for signing, platform/version, three ABIs and source-identical bundled WAVs.
- **Emulator-tested:** [devices47397327193](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47397327193), API26=26/26, API36=42/42, API37=50/50. Genuine reboot/locked fallback/post-unlock custom playback and credential cleanup are verified; all eight API37 audio observations show current routed, unmuted alarm players under normal policy.
- **macOS simulator build/native-unit-tested:** [iOS47397327187](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47397327187), 144 host tests, unsigned simulator build and all five named RunnerTests. Downloaded ZIP contains ARM64/x86_64 simulator binaries with AlarmKit linkage, minimum iOS15 and version0.1.0+1. Actual Apple delivery remains not tested.
- **Merged-main CI:** [quality47401090097](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47401090097), [Android47401087972](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47401087972), and [iOS47401087640](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47401087640) all succeeded at the exact merge commit.
- **Published release, integration/emulator-tested:** annotated `v0.1.0` points to the exact merge. [Tagged workflow47439859383](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47439859383) passed all seven jobs, including publication. Downloaded reports confirm144 Dart/27 helper tests, native Android JVM task success, all5 named iOS tests and API26/36/37 acceptance26/42/50. All five release assets, four application hashes, platform/signing metadata and bundled sounds/licenses were verified after publication. Tag is unsigned; no cryptographic tag-signature claim is made.

## Requirement mapping

| Requirement | Current evidence | Limits / follow-up |
| --- | --- | --- |
| Public MIT repository, pinned Flutter/Dart, lockfile, architecture | Public repo metadata/topics/license rechecked; Flutter 3.50.1, strict analysis and Drift/Riverpod source verified; release assets match tagged source | None for this gate |
| Main green before UI implementation | Bootstrap quality47317773052 succeeded before UI; exact merged-main workflows all pass | None for this gate |
| Alarm CRUD, recurrence, label, inheritance and durable settings | 144-test host suite; joined production import/native CRUD integration passes in final API26/36/37 jobs | Physical-device behavior not tested |
| Next alarm, themes, accessible editor/navigation | 16 host presentation flows; target37 app on API36 passes semantic navigation through home, sounds and editor, with all three screenshots visually inspected | Physical devices unavailable |
| Native Android exact scheduling independent of Dart; latest stable target | Final device run47397327193 passes26/42/50 checks on API26/36/37, including dead-process delivery. API37 all8 positive audio-policy phases pass | Physical audibility not tested |
| Snooze, disabled snooze, dismiss and vibration controls | API36 actual snooze/second activation, disabled one-shot retention, dismiss; native source uses vibrator and alarm audio attributes | Physical audible/vibration behavior remains not tested |
| Force-stop | API36 verifies Android marks package stopped and suppresses delivery through trigger plus eight seconds; app relaunch recovers | No claim of delivery through Android force-stop |
| Exact/notification/full-screen permission handling and battery guidance | Current API26/36/37 permission acceptance; host settings/full-screen action tests; compiled permission/receiver manifest inspected | Manual system-settings UI and OEM behavior not tested |
| Boot/update/time/timezone/DST reconciliation | 11 JVM timeline/7 revision tests, domain recurrence tests; receivers registered; final actual reboot passes on API26/36/37 | Physical-device clock/boot behavior not tested |
| Direct Boot and safe legacy migration | 15 storage/2 locked-audio JVM tests; final API36/37 both prove RUNNING_LOCKED generated fallback, post-unlock CE playback and cleared PIN/zero pending | Legacy upgrade migration remains unit-tested; physical Direct Boot not tested |
| Bundled original sounds, missing-file fallback | Sound licenses recorded; metadata checked; API36 actual missing-primary fallback passes | No physical-device audio claim |
| MP3/WAV/M4A/AAC private import, decode validation | Current API26/36/37 joined production importer/private WAV native ring/history/CRUD/fallback regression passes | Physical codec/output and iOS picker runtime not tested |
| Collections, preview, weights and history UI | Host collection CRUD, weight validation and actual-only history tests pass; preview uses just_audio | Physical preview/output behavior not tested |
| Six shuffle modes and six frequencies | 51 domain tests; 20 native selection tests; actual API36 activation counters pass | Finite horizons and schedule-time smart recency remain documented limits |
| Projected plans separate from actual events | Host replay/outbox/conflict/fallback regressions; native revision and retained-state tests | Native device concurrency beyond exercised scenarios remains a limit |
| Opt-in licensed online provider and stored attribution | Injected provider/license tests plus live CC BY download, stored attribution/hash, desktop decode and actual API36 mobile cached native ring with HTTP closed | iOS online codec/device behavior remains not tested |
| Offline verified cache, retries, cancellation, eviction, exclude-played | Host filesystem/SQLite/transport tests; five planning/retention regressions verify checksums, played exclusion and retained snoozes | Files changed after verification still require native fallback |
| iOS26+ AlarmKit evaluation and older notification fallback | Apple assessment; final47397327187 passes all5 named RunnerTests,144 host tests and unsigned simulator compilation using SDK26.5 | Actual Apple delivery/permissions remain not tested |
| Foreground native delivery updates Flutter controls | Three incoming-channel host tests plus full 16-test presentation run | Real Apple callback/runtime execution |
| Signed/unsigned artifact honesty | Original release archives inspected; release-signed APK/AAB added2026-12-10 and verified after download against the permanent certificate, with unchanged application payloads. Original unsigned/debug artifacts retained. iOS ZIP has universal simulator/min15/version0.1.0+1/no signature/AlarmKit | See signed-build addendum; no physical-device IPA claimed |
| Required pinned CI and reports | All6 final PR gates, exact merge main builds and all7 tagged release jobs pass; quality144 Dart/27 Python, clean format/analyze, native Android55/iOS5 and API26/36/37 acceptance | Physical-device verification remains separate |
| PRs, squash merge and issues/milestones | PR16 merged after6 strict checks; linear history and preserved feature branch verified. Release ticket9 and v0.1.0 milestone closed after actual asset audit | Future milestones preserved; no branch deletion or additional force push |
| README/screenshots and contributor/platform/release docs | Guides/templates exist; three verified API36 screenshots included; download/signing guidance and release consistency checked | None for this gate |
| v0.1.0 prerelease with checksums | Non-draft prerelease at exactcc9e665; original5 assets preserved,3 signed-build additions bring total8. Original4 plus new2 application hashes/sizes/server digests verified | See release records below; no stable release published |

Physical Android and iOS devices are unavailable. Physical-device ringing,
Silent/Focus behavior and OEM restrictions remain explicitly **not tested**;
the specification permits reporting those limits instead of inventing evidence.
Optional Android library scanning and nightly automation are omitted.

## Original published artifact record

Verification date: 2026-12-05. Release source: `cc9e665ee1a78691c1619a7ab198953f2d7d4bf5`.
The fifth asset, `SHA256SUMS.txt`, contains these four application hashes.

| Download | SHA-256 |
| --- | --- |
| `smart-shuffle-alarm-android-debug-0.1.0+1.apk` | `7018b080db37a65a9ae9a449b59d0ea38f02e1dd1f6987ed8922ffaceeb40fc0` |
| `smart-shuffle-alarm-android-release-unsigned-0.1.0+1.apk` | `8c0e74459aa49e1f58ee79608ef6a19bf7dbd91fcd89252e5ef9258d20d78df0` |
| `smart-shuffle-alarm-android-release-unsigned-0.1.0+1.aab` | `b0ea282a80d35d467c5225717e35ed8c28611f56de26ba5b084468746fecbfcf` |
| `smart-shuffle-alarm-ios-simulator-unsigned-0.1.0+1.zip` | `67b76f56d2b7a32e869d20892a4ea8f511d664f052e9bbedaeb375745f13a6ec` |

The original Android debug APK is signed with a CI debug key. Original release
APK/AAB are unsigned; signed additions are recorded below. The iOS ZIP contains a simulator
application for macOS/Xcode, not an IPA for an iPhone. Tag and release are
immutable application-source references; later documentation updates do not
change the published binaries.

## Signed Android build addendum - 2026-12-10

**Integration-tested signing/publication:** the release now includes a ready-to-install
signed APK and signed AAB plus `SHA256SUMS-signed.txt`. Original five asset IDs,
digests and sizes were preserved; no source tag changed. APK v2/v3 signatures,
4KB ZIP/16KB native-page alignment and strict AAB verification against the
provisioned keystore/alias pass. Every non-signature application ZIP entry
matches the original tested unsigned build. Fresh downloads match both hashes
and verify against the same permanent certificate. Physical installation/ringing
of these signed downloads remains not tested; prior emulator evidence applies
to the unchanged application payload.

Certificate SHA-256: `82e839c0440ed55208eacd2973851d771bb3e8b2559b50d71b05a67626c08dad`.

| Signed download | SHA-256 |
| --- | --- |
| `smart-shuffle-alarm-android-release-signed-0.1.0+1.apk` | `bf8915a654b8a20b125f9baab23fa8d7d0b0ff34758ffd12b9138e65377f2c69` |
| `smart-shuffle-alarm-android-release-signed-0.1.0+1.aab` | `4191305ec32d0a3a153c127295933e61affddd036e17b5dbf72a372c5e3c0a3b` |

The first switch from a CI debug preview requires uninstalling that preview
because its certificate differs. Later release-signed versions reuse this key
and increase the version code. The iOS simulator artifact is unchanged.
