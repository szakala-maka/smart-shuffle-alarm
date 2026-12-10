# Decision Log

## 2026-12-10 - Use the dedicated alarm permission after a genuine pre-stop restriction

- Context: v0.1.1 tagged release API37 report shows a real full/reason0 opControlAudio mute before the newly measured stop request, so the prior teardown hypothesis is insufficient. The fail-closed classifier blocks publication correctly. This app's core function is a user alarm clock; REQUIREMENTS.md permits SCHEDULE_EXACT_ALARM/USE_EXACT_ALARM.
- Decision: USE_EXACT_ALARM on API33+, SCHEDULE_EXACT_ALARM restricted to maxSdk32. Expose the native permission route; open exact special settings only on31/32. Add API32 emulator coverage for actual denied/granted reconciliation; API36/37 must schedule even with legacy app-op denied. Add an immediate same-activation audio check after unlock, before dismiss/replacement. Preserve current audio rejection classifier/default hardening, notification policy and key.
- Rationale: AOSP17 native tracks freeze the exemption at construction while foreground focus can skip refreshing the special-access permission cache. Normal clock permission does not depend on that lazy SCHEDULE cache. This is a source-supported mechanism, not proof of the emulator's exact revision; fresh runtime remains required. Alternatives rejected: widening teardown grace, ignoring the old pre-request mute, retrying until lucky, or spoofing app-ops/audio policy.
- Release decision: failed tagv0.1.1 remains immutable with no published release/assets. Correct source uses0.1.2+3/new milestone and must pass protected PR and its own tagged workflow. Never retag or publish the failed source manually. Revisit if current permission does not provide continuity, distribution eligibility changes, or API32 regression fails.

## 2026-12-10 - Offer several home-screen widget variants

- User answered the optional layout question with a request for several widgets, superseding the earlier single-clock default.
- Decision: offer three independent Android picker entries: Clock (2x1), Next alarm (2x2), Clock and next alarm (3x2). Shared native registration/projection/refresh remains the source of truth; each has its own layout/metadata and can coexist with the others.
- Rationale: separate picker choices avoid another configuration screen in the simplified app. Keep the existing combined provider identity so installed combined widgets are preserved. Standalone clocks have no alarm-storage/permission dependency; next-alarm widgets hide unconfirmed times.
- Risks/validation: shared observer cleanup must account for other variants; native inflation and registration checks cover all three types in24 configurations plus five alarm states. Launcher placement/taps/resizing remain device verification, not established by pure projection tests. Revisit if the user asks for alarm toggles, an analog clock, or more layout choices.

## 2026-12-10 - Use system colours and an alarm-first interface

- User direction: remove the Schedule presentation and excess text; keep a native-clock-like alarm list and add a widget.
- Decision: remove the schedule/countdown hero and promotional headings; keep short actionable failure/permission notices, edit/toggle controls and advanced settings behind an expansion. Move manual shuffle to the alarm editor overflow. Use the OS tonal palette for both appearances on Android12+, refreshing on resume/brightness changes; retain a readable fallback on unsupported systems. Add a native Android TextClock/next-alarm home widget using the persisted native snapshot, including retained snoozes.
- Alternatives: a Flutter-only widget would stop with the engine; duplicating scheduling inside a widget would risk divergence. Widget rendering is read-only and persistence hooks isolate its failures. An optional widget-layout question was unanswered during implementation; clock/next alarm is the chosen default, not a submitted user choice.
- Risks/validation: launcher behavior and physical delivery need device evidence. Pure projection tests cannot establish native inflation or launcher taps. Source version0.1.1+2 retains the permanent signing identity; never replace v0.1.0/tag/assets. Revisit if the user requests alarm-list/toggle widgets, iOS WidgetKit, or different navigation.

## 2026-12-10 - Publish Android releases with a persistent signing identity

- Context/user direction: already-signed versions are requested from now on; v0.1.0 release APK/AAB were unsigned and the CI debug key can vary between runs.
- Decision: require release-signed Android APK/AAB for future publication; refuse unsigned fallback. Keep unsigned branch/fork CI outputs available for contributors. Provision/reuse one permanent release key, keep it outside source control, and supply it through repository Actions secrets. Validate signatures before packaging.
- Alternatives: merely linking the debug APK does not provide a stable release identity; generating a fresh key per run would prevent updates. User subsequently explicitly authorized generating a new permanent key after declining the existing-keystore private card. One RSA4096 key was provisioned, kept privately outside Git with DPAPI-encrypted credential backup, and configured in the4 repository Actions secrets. Pin its public certificate and reuse it; never silently regenerate/rotate.
- Risks/validation: existing debug previews have a different certificate and cannot update in place to the first release-signed build. Future release updates need the same key and increasing version code. Forty helper tests pass, actual signed APK/AAB publication and fresh-download signature/hash/payload verification pass. Protected CI policy PR43 remains pending. Public certificate fingerprint is in android/release-signing-certificate.sha256; no private material is in Git. Revisit on an approved key rotation, Apple distribution request, or failed signing verification.

## 2026-12-04 - Target the released API37 major with retained compatibility gates

- Context: original specification requires the latest stable Android target. The initial36 target was validated on installed tooling, but a final source audit found the official Android17/API37 release announcement dated16June2026. SDK setup explicitly uses compileSdk/targetSdk37; stable SDK inventory includes platform37.0.
- Decision: compile/target37 with min26 retained, use exact SDK package37.0 for the latest-major emulator, preserve26/36 regression jobs, and require API37 before merge/release. Flutter/AGP/Kotlin pins remain unchanged.
- Alternatives: retaining36 would miss the requirement; selecting prerelease SDKs would add unsupported risk. Integer37 follows official target guidance; minor37.x package suffixes do not change targetSdk major.
- Risks/validation: Android17 background audio may fail silently; exact permission plus USAGE_ALARM/FGS is documented exempt, and acceptance captures per-phase hardening diagnostics. Local compile/JVM55 pass; actual API37 delivery/Direct Boot remains pending CI. Revisit on failed37 acceptance or a later stable major. Sources and executed commands live in RESEARCH_LOG.

This file records meaningful decisions and their rationale.

Use it when future readers may ask:

- why did we choose this?
- what alternatives were considered?
- what changed our mind?
- when should we revisit this?

Newest entries can go at the top or bottom, but stay consistent.

## Entry template

```md
## DEC-YYYY-MM-DD-001 - Short title

- date:
- decision:
- status: active | superseded | reversed | experimental
- context:
- alternatives considered:
- rationale:
- evidence:
- risks / tradeoffs:
- expected impact:
- human_brief_update: yes | no
- human_brief_reason:
- revisit when:
- related files:
```

## DEC-2026-12-04-001 - Initial memory structure

- date: 2026-12-04
- decision: Use separated continuity documents instead of relying on chat history or a single README.
- status: active
- context: Long-running work needs to survive chat loss, model migration, and interrupted research sessions.
- alternatives considered:
  - keep everything in chat history
  - keep everything in README
  - keep informal notes only
- rationale: Separating current truth, plans, decisions, evidence, hypotheses, human summaries, and recovery notes reduces context drift.
- evidence: This workspace was initialized from a continuity memory template.
- risks / tradeoffs: More files require clearer routing rules.
- expected impact: Easier recovery and safer handoff between humans and models.
- human_brief_update: yes
- human_brief_reason: The project structure and decision surface changed for any human joining the workspace.
- revisit when: The file set feels too heavy, duplicated, or underused.
- related files:
  - `DOCS_GUIDE.md`
  - `CONTEXT_MANIFEST.md`
