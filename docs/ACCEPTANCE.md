# Requirement acceptance audit

This maps the original specification to executed evidence and remaining gates.
Prepared code or tests alone do not prove delivery. The goal remains open until
the required platform gates and release checks finish. Evidence details and
commands are in [Progress](PROGRESS.md) and the platform guides.

| Requirement | Current evidence | Remaining acceptance |
| --- | --- | --- |
| Public MIT repository, pinned Flutter/Dart, lockfile, architecture | Public repo metadata/topics/license rechecked; Flutter 3.50.1, strict analysis and Drift/Riverpod source verified | Final release-head inspection |
| Main green before UI implementation | Bootstrap quality run 47317773052 succeeded before UI work | Final main CI after squash merge |
| Alarm CRUD, recurrence, label, inheritance and durable settings | 144-test host suite; joined production import/native CRUD integration passes in API26/36/37 jobs at a5b3865 | Final-head gates after documentation/workflow correction |
| Next alarm, themes, accessible editor/navigation | 16 host presentation flows; target37 app on API36 passes semantic navigation through home, sounds and editor, with all three screenshots visually inspected | Final release consistency review; physical devices unavailable |
| Native Android exact scheduling independent of Dart; latest stable target | a5b3865 device run47389805420 passes26/42/50 checks on API26/36/37, including dead-process delivery. API37 all8 positive audio-policy phases pass | Final-head gates after documentation/workflow correction; physical audibility not tested |
| Snooze, disabled snooze, dismiss and vibration controls | API36 actual snooze/second activation, disabled one-shot retention, dismiss; native source uses vibrator and alarm audio attributes | Physical audible/vibration behavior remains not tested |
| Force-stop | API36 verifies Android marks package stopped and suppresses delivery through trigger plus eight seconds; app relaunch recovers | No claim of delivery through Android force-stop |
| Exact/notification/full-screen permission handling and battery guidance | Current API26/36/37 permission acceptance; host settings/full-screen action tests; compiled permission/receiver manifest inspected | Manual system-settings UI and OEM behavior not tested |
| Boot/update/time/timezone/DST reconciliation | 11 JVM timeline/7 revision tests, domain recurrence tests; receivers registered; a5b3865 actual reboot passes on API26/36/37 | Physical-device clock/boot behavior not tested |
| Direct Boot and safe legacy migration | 15 storage/2 locked-audio JVM tests; a5b3865 API36/37 both prove RUNNING_LOCKED generated fallback, post-unlock CE playback and cleared PIN/zero pending | Legacy upgrade migration remains unit-tested; physical Direct Boot not tested |
| Bundled original sounds, missing-file fallback | Sound licenses recorded; metadata checked; API36 actual missing-primary fallback passes | No physical-device audio claim |
| MP3/WAV/M4A/AAC private import, decode validation | Current API26/36/37 joined production importer/private WAV native ring/history/CRUD/fallback regression passes | Physical codec/output and iOS picker runtime not tested |
| Collections, preview, weights and history UI | Host collection CRUD, weight validation and actual-only history tests pass; preview uses just_audio | Physical preview/output behavior not tested |
| Six shuffle modes and six frequencies | 51 domain tests; 20 native selection tests; actual API36 activation counters pass | Finite horizons and schedule-time smart recency remain documented limits |
| Projected plans separate from actual events | Host replay/outbox/conflict/fallback regressions; native revision and retained-state tests | Native device concurrency beyond exercised scenarios remains a limit |
| Opt-in licensed online provider and stored attribution | Injected provider/license tests plus live CC BY download, stored attribution/hash, desktop decode and actual API36 mobile cached native ring with HTTP closed | iOS online codec/device behavior remains not tested |
| Offline verified cache, retries, cancellation, eviction, exclude-played | Host filesystem/SQLite/transport tests; five planning/retention regressions verify checksums, played exclusion and retained snoozes | Files changed after verification still require native fallback |
| iOS26+ AlarmKit evaluation and older notification fallback | Apple assessment; prior41c801b all5 RunnerTests pass. Current a5b3865 host144/unsigned simulator compilation pass; native tests cancelled at30-minute job limit | New45-minute finite job must complete native tests/artifacts; Apple delivery/permissions remain not tested |
| Foreground native delivery updates Flutter controls | Three incoming-channel host tests plus full 16-test presentation run | Real Apple callback/runtime execution |
| Signed/unsigned artifact honesty | a5b3865 Android CI archives inspected: signed debug APK, unsigned release APK/AAB, valid CRCs/3 ABIs/source WAVs, min26/target37/compile37/version0.1.0+1 | Prior iOS ZIP has universal simulator/min15/version0.1.0+1/no signature/AlarmKit; final release assets still required |
| Required pinned CI and reports | a5b3865 quality144 Dart/27 Python, clean format/analyze, Android and API26/36/37 pass | iOS deadline corrected; all6 final-head checks must pass before merge |
| PRs, squash merge and issues/milestones | Ready PR16;6 strict checks/linear history; implemented feature/bug tickets aligned to v0.1.0 and merge-closing refs. Auto-delete branches disabled | Squash only after checks; preserve branch; verify main and actual release before closing9 |
| README/screenshots and contributor/platform/release docs | Guides/templates exist; three verified API36 screenshots included | Final release artifact consistency review |
| v0.1.0 prerelease with checksums | Test-gated prerelease workflow; six isolated publisher cases verify tag/stable/artifact/signing guards, prerelease flags and checksums without publishing | Publish only after gates, then inspect actual tag, target, assets and SHA256 sums |

Physical Android and iOS devices are unavailable. Physical-device ringing,
Silent/Focus behavior and OEM restrictions remain explicitly **not tested**;
the specification permits reporting those limits instead of inventing evidence.
Optional Android library scanning and nightly automation are omitted.
