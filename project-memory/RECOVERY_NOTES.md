# Recovery Notes

Current resume pointer. Older checkpoints are preserved in [the historical archive](archive/RECOVERY_NOTES-2026-12-04-before-f232319.md). Read CURRENT_STATE.md for trusted facts and RESEARCH_LOG.md for evidence.

## 2026-12-04 - API37 acceptance correction ready to publish

- Branch feature/native-alarm-foundation, published source f232319. Main remains28f7c13; no release/tag. All six protected checks intact. PR16 watch remains active until merged; do not re-register or run PR polling loops.
- f232319 quality/Android/iOS/API26/API36 pass. Inspected actual reports: API26=26, API36=42 with genuine Direct Boot and clean credential/pending cleanup; iOS unsigned SDK26.5 build and5 named RunnerTests. Target37 Android CI artifacts CRC/signature/min/target claims inspected. Canonical evidence: latest RESEARCH_LOG entry.
- API37 joined import/native CRUD passed, but native acceptance stopped at background-ring AudioHardening diagnostics. Stable AOSP confirms ?would be? reason4 means granted ALARM exemption; matching player was started/routed/unmuted. Prepared correction only permits those two exact package/UID forms and requires positive current playback/default policy. Rejects actual/unknown blocking. Nine Python tests pass, actual snapshots replay positively, Python/actionlint/diff checks pass. Full API37 remaining lifecycle/Direct Boot still required.
- New code: tool/android_audio_policy.py and tool/tests/test_android_audio_policy.py; helper integrated in android_acceptance.py; required quality job runs Python suite. Docs/progress/acceptance/task graph updated. Neutral contributor identity on commits. Historical recovery retained in linked archive, not deleted.
- No delegates or local build/emulator sessions running. Shared5554 remains normal target37 app on API36. Preserve5556/other workloads. Never reboot/set PIN locally; disposable CI only. SDK/AVDs migration complete via C: junctions.

## Next recommended step

Commit/push correction and immediately link full PR URL, inspect new API37 report and all six final-head gates, finish acceptance audit, ready+squash PR, verify main green, authorized v0.1.0 prerelease/tag/assets/checksums. Do not mark the goal complete early.
