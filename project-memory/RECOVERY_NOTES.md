# Recovery Notes

Current resume pointer. Older checkpoints are preserved in [the historical archive](archive/RECOVERY_NOTES-2026-12-04-before-f232319.md). Read CURRENT_STATE.md for trusted facts and RESEARCH_LOG.md for evidence.

## 2026-12-04 - API37 six audio phases pass; root reconnect fix ready

- Branch feature/native-alarm-foundation, published7d2cc66; PR16 ready, manual merge only, persistent watch until merged active. Main28f7c13 unchanged; no release/tag. Six strict checks intact; do not loop/re-register PR watch.
- 7d2cc66 quality144 Dart+9 Python and Android/API26/API36 pass. Inspected machine report and target37 Android archives: correct version/min/target, signatures, all3 ABIs and4 source-identical sounds. API37 joined import/native CRUD and6 audio phases pass with actual routed/unmuted alarm player/default policy, including dead-process and reboot.
- API37 then FAILED at adb root after credentialed reboot: closed/offline connection. Cleanup also failed offline, so no locked-boot/post-unlock/PIN-clear pass claimed. Dedicated CI AVD disposed; shared local devices untouched. Downloaded build/qa/ci-api37-7d2cc66; canonical details in latest RESEARCH_LOG.
- Prepared fix: android_adb_readiness.ensure_adb_root retries known transport errors inside finite deadline, proves id -u root and rejects denial/unknown errors; cleanup recovers transport before PIN clear.15 Python tests pass including6 new transport regressions. Unlock XML uses bounded stale-free retries. capture_android_screenshots.py fix has actual3-screen target37/API36 success, images visually checked. No native/Dart app or permission changes. Compile/actionlint/diff clean. Issue38 created/milestoned/linked. Prior publisher6 guard cases pass; issues23-38 assigned v0.1.0.
- iOS47376901155/job145194286456 was still pending at last PR read; previous f232319 iOS unsigned/native5 pass. No delegates or local sessions active. Shared5554 normal target37 app remains healthy; preserve5556, never local reboot/PIN.

## Next recommended step

Commit/push helper+evidence changes with neutral contributor identity and immediately link PR16 URL. Inspect all six fresh gates, actual API37 locked/post-unlock audio and cleanup. Then finish audit/docs, squash merge, verify main green, authorized v0.1.0 prerelease/tag/assets/checksums. Do not mark the goal complete early.
