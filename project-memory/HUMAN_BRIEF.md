# Human Brief

Last updated: 2026-12-10
Last synced with:
- `project-memory/CURRENT_STATE.md`: 2026-12-10 system UI/widget request
- `project-memory/ROADMAP.md`: previous delivery plan, completed main gates confirmed
- latest `project-memory/DECISION_LOG.md`: 2026-12-10 system colours and compact alarms
- latest `project-memory/RESEARCH_LOG.md`: 2026-12-10 host/native test and signing CI evidence
- latest `project-memory/RECOVERY_NOTES.md`: 2026-12-10 UI/widget checkpoint

The current request simplifies the app to an alarm list, follows system colours, and adds an Android home widget. Implementation is merged; the tagged0.1.1 workflow blocked publication on a genuine API37 audio restriction during unlock. A dedicated-alarm permission fix is being validated for0.1.2; signed0.1.0 remains available.

## Tracked threads

| Work | Status | Next action | Canonical source |
| --- | --- | --- | --- |
| Smart Shuffle Alarm | UI and3 widgets merged; tagged0.1.1 blocked by API37 unlock audio | Validate dedicated alarm permission fix and publish0.1.2 after protected gates | CURRENT_STATE.md / RECOVERY_NOTES.md |

Smart Shuffle Alarm v0.1.0 is available as a public prerelease. It includes native
alarms, configurable shuffle, imports/collections/history, and optional licensed
offline audio. Tagged quality/platform/emulator checks passed. All five release
files were downloaded; application hashes, platform and signing claims verified.
See docs/ACCEPTANCE.md for proof and RESEARCH_LOG.md for methods and limitations.

A signed Android release APK/AAB is now published and verified. Original
unsigned/debug artifacts are retained; the iOS ZIP is for the macOS/Xcode simulator, not an iPhone IPA.
Physical ringing and real Apple delivery/Silent/Focus/OEM restrictions remain
not tested. Android force-stop suppresses delivery; finite prepared sound choices
need replenishment by reopening the app. No Clock-app parity is claimed.

Release ticket9 and milestone v0.1.0 are closed, documentation merged, and final
main checks passed. The new request is for already-signed Android release builds.
One permanent key was authorized/provisioned, with a private backup and Actions
secrets. Signed downloads/signatures/hashes/payload equality are verified. Forty
helper tests pass; PR43 will enforce signed-only publication and the pinned
identity. Its real signing CI/merge remains pending; no human approval is outstanding.
Architecture and application source are unchanged.
