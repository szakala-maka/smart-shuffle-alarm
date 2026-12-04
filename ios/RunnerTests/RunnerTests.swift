import Foundation
import Testing
@testable import Runner

struct RunnerTests {

  private func entry(id: String = "alarm:1", at: Int64 = 1_900_000_000_000) -> NativeAlarmEntry {
    NativeAlarmEntry(id: id, alarmId: "alarm", fireAtMs: at, label: "Wake up",
      soundUris: ["file:///missing.wav", "asset:///assets/sounds/gentle.wav"],
      snoozeMinutes: 9, vibration: true, snoozeSoundUris: [["asset:///assets/sounds/bright.wav"]],
      recurrence: .init(hour: 7, minute: 30, weekdays: [1, 3, 5], timeZone: "Europe/Bucharest"))
  }

  @Test func wireRoundTripRetainsAbsoluteDateAndSnoozePlan() throws {
    let original = entry()
    let decoded = try JSONDecoder().decode(NativeAlarmEntry.self,
      from: JSONSerialization.data(withJSONObject: original.wire))
    #expect(decoded == original)
    try decoded.validate()
  }

  @Test func malformedSnoozeAndRecurrenceAreRejected() {
    var value = entry()
    value.snoozeMinutes = 0
    #expect(throws: (any Error).self) { try value.validate() }
    value.snoozeMinutes = nil
    value.recurrence?.weekdays = [0, 8]
    #expect(throws: (any Error).self) { try value.validate() }
    value.recurrence?.weekdays = [1]
    value.recurrence?.timeZone = "Not/AZone"
    #expect(throws: (any Error).self) { try value.validate() }
  }

  @Test @MainActor func planningDiscardsExpiredEntriesAndUsesStableTieOrdering() {
    let entries = [entry(id: "b", at: 20), entry(id: "expired", at: 10), entry(id: "a", at: 20)]
    #expect(NativeAlarmScheduler.orderedFuture(entries, after: 10).map(\.id) == ["a", "b"])
    #expect(NativeAlarmScheduler.regularLimit + NativeAlarmScheduler.snoozeReserve == 64)
    let id = NativeAlarmScheduler.systemId(for: "unicode-alarm-\u{23F0}:occurrence-1")
    #expect(UUID(uuidString: id) != nil)
    #expect(id == NativeAlarmScheduler.systemId(for: "unicode-alarm-\u{23F0}:occurrence-1"))
    #expect(id != NativeAlarmScheduler.systemId(for: "another-occurrence"))
  }

  @Test func recoveryJournalAndAcknowledgedEventKeysSurviveDiskEncoding() throws {
    var state = NativeAlarmState()
    let record = NativeAlarmRecord(entry: entry(), systemId: UUID().uuidString, backend: "notification")
    state.records = [record]
    state.replacement = [record]
    state.replacementAlarmsJSON = Data("[{\"id\":\"alarm\"}]".utf8)
    state.action = NativeAlarmAction(sourceId: record.systemId, snooze: record, atMs: 42)
    state.eventKeys.insert(record.systemId + ":ring")
    state.events = [] // Acknowledged events must not return after observing delivery again.
    let decoded = try JSONDecoder().decode(NativeAlarmState.self, from: JSONEncoder().encode(state))
    #expect(decoded.replacement?.first?.entry == record.entry)
    #expect(decoded.replacementAlarmsJSON == state.replacementAlarmsJSON)
    #expect(decoded.action?.sourceId == record.systemId)
    #expect(decoded.eventKeys == state.eventKeys)
    #expect(decoded.events.isEmpty)
  }

  @Test @MainActor func disabledDefinitionRetainsSnoozeButDeletionRemovesIt() {
    var snooze = NativeAlarmRecord(entry: entry(id: "new-snooze-id"), systemId: "snooze", backend: "notification")
    snooze.isSnooze = true
    snooze.snoozeIndex = 1
    snooze.plannedOccurrenceId = "original-plan-occurrence"
    snooze.phase = "pending"
    var active = NativeAlarmRecord(entry: entry(), systemId: "active", backend: "notification")
    active.phase = "active"
    #expect(NativeAlarmScheduler.retainedRecords([snooze, active], definitionIds: ["alarm"]).count == 2)
    #expect(NativeAlarmScheduler.retainedRecords([snooze, active], definitionIds: []).map(\.systemId) == ["active"])
    #expect(snooze.occurrenceId == "original-plan-occurrence")
    #expect(snooze.wire["snoozeCursor"] as? Int == 1)
    #expect(snooze.wire["isSnooze"] as? Bool == true)
  }

}
