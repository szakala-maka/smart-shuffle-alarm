# Roadmap

## Active delivery plan — 2026-12-04

The dependency graph and phase evidence are canonical in `docs/PROGRESS.md`.
Implementation streams have handed off. Remaining acceptance work:

1. Push final integration and pass quality, Android builds/JVM tests, iOSSDK26+ simulator build, and API26/API36 device tests on PR16. Fix actual failures; resource-interrupted tests are not passes.
2. Inspect real emulator ring/reboot/import/fallback evidence and screenshots; add verified screenshots to README. If local disk permits, launch the CI x64 APK on the authorized shared emulator5554 without disturbing5556.
3. Squash only after required checks pass; keep main green. Finish signing documentation and tag/verify the authorized v0.1.0 prerelease/artifacts. Real IPA requires signing credentials; physical-device behavior stays explicitly not tested until hardware is available.
4. Revisit documented finite-horizon, iOS delivery-history/OS limits and storage retention based on device evidence, without promising unavailable OS behavior.

Last updated: 2026-12-04

This file records planned work and priorities. It is not proof that something is true or complete.

## Current objective

<!-- What are we trying to accomplish next? -->

## Now

Items actively being worked on.

| ID | Task | Why now | Owner | Status | Exit condition |
| --- | --- | --- | --- | --- | --- |
| NOW-001 |  |  |  | not started |  |

## Next

Items that should follow after the current objective.

| ID | Task | Dependency | Priority | Exit condition |
| --- | --- | --- | --- | --- |
| NXT-001 |  |  | medium |  |

## Later

Useful work that is not yet worth prioritizing.

| ID | Task | Why deferred | Revisit when |
| --- | --- | --- | --- |
| LTR-001 |  |  |  |

## Blockers

| ID | Blocker | Impact | Current workaround | Needed decision/action |
| --- | --- | --- | --- | --- |
| BLK-001 |  |  |  |  |

## Dropped or intentionally paused

| ID | Item | Reason | Revisit condition |
| --- | --- | --- | --- |
| DRP-001 |  |  |  |

## Recently completed

Keep this short. Detailed rationale belongs in `project-memory/DECISION_LOG.md`; detailed evidence belongs in `project-memory/RESEARCH_LOG.md`.

| Date | Item | Link |
| --- | --- | --- |
| 2026-12-04 |  |  |
