# Requirement acceptance audit

This maps the original specification to executed evidence and remaining gates.
Prepared code or tests alone do not prove delivery. The goal remains open until
the required platform gates and release checks finish. Evidence details and
commands are in [Progress](PROGRESS.md) and the platform guides.

| Requirement | Current evidence | Remaining acceptance |
| --- | --- | --- |
| Public MIT repository, pinned Flutter/Dart, lockfile, architecture | Public repo metadata/topics/license rechecked; Flutter 3.50.1, strict analysis and Drift/Riverpod source verified | Final release-head inspection |
| Main green before UI implementation | Bootstrap quality run 47317773052 succeeded before UI work | Final main CI after squash merge |
| Alarm CRUD, recurrence, label, inheritance and durable settings | Host SQLite/application and presentation tests; native schedule CRUD integration on API26 in earlier CI | Source706f64c integrated import/ring and API26/36 acceptance pass; refreshed final-source gates remain required |
| Next alarm, themes, accessible editor/navigation | 16 host presentation flows; target37 app on API36 passes semantic navigation through home, sounds and editor, with all three screenshots visually inspected | Final release consistency review; physical devices unavailable |
| Native Android exact scheduling independent of Dart; latest stable target | API26/36 pass; API37 passes import/native CRUD and six actual unmuted audio observations through reboot. At8cc7626 root recovery, locked-user generated fallback and clean credential cleanup are observed | Locked audio snapshot lacks a positive output-device ID; bounded observation and complete routed/post-unlock final-head runtime remain required |
| Snooze, disabled snooze, dismiss and vibration controls | API36 actual snooze/second activation, disabled one-shot retention, dismiss; native source uses vibrator and alarm audio attributes | Physical audible/vibration behavior remains not tested |
| Force-stop | API36 verifies Android marks package stopped and suppresses delivery through trigger plus eight seconds; app relaunch recovers | No claim of delivery through Android force-stop |
| Exact/notification/full-screen permission handling and battery guidance | API36 exact and notification revocation/regrant checks pass; settings and full-screen action host tests pass | Latest CI permission/full-screen evidence; OEM behavior not tested |
| Boot/update/time/timezone/DST reconciliation | 11 JVM timeline tests, 7 revision tests, domain recurrence tests; receivers registered | API26/36 actual reboot verified in run47356556827; API36 also verifies before-first-unlock fallback |
| Direct Boot and safe legacy migration | Native compilation and 15 storage/2 audio-policy JVM tests pass; DP status verified on API36 | Run47356556827 API36 passes42: RUNNING_LOCKED generated fallback, post-unlock CE playback, credential cleanup; legacy upgrade migration remains unit-tested |
| Bundled original sounds, missing-file fallback | Sound licenses recorded; metadata checked; API36 actual missing-primary fallback passes | No physical-device audio claim |
| MP3/WAV/M4A/AAC private import, decode validation | API36 production importer prepares all four formats; private imported WAV actually rings, dismisses and replays into history | Joined import/native ring regression passes in both API26/36 CI jobs at706f64c |
| Collections, preview, weights and history UI | Host collection CRUD, weight validation and actual-only history tests pass; preview uses just_audio | Physical preview/output behavior not tested |
| Six shuffle modes and six frequencies | 51 domain tests; 20 native selection tests; actual API36 activation counters pass | Finite horizons and schedule-time smart recency remain documented limits |
| Projected plans separate from actual events | Host replay/outbox/conflict/fallback regressions; native revision and retained-state tests | Native device concurrency beyond exercised scenarios remains a limit |
| Opt-in licensed online provider and stored attribution | Injected provider/license tests plus live CC BY download, stored attribution/hash, desktop decode and actual API36 mobile cached native ring with HTTP closed | iOS online codec/device behavior remains not tested |
| Offline verified cache, retries, cancellation, eviction, exclude-played | Host filesystem/SQLite/transport tests; five planning/retention regressions verify checksums, played exclusion and retained snoozes | Files changed after verification still require native fallback |
| iOS26+ AlarmKit evaluation and older notification fallback | Apple sources assessed in IOS.md; native source and honest Silent/Focus/audio/horizon limitations | 41c801b macOS47364544095 passes unsigned compilation and all5 RunnerTests; actual Apple delivery/permissions remain not tested |
| Foreground native delivery updates Flutter controls | Three incoming-channel host tests plus full 16-test presentation run | Real Apple callback/runtime execution |
| Signed/unsigned artifact honesty | 7d2cc66 Android CI archives inspected: signed debug APK, unsigned release APK/AAB, valid CRCs, all3 ABIs and source-identical bundled sounds; APK manifests min26/target37/compile37/version0.1.0+1 | 41c801b iOS ZIP inspected: ARM64/x86_64 simulator/min15/version0.1.0+1/no app signature/AlarmKit linked; final release assets still required |
| Required pinned CI and reports | At8cc7626 quality confirms144 Dart/15 Python tests, clean formatting/analysis; Android/API26/API36 pass. Local Python suite now19 after route-readiness regression coverage | New observation/helper source must pass all six required checks; full API37 routed Direct Boot/post-unlock evidence remains required |
| PRs, squash merge and issues/milestones | PR16 ready, manual merge; six strict required checks, linear-history protection, feature/bug issues and version milestones verified; fixes23-37 assigned to v0.1.0 | Inspect required checks, squash merge, verify main |
| README/screenshots and contributor/platform/release docs | Guides/templates exist; three verified API36 screenshots included | Final release artifact consistency review |
| v0.1.0 prerelease with checksums | Test-gated prerelease workflow; six isolated publisher cases verify tag/stable/artifact/signing guards, prerelease flags and checksums without publishing | Publish only after gates, then inspect actual tag, target, assets and SHA256 sums |

Physical Android and iOS devices are unavailable. Physical-device ringing,
Silent/Focus behavior and OEM restrictions remain explicitly **not tested**;
the specification permits reporting those limits instead of inventing evidence.
Optional Android library scanning and nightly automation are omitted.
