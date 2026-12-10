# Human Brief

Last updated: 2026-12-10
Last synced with:
- `project-memory/CURRENT_STATE.md`: 2026-12-10 signing request
- `project-memory/ROADMAP.md`: previous delivery plan, completed main gates confirmed
- latest `project-memory/DECISION_LOG.md`: 2026-12-10 persistent Android signing
- latest `project-memory/RESEARCH_LOG.md`: 2026-12-10 guards and missing key metadata
- latest `project-memory/RECOVERY_NOTES.md`: 2026-12-10 key-choice checkpoint

## Tracked threads

| Work | Status | Next action | Canonical source |
| --- | --- | --- | --- |
| Smart Shuffle Alarm | Prerelease/main verified; signed-release request active | Permanent Android key choice and actual signed build | CURRENT_STATE.md / docs/PROGRESS.md |

Smart Shuffle Alarm v0.1.0 is available as a public prerelease. It includes native
alarms, configurable shuffle, imports/collections/history, and optional licensed
offline audio. Tagged quality/platform/emulator checks passed. All five release
files were downloaded; application hashes, platform and signing claims verified.
See docs/ACCEPTANCE.md for proof and RESEARCH_LOG.md for methods and limitations.

The signed Android debug APK is an installable preview. Release APK/AAB are
unsigned; the iOS ZIP is for the macOS/Xcode simulator, not an iPhone IPA.
Physical ringing and real Apple delivery/Silent/Focus/OEM restrictions remain
not tested. Android force-stop suppresses delivery; finite prepared sound choices
need replenishment by reopening the app. No Clock-app parity is claimed.

Release ticket9 and milestone v0.1.0 are closed, documentation merged, and final
main checks passed. The new request is for already-signed Android release builds.
Signed-only publishing guards pass34 helper tests; no release key is configured.
The user must choose a new permanent key or an existing keystore before private
credential files/secrets are created. Actual signed publication remains pending.
Architecture and application source are unchanged.
