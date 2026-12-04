# Recovery Notes

Current resume pointer. Older checkpoints are preserved in [the historical archive](archive/RECOVERY_NOTES-2026-12-04-before-f232319.md). Read CURRENT_STATE.md for trusted facts and RESEARCH_LOG.md for evidence.

## 2026-12-04 - Locked fallback observed; route-readiness change prepared

- Branch feature/native-alarm-foundation, published8cc7626; PR16 ready, manual merge, watch active until merged. Main28f7c13 unchanged; no tag/release. Required6 checks intact. Auto-delete merged branches nowfalse (verified); preserve feature branch. Neutral contributor identity on commits; no new force-push.
- 8cc quality144 Dart+15 Python and Android/API26/API36 pass. API26 actual report26/26 clean. API37 root recovery succeeds before/after credentialed reboot (2 attempts each), proves RUNNING_LOCKED native-fallback://self-made ring/event/FGS, and cleanup clears PIN with0 pending/no errors. Latest evidence build/qa/ci-api37-8cc7626.
- API37 still FAILED locked audio check: first snapshot player started/unmuted, focus held, default policy/no rejections, but deviceIds empty. No positive output route or post-unlock custom playback proven. Route-publication delay is only a hypothesis. New await_audio_policy preserves all snapshots and briefly waits for routing; actual/unknown rejection/mute/override immediate fatal, permanent missing route still fails.19 Python tests pass including4 new observation cases. No native/Dart/permission changes. Issue39 created/milestoned/linked. Compile/actionlint/diff clean.
- iOS47380878416/job145208597888 was pending at last PR inspection; earlier f232319 native5/unsigned simulator build verified. No delegates/local sessions active. Shared5554 normal target37 app remains healthy;5556 preserved. Never reboot/set PIN locally; disposable CI only.
- Local release draft build/qa/prerelease-download-notes.md explains artifacts/platform limits; remove last editorial sentence and preserve workflow-generated notes when actually publishing. Artifact verifiers build/qa/inspect_android.py and inspect_ios.py ready. iOS verifier passed retained41c801b universal simulator ZIP/AlarmKit/hash. Bulk artifacts on D:; source/compiler caches on C:.

## Next recommended step

Commit/push route-readiness helper+evidence with neutral identity; immediately link PR16 full URL. Inspect6 fresh gates and actual API37 routing/locked/post-unlock/cleanup evidence; fix real failures without weakening checks. Finish acceptance docs, squash merge, verify main green, authorized v0.1.0 prerelease/tag/assets/checksums. Do not mark the goal complete early.
