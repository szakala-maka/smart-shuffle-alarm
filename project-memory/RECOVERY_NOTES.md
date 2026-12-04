# Recovery Notes

Current resume pointer. Older checkpoints are preserved in [the historical archive](archive/RECOVERY_NOTES-2026-12-04-before-f232319.md). Read CURRENT_STATE.md for trusted facts and RESEARCH_LOG.md for evidence.

## 2026-12-04 - Locked routing proven; teardown correlation prepared

- Branch feature/native-alarm-foundation, published07155f1; ready PR16/manual merge/watch until merged active. Main28f7c13 unchanged; no tag/release.6 checks required. Auto-delete merged branches disabled/verified; preserve branch. Neutral contributor identity on commits; no new force-push.
- 071 quality144 Dart+19 Python and Android/API26 pass; API26 report26/26 clean. API37 actually proves locked fallback routing on observation3, RUNNING_LOCKED, and routed/unmuted CE playback after unlock. PIN cleanup/0 pending/no errors. Evidence build/qa/ci-api37-07155f1. iOS and API36 pending at last PR read.
- API37 overall FAILED on historical teardown mute: native dismiss17:30:03.962, old-player mute17:30:04.262/release04.366; new activation17:30:25.007 routed/unmuted. Prepared correction only separates exact full/reason0 alarm mute within2s after native stop, before current activation and no intervening ring. Active/pre-dismiss/unknown/uncorrelated errors remain fatal; current positive route still required.27 tests pass and actual final snapshot replays positively. All raw diagnostics retained. New full CI still required. Issue40 created/milestoned/linked. No native/Dart/permission changes.
- Current jobs before next push: quality47385105535/job145223244582; Android47385105561/job145223244396; devices47385105530 API26job145223245098/API36job145223245024/API37job145223244378; iOS47385105613/job145226468757 live at host tests when last probed. No delegates/local sessions active. Shared5554 normal target37 app healthy;5556 preserved. Never local reboot/PIN.
- Feature tickets1-15 are v0.1.0; all issues linked. PR closes implemented features1-8/10-15 and bugs17-39 on merge, excludes release9 until actual publication/asset audit. Add40 to closing refs when updating PR.
- Local release draft build/qa/prerelease-download-notes.md (remove final editorial sentence/preserve generated notes on actual release). Audit helpers build/qa/inspect_android.py, inspect_ios.py, verify_release.py ready; latter6 guard tests pass and iOS verifier passed retained41c801b archive/hash. Real release still absent.

## Next recommended step

Commit/push journal-correlation helper+evidence with neutral identity; immediately link PR16 URL, update body/closing40. Inspect6 fresh gates and actual API37 locked/post-unlock/cleanup evidence; fix real failures without weakening checks. Finish acceptance docs, squash merge, verify main green, authorized v0.1.0 prerelease/tag/assets/checksums. Do not mark the goal complete early.
