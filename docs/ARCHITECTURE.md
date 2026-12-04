# Architecture

Feature-first Clean Architecture. Domain models, recurrence, shuffle and planning
are pure Dart; only the application boundary initializes timezone data and
accesses files/platform APIs. Riverpod owns presentation state. Drift/SQLite
stores versioned domain JSON and an idempotent native-event ledger.

## Scheduling boundary

The planner resolves 14 occurrences per enabled alarm, including ordered
fallback URIs and snooze branches. Native platform storage holds a durable copy;
Dart is never required to start Android ringing. Android consumes exact alarms
and records actual playback/actions. On launch/resume, the application commits
events to Drift before acknowledging them, then reconciles the complete plan.
A failed OS schedule remains in the outbox for retry. Planned state and actual
playback history are distinct.

Sounds are **selected at schedule time**. Android performs fallback/consumption
at **ring time**; this is not Dart selection at ring time. Native finite-horizon
extension and conditional shuffle limits are stated in the platform guide.
The iOS path, authorization and notification limits are documented separately.

## Storage and privacy

- Local SQLite documents: alarms, settings, sounds, collections, history,
  confirmed shuffle state, occurrence state and schedule outbox.
- Native Android atomic JSON: plans, recurrence definitions, pending snoozes,
  active alarms and events, accessible independently of Flutter.
- iOS native persistent scheduling data plus Library/Sounds.
- Imported sounds are copied to application storage and decoded before use.
- Original CC0 fallback audio is bundled. Missing/unplayable files cannot block
  traversal to fallback. Ringing never depends on network access.
- Provider keys, when configured, belong in OS secure storage. No analytics or
  built-in API keys.

## Verification

Evidence and the current phase live in `docs/PROGRESS.md`. Unit tests verify
logic, host integration tests verify persistence/replay, and emulator tests
verify native OS behavior. Only physical hardware can substantiate physical
ring behavior. None of these levels is interchangeable.
