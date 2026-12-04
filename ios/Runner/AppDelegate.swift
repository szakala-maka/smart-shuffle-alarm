import Flutter
import UIKit
import UserNotifications
import AVFoundation
import CryptoKit
#if canImport(AlarmKit)
import AlarmKit
import ActivityKit
import AppIntents
import SwiftUI
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    NativeAlarmScheduler.shared.start()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NativeAlarmScheduler") {
      NativeAlarmScheduler.shared.register(with: registrar)
    }
  }
}

// Kept in this source file so the existing Runner Sources phase compiles the bridge.
// Dart plans sounds ahead of time; neither backend executes Dart when an alert fires.
struct NativeAlarmEntry: Codable, Equatable {
  struct Recurrence: Codable, Equatable {
    var hour: Int
    var minute: Int
    var weekdays: [Int]
    var timeZone: String
  }
  var id: String
  var alarmId: String
  var fireAtMs: Int64
  var label: String
  var soundUris: [String]
  var snoozeMinutes: Int?
  var vibration: Bool
  var snoozeSoundUris: [[String]]
  var recurrence: Recurrence?

  func validate() throws {
    guard !id.isEmpty, id.utf8.count <= 512, !alarmId.isEmpty,
          fireAtMs > 0, fireAtMs < 253_402_300_800_000,
          snoozeMinutes == nil || (1...1440).contains(snoozeMinutes!) else {
      throw NativeAlarmError.invalid("Invalid occurrence ID, alarm ID, date or snooze duration")
    }
    if let recurrence = recurrence {
      guard (0...23).contains(recurrence.hour), (0...59).contains(recurrence.minute),
            recurrence.weekdays.allSatisfy({ (1...7).contains($0) }),
            TimeZone(identifier: recurrence.timeZone) != nil else {
        throw NativeAlarmError.invalid("Invalid recurrence")
      }
    }
  }

  var wire: [String: Any] {
    guard let data = try? JSONEncoder().encode(self),
          let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
    return value
  }
}

enum NativeAlarmError: LocalizedError {
  case invalid(String), unavailable(String)
  var errorDescription: String? {
    switch self { case .invalid(let message), .unavailable(let message): return message }
  }
}

struct NativeAlarmRecord: Codable {
  var entry: NativeAlarmEntry
  var systemId: String
  var backend: String
  var phase: String = "deferred"
  var soundName: String?
  var soundUri: String = "system:default"
  var isSnooze = false
  var snoozeIndex = 0
  var plannedOccurrenceId: String?
  var requestId: String { "smartshuffle." + systemId }
  var occurrenceId: String { plannedOccurrenceId ?? entry.id }
  var wire: [String: Any] {
    var value = entry.wire
    value["isSnooze"] = isSnooze
    value["snoozeCursor"] = snoozeIndex
    value["occurrenceId"] = occurrenceId
    return value
  }
}

struct NativeAlarmEvent: Codable {
  var id = UUID().uuidString
  var alarmId: String
  var occurrenceId: String
  var type: String
  var atMs: Int64
  var soundUri: String?
  var isSnooze: Bool
  var snoozeCursor: Int
  var wire: [String: Any] {
    var value: [String: Any] = ["id": id, "alarmId": alarmId,
      "occurrenceId": occurrenceId, "type": type, "atMs": atMs,
      "isSnooze": isSnooze, "snoozeCursor": snoozeCursor]
    if let soundUri = soundUri { value["soundUri"] = soundUri }
    return value
  }
}

struct NativeAlarmState: Codable {
  var version = 1
  var records: [NativeAlarmRecord] = []
  var events: [NativeAlarmEvent] = []
  // Kept after acknowledgement so replaying the same system observation is idempotent.
  var eventKeys: Set<String> = []
  var alarmsJSON = Data("[]".utf8)
  var timeZone = TimeZone.current.identifier
  var needsReplan = false
  // Write-ahead desired state. A process interrupted mid-replacement resumes it on launch.
  var replacement: [NativeAlarmRecord]?
  var replacementAlarmsJSON: Data?
  var replacementTimeZone: String?
  var action: NativeAlarmAction?
}

struct NativeAlarmAction: Codable {
  var sourceId: String
  var snooze: NativeAlarmRecord?
  var atMs: Int64
}

@MainActor
final class NativeAlarmScheduler: NSObject, UNUserNotificationCenterDelegate {
  static let shared = NativeAlarmScheduler()
  static let notificationLimit = 64
  static let snoozeReserve = 8
  static let regularLimit = notificationLimit - snoozeReserve
  private let center = UNUserNotificationCenter.current()
  private var state = NativeAlarmState()
  private var loadError: String?
  private var lastError: String?
  private var started = false
  private var channel: FlutterMethodChannel?
  private var hasUnpersistedAlarmStateChange = false
  private var operation: Task<Void, Never>?
  private var observers: [NSObjectProtocol] = []
  private var assetLookup: (String) -> String = { FlutterDartProject.lookupKey(forAsset: $0) }
  private var alarmObserver: Task<Void, Never>?
  private let stateURL: URL

  private override init() {
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    stateURL = support.appendingPathComponent("NativeAlarms/state.json")
    super.init()
    do {
      if FileManager.default.fileExists(atPath: stateURL.path) {
        state = try JSONDecoder().decode(NativeAlarmState.self, from: Data(contentsOf: stateURL))
        guard state.version == 1 else { throw NativeAlarmError.invalid("Unsupported native store version") }
        let journaledSnoozes = [state.action?.snooze].compactMap { $0 }
        for record in state.records + (state.replacement ?? []) + journaledSnoozes {
          try record.entry.validate()
          guard UUID(uuidString: record.systemId) != nil,
                ["alarmKit", "notification"].contains(record.backend),
                ["pending", "deferred", "active", "completed"].contains(record.phase) else {
            throw NativeAlarmError.invalid("Invalid native alarm record")
          }
        }
      }
    } catch { loadError = "Native alarm store could not be read: \(error.localizedDescription)" }
  }

  func start() {
    guard !started else { return }
    started = true
    center.delegate = self // Must be assigned before didFinishLaunching returns.
    let dismiss = UNNotificationAction(identifier: "DISMISS", title: "Dismiss", options: [])
    let snooze = UNNotificationAction(identifier: "SNOOZE", title: "Snooze", options: [])
    center.setNotificationCategories([
      UNNotificationCategory(identifier: "ALARM", actions: [snooze, dismiss],
        intentIdentifiers: [], options: [.customDismissAction]),
      UNNotificationCategory(identifier: "ALARM_NO_SNOOZE", actions: [dismiss],
        intentIdentifiers: [], options: [.customDismissAction])
    ])
    for name in [UIApplication.didBecomeActiveNotification, UIApplication.significantTimeChangeNotification,
                 NSNotification.Name.NSSystemTimeZoneDidChange] {
      observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
        [weak self] notification in
        Task { @MainActor in
          self?.enqueue {
            guard let self = self else { return }
            if notification.name != UIApplication.didBecomeActiveNotification { self.state.needsReplan = true }
            try await self.reconcile()
          }
        }
      })
    }
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      alarmObserver = Task { [weak self] in
        for await _ in AlarmManager.shared.alarmUpdates {
          guard let self = self else { return }
          self.enqueue { try await self.reconcile() }
        }
      }
    }
    #endif
    enqueue { try await self.reconcile() }
  }

  func register(with registrar: FlutterPluginRegistrar) {
    assetLookup = { registrar.lookupKey(forAsset: $0) }
    let channel = FlutterMethodChannel(name: "org.smartshuffle/alarm", binaryMessenger: registrar.messenger())
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      Task { @MainActor in
        guard let self = self else { return }
        self.enqueue {
          do { result(try await self.handle(call)) }
          catch {
            self.lastError = error.localizedDescription
            result(FlutterError(code: "native_alarm_error", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }

  // All bridge, delegate, lifecycle and intent mutations run in this one serial queue.
  private func enqueue(_ work: @escaping @MainActor () async throws -> Void) {
    let previous = operation
    operation = Task { @MainActor in
      await previous?.value
      do { try await work() }
      catch { self.lastError = error.localizedDescription }
    }
  }

  private func checkStore() throws {
    if let loadError = loadError { throw NativeAlarmError.unavailable(loadError) }
  }

  private func persist() throws {
    try checkStore()
    let directory = stateURL.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try JSONEncoder().encode(state).write(to: stateURL,
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    var excluded = directory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try excluded.setResourceValues(values)
    // Signal only committed delivery/action changes, never every store write.
    // schedule/status/events/ackEvents all persist too; notifying on those writes
    // would feed Flutter's refresh/republication back into this channel forever.
    if hasUnpersistedAlarmStateChange {
      hasUnpersistedAlarmStateChange = false
      channel?.invokeMethod("alarmStateChanged", arguments: nil)
    }
  }

  private var backend: String {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) { return "alarmKit" }
    #endif
    return "notification"
  }

  private func handle(_ call: FlutterMethodCall) async throws -> Any? {
    let arguments = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "status":
      if loadError == nil {
        do { try await reconcile() }
        catch { lastError = error.localizedDescription }
      }
      return await status()
    case "requestPermissions":
      #if canImport(AlarmKit)
      if #available(iOS 26.0, *) {
        _ = try await AlarmManager.shared.requestAuthorization()
      } else {
        _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
      }
      #else
      _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
      #endif
      try await reconcile()
      return await status()
    case "schedule":
      try checkStore()
      guard let entriesValue = arguments["entries"] as? [[String: Any]],
            let alarms = arguments["alarms"] as? [[String: Any]] else {
        throw NativeAlarmError.invalid("schedule requires entries and alarms arrays")
      }
      let entries = try JSONDecoder().decode([NativeAlarmEntry].self,
        from: JSONSerialization.data(withJSONObject: entriesValue))
      for entry in entries { try entry.validate() }
      guard Set(entries.map(\.id)).count == entries.count else {
        throw NativeAlarmError.invalid("Occurrence IDs must be unique")
      }
      try await reconcile()
      try await replace(entries: entries, alarms: JSONSerialization.data(withJSONObject: alarms))
      return await status()
    case "events":
      try checkStore()
      try await reconcile()
      return state.events.map(\.wire)
    case "ackEvents":
      try checkStore()
      guard let ids = arguments["ids"] as? [String] else { throw NativeAlarmError.invalid("ids required") }
      let acknowledged = Set(ids)
      let previousEvents = state.events
      state.events.removeAll { acknowledged.contains($0.id) }
      do { try persist() }
      catch { state.events = previousEvents; throw error }
      return nil
    case "snooze", "dismiss":
      try checkStore()
      try await reconcile()
      guard let alarmId = arguments["alarmId"] as? String,
            let record = state.records.last(where: { $0.entry.alarmId == alarmId && $0.phase == "active" }) else {
        throw NativeAlarmError.unavailable("No observed active alarm with that alarmId")
      }
      try await act(systemId: record.systemId, snooze: call.method == "snooze")
      return await status()
    case "openNotificationSettings", "openBatterySettings", "openExactAlarmSettings":
      // iOS has no Android-style battery/exact-alarm screens. Only open this app's public Settings URL.
      let opened = await UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
      return ["opened": opened, "destination": "appSettings", "platformSpecific": call.method == "openNotificationSettings"]
    case "importSound": return FlutterMethodNotImplemented
    default: return FlutterMethodNotImplemented
    }
  }

  private func authorized(for selectedBackend: String) async -> Bool {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *), selectedBackend == "alarmKit" {
      return AlarmManager.shared.authorizationState == .authorized
    }
    #endif
    let settings = await center.notificationSettings()
    return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
  }

  private func status() async -> [String: Any] {
    let settings = await center.notificationSettings()
    let pendingNotifications = await center.pendingNotificationRequests()
    let pendingRequestIds = Set(pendingNotifications.map(\.identifier))
    let pending = pendingNotifications.filter { $0.identifier.hasPrefix("smartshuffle.") }.count
    var alarmPermission = "unavailable"
    var alarmKitPending = 0
    var pendingAlarmIds: Set<String> = []
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      switch AlarmManager.shared.authorizationState {
      case .authorized: alarmPermission = "authorized"
      case .denied: alarmPermission = "denied"
      case .notDetermined: alarmPermission = "notDetermined"
      @unknown default: alarmPermission = "unknown"
      }
      let scheduled = (try? AlarmManager.shared.alarms.filter { $0.state == .scheduled }) ?? []
      pendingAlarmIds = Set(scheduled.map { $0.id.uuidString })
      alarmKitPending = scheduled.count
    }
    #endif
    let notificationPermission: String
    switch settings.authorizationStatus {
    case .authorized: notificationPermission = "authorized"
    case .denied: notificationPermission = "denied"
    case .notDetermined: notificationPermission = "notDetermined"
    case .provisional: notificationPermission = "provisional"
    case .ephemeral: notificationPermission = "ephemeral"
    @unknown default: notificationPermission = "unknown"
    }
    let active = state.records.last { $0.phase == "active" }
    let future = state.records.filter { ["pending", "deferred"].contains($0.phase) && $0.entry.fireAtMs > nowMs }
    let installed = state.records.filter { record in
      record.phase == "pending" && record.entry.fireAtMs > nowMs &&
        (record.backend == "notification" ? pendingRequestIds.contains(record.requestId) : pendingAlarmIds.contains(record.systemId))
    }.sorted { $0.entry.fireAtMs < $1.entry.fireAtMs }
    var value: [String: Any] = [
      "platform": "ios", "backend": backend, "alarmKitAvailable": backend == "alarmKit",
      "alarmKitPermission": alarmPermission, "notificationPermission": notificationPermission,
      "notificationsEnabled": settings.authorizationStatus == .authorized,
      "soundEnabled": settings.soundSetting == .enabled,
      "timeSensitiveEnabled": settings.timeSensitiveSetting == .enabled,
      "authorized": await authorized(for: backend),
      "pendingCount": pending + alarmKitPending,
      "deferredCount": state.records.filter { $0.phase == "deferred" }.count,
      "eventCount": state.events.count,
      "activeEntry": (active?.wire as Any?) ?? NSNull(),
      "activeEntries": state.records.filter { $0.phase == "active" }.map(\.wire),
      "pendingEntries": installed.map(\.wire),
      "notificationLimit": Self.notificationLimit, "regularPlanLimit": Self.regularLimit,
      "snoozeReservedSlots": Self.snoozeReserve,
      "selectionTime": "schedule", "ringTimeFallback": false,
      "bypassesSilent": backend == "alarmKit", "bypassesFocus": backend == "alarmKit",
      "perAlarmVibrationSupported": false, "criticalAlertsUsed": false,
      "needsReplan": state.needsReplan || state.timeZone != TimeZone.current.identifier,
      "horizonExhausted": installed.isEmpty, "plannedHorizonExhausted": future.isEmpty,
      "snoozePlanExhausted": active.map { $0.snoozeIndex > $0.entry.snoozeSoundUris.count } ?? false,
      "shuffleFrequencies": ["everyRing": "plannedHorizon", "everyDay": "plannedHorizon",
        "everySnooze": "preplannedSnoozesOnly", "everyDismiss": "requiresAppReplan",
        "everyNActivations": "requiresAppReplan", "manual": "plannedHorizon"],
      "limitations": ["finitePlanHorizon", "noUnattendedDartReplan", "deliveryHistoryMayBeIncomplete",
        "noPerAlarmVibrationControl", "osReplacementNotAtomic",
        backend == "alarmKit" ? "customSnoozeRequiresFirstUnlock" : "silentModeAndFocusCanSilence"]
    ]
    value["scheduledThroughMs"] = installed.map { $0.entry.fireAtMs }.max() ?? 0
    value["lastError"] = ((loadError ?? lastError) as Any?) ?? NSNull()
    return value
  }

  private var nowMs: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

  static func systemId(for occurrenceId: String) -> String {
    let bytes = Array(SHA256.hash(data: Data(occurrenceId.utf8)).prefix(16))
    return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
      bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15])).uuidString
  }

  static func orderedFuture(_ entries: [NativeAlarmEntry], after time: Int64) -> [NativeAlarmEntry] {
    entries.filter { $0.fireAtMs > time }.sorted {
      $0.fireAtMs == $1.fireAtMs ? $0.id < $1.id : $0.fireAtMs < $1.fireAtMs
    }
  }

  static func retainedRecords(_ records: [NativeAlarmRecord], definitionIds: Set<String>) -> [NativeAlarmRecord] {
    records.filter { $0.phase == "active" ||
      ($0.isSnooze && $0.phase == "pending" && definitionIds.contains($0.entry.alarmId)) }
  }

  private func replace(entries: [NativeAlarmEntry], alarms: Data) async throws {
    if !entries.isEmpty {
      guard await authorized(for: backend) else {
        throw NativeAlarmError.unavailable("Permission is required before scheduling; call requestPermissions")
      }
    }
    let definitions = try JSONSerialization.jsonObject(with: alarms) as? [[String: Any]] ?? []
    let definitionIds = Set(definitions.compactMap { $0["id"] as? String })
    let enabledIds = Set(definitions.filter { ($0["enabled"] as? Bool) != false }.compactMap { $0["id"] as? String })
    // A disabled one-shot still owns its in-flight snooze. A deleted definition does not.
    let retained = Self.retainedRecords(state.records, definitionIds: definitionIds)
    let retainedIds = Set(retained.map { $0.entry.id })
    let new = Self.orderedFuture(entries, after: nowMs).filter {
      !retainedIds.contains($0.id) && enabledIds.contains($0.alarmId)
    }.map {
      NativeAlarmRecord(entry: $0, systemId: Self.systemId(for: $0.id), backend: backend)
    }
    let old = state
    state.replacement = retained + new
    state.replacementAlarmsJSON = alarms
    state.replacementTimeZone = TimeZone.current.identifier
    try persist()
    do {
      try await applyReplacement()
      state.alarmsJSON = alarms
      state.timeZone = TimeZone.current.identifier
      state.needsReplan = false
      try persist()
      lastError = nil
    } catch {
      let originalError = error
      // iOS has no multi-request atomic API. Restore the previous plan on an ordinary failure.
      // Leave the journal intact if rollback also fails so the next launch can reconcile it.
      state.replacement = old.records
      state.replacementAlarmsJSON = old.alarmsJSON
      state.replacementTimeZone = old.timeZone
      try persist()
      do {
        try await applyReplacement()
        state.alarmsJSON = old.alarmsJSON
        try persist()
      } catch { throw NativeAlarmError.unavailable("Scheduling failed and rollback needs reconciliation: \(error.localizedDescription)") }
      throw originalError
    }
  }

  private func applyReplacement() async throws {
    guard var desired = state.replacement else { return }
    for notification in await center.deliveredNotifications() {
      if let systemId = notification.request.content.userInfo["systemId"] as? String {
        observeRing(systemId: systemId, at: Int64(notification.date.timeIntervalSince1970 * 1000))
      }
    }
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      for alarm in try AlarmManager.shared.alarms where alarm.state == .alerting {
        observeRing(systemId: alarm.id.uuidString, at: nowMs)
      }
    }
    #endif
    // An alert may have fired while the asynchronous OS inventory was being fetched.
    let active = state.records.filter { $0.phase == "active" }
    let activeIds = Set(active.map(\.systemId))
    desired.removeAll { activeIds.contains($0.systemId) }
    desired.insert(contentsOf: active, at: 0)
    let pending = await center.pendingNotificationRequests()
    let foreignPending = pending.filter { !$0.identifier.hasPrefix("smartshuffle.") }.count
    let regularBudget = max(0, Self.regularLimit - foreignPending)
    var regularCount = 0
    for index in desired.indices {
      if desired[index].phase == "active" || (desired[index].isSnooze && desired[index].phase == "pending") { continue }
      if desired[index].entry.fireAtMs <= nowMs { desired[index].phase = "completed" }
      else if regularCount < regularBudget {
        desired[index].phase = "pending"
        regularCount += 1
      } else { desired[index].phase = "deferred" }
    }
    state.replacement = desired
    try persist()
    let keepRequests = Set(desired.filter { $0.phase == "pending" || $0.phase == "active" }.map(\.requestId))
    // Cancel obsolete requests before adding new ones, avoiding temporary overflow of the 64 cap.
    // Enumerate the daemon too: it may contain a partially installed previous transaction.
    center.removePendingNotificationRequests(withIdentifiers: pending.filter {
      $0.identifier.hasPrefix("smartshuffle.") && !keepRequests.contains($0.identifier)
    }.map(\.identifier))
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      let keepAlarms = Set(desired.filter { $0.backend == "alarmKit" && ["pending", "active"].contains($0.phase) }.map(\.systemId))
      for alarm in try AlarmManager.shared.alarms where !keepAlarms.contains(alarm.id.uuidString) && alarm.state != .alerting {
        try AlarmManager.shared.cancel(id: alarm.id)
      }
    }
    #endif
    // Desired rows are persisted before side effects. Stable IDs replace matching system requests.
    for index in desired.indices {
      if desired[index].phase == "active" { continue }
      if desired[index].isSnooze && desired[index].phase == "pending" { continue }
      if desired[index].phase == "pending" {
        desired[index] = try prepare(desired[index])
        try await install(desired[index])
      }
    }
    let observedRequests = Set(await center.pendingNotificationRequests().map(\.identifier))
    var observedAlarms: Set<String> = []
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) { observedAlarms = Set(try AlarmManager.shared.alarms.map { $0.id.uuidString }) }
    #endif
    for record in desired where record.phase == "pending" && record.entry.fireAtMs > nowMs + 2000 {
      let exists = record.backend == "notification" ? observedRequests.contains(record.requestId) : observedAlarms.contains(record.systemId)
      guard exists else { throw NativeAlarmError.unavailable("The system did not retain the requested alarm plan") }
    }
    state.records = desired
    if let alarms = state.replacementAlarmsJSON { state.alarmsJSON = alarms }
    if let timeZone = state.replacementTimeZone { state.timeZone = timeZone }
    state.replacement = nil
    state.replacementAlarmsJSON = nil
    state.replacementTimeZone = nil
    try persist()
  }

  private func prepare(_ record: NativeAlarmRecord) throws -> NativeAlarmRecord {
    var record = record
    let sound = try resolveSound(record.entry.soundUris)
    record.soundName = sound.name
    record.soundUri = sound.uri
    if sound.fallback { emit("fallback", record: record, at: nowMs) }
    return record
  }

  private func install(_ record: NativeAlarmRecord) async throws {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *), record.backend == "alarmKit" {
      try await installAlarmKit(record)
      return
    }
    #endif
    guard record.backend == "notification" else { throw NativeAlarmError.unavailable("AlarmKit requires an iOS 26 SDK build") }
    let content = UNMutableNotificationContent()
    content.title = record.entry.label.isEmpty ? "Alarm" : record.entry.label
    content.body = "Open Smart Shuffle Alarm, snooze, or dismiss."
    content.categoryIdentifier = record.entry.snoozeMinutes == nil ? "ALARM_NO_SNOOZE" : "ALARM"
    content.interruptionLevel = .timeSensitive
    content.threadIdentifier = record.entry.alarmId
    content.sound = record.soundName.map { UNNotificationSound(named: UNNotificationSoundName(rawValue: $0)) } ?? .default
    content.userInfo = ["systemId": record.systemId,
      "record": try JSONEncoder().encode(record).base64EncodedString()]
    // Absolute UTC components preserve the planner's DST resolution and do not drift with time zones.
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second],
      from: Date(timeIntervalSince1970: Double(record.entry.fireAtMs) / 1000))
    components.calendar = calendar
    components.timeZone = calendar.timeZone
    let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    try await center.add(UNNotificationRequest(identifier: record.requestId, content: content, trigger: trigger))
  }

  private func cancel(_ record: NativeAlarmRecord) throws {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *), record.backend == "alarmKit" {
      if try AlarmManager.shared.alarms.contains(where: { $0.id.uuidString == record.systemId }) {
        try AlarmManager.shared.cancel(id: UUID(uuidString: record.systemId)!)
      }
      return
    }
    #endif
    center.removePendingNotificationRequests(withIdentifiers: [record.requestId])
  }

  private func stop(_ record: NativeAlarmRecord) throws {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *), record.backend == "alarmKit" {
      if try AlarmManager.shared.alarms.contains(where: { $0.id.uuidString == record.systemId }) {
        try AlarmManager.shared.stop(id: UUID(uuidString: record.systemId)!)
      }
    }
    #endif
    center.removeDeliveredNotifications(withIdentifiers: [record.requestId])
  }

  private func emit(_ type: String, record: NativeAlarmRecord, at: Int64) {
    let key = record.systemId + ":" + type
    guard state.eventKeys.insert(key).inserted else { return }
    state.events.append(NativeAlarmEvent(alarmId: record.entry.alarmId,
      occurrenceId: record.occurrenceId, type: type, atMs: at, soundUri: record.soundUri,
      isSnooze: record.isSnooze, snoozeCursor: record.snoozeIndex))
    if ["ring", "snooze", "dismiss", "missed"].contains(type) {
      hasUnpersistedAlarmStateChange = true
    }
  }

  private func observeRing(systemId: String, at: Int64, confirmedByAction: Bool = false) {
    guard let index = state.records.firstIndex(where: { $0.systemId == systemId }),
          !state.eventKeys.contains(systemId + ":snooze"),
          !state.eventKeys.contains(systemId + ":dismiss"),
          state.records[index].phase != "completed" || confirmedByAction else { return }
    if state.records[index].phase != "active" { hasUnpersistedAlarmStateChange = true }
    state.records[index].phase = "active"
    emit("ring", record: state.records[index], at: at)
  }

  private func reconcile() async throws {
    try checkStore()
    if state.action != nil { try await finishAction() }
    if state.replacement != nil { try await applyReplacement() }
    if state.timeZone != TimeZone.current.identifier { state.needsReplan = true }
    let delivered = await center.deliveredNotifications()
    let pending = await center.pendingNotificationRequests()
    let pendingIds = Set(pending.map(\.identifier))
    var alarmIds: Set<String> = []
    var alertingIds: Set<String> = []
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *), state.records.contains(where: { $0.backend == "alarmKit" }) {
      let alarms = try AlarmManager.shared.alarms
      alarmIds = Set(alarms.map { $0.id.uuidString })
      alertingIds = Set(alarms.filter { $0.state == .alerting }.map { $0.id.uuidString })
    }
    #endif
    for notification in delivered where notification.request.identifier.hasPrefix("smartshuffle.") {
      if let systemId = notification.request.content.userInfo["systemId"] as? String {
        observeRing(systemId: systemId, at: Int64(notification.date.timeIntervalSince1970 * 1000))
      }
    }
    for systemId in alertingIds { observeRing(systemId: systemId, at: nowMs) }
    for index in state.records.indices {
      let record = state.records[index]
      guard record.phase == "pending" || record.phase == "active" else { continue }
      let exists = record.backend == "alarmKit" ? alarmIds.contains(record.systemId) : pendingIds.contains(record.requestId)
      let deliveredHere = delivered.contains { $0.request.identifier == record.requestId }
      if !exists && !deliveredHere && record.entry.fireAtMs < nowMs - 2000 {
        // Missing delivery is not evidence that sound actually played. Never fabricate a ring event.
        if record.phase != "active" { emit("missed", record: record, at: nowMs) }
        else { hasUnpersistedAlarmStateChange = true }
        state.records[index].phase = "completed"
        state.needsReplan = true
      } else if !exists && !deliveredHere && record.entry.fireAtMs > nowMs {
        if await authorized(for: record.backend) {
          state.records[index] = try prepare(record)
          try await install(state.records[index])
        }
      }
    }
    // Refill only when native code actually gets execution time. iOS does not launch us on every ring.
    var count = state.records.filter { $0.phase == "pending" && !$0.isSnooze }.count
    let foreign = pending.filter { !$0.identifier.hasPrefix("smartshuffle.") }.count
    let limit = max(0, Self.regularLimit - foreign)
    for index in state.records.indices where state.records[index].phase == "deferred" {
      if state.records[index].entry.fireAtMs <= nowMs {
        emit("missed", record: state.records[index], at: nowMs)
        state.records[index].phase = "completed"
      } else if count < limit {
        if await authorized(for: state.records[index].backend) {
          state.records[index] = try prepare(state.records[index])
          try await install(state.records[index])
          state.records[index].phase = "pending"
          count += 1
        }
      }
    }
    try persist()
  }

  private func act(systemId: String, snooze: Bool) async throws {
    if let interrupted = state.action {
      if interrupted.sourceId == systemId && !snooze {
        if let abandoned = interrupted.snooze {
          try cancel(abandoned)
          state.records.removeAll { $0.systemId == abandoned.systemId }
        }
        state.action = nil
        try persist()
      } else { try await finishAction() }
    }
    guard let index = state.records.firstIndex(where: { $0.systemId == systemId }),
          state.records[index].phase != "completed" else { return }
    let record = state.records[index]
    observeRing(systemId: systemId, at: nowMs)
    var nextSnooze: NativeAlarmRecord?
    if snooze {
      guard let minutes = record.entry.snoozeMinutes else { throw NativeAlarmError.invalid("Snooze is disabled") }
      let snoozes = state.records.filter { $0.isSnooze && $0.phase == "pending" }.count
      let pending = await center.pendingNotificationRequests().count
      guard snoozes < Self.snoozeReserve,
            record.backend != "notification" || pending < Self.notificationLimit else {
        throw NativeAlarmError.unavailable("Snooze slots are full; the active alert has been preserved")
      }
      guard await authorized(for: record.backend) else { throw NativeAlarmError.unavailable("Alarm permission is disabled") }
      var entry = record.entry
      entry.id = "snooze:" + UUID().uuidString
      entry.fireAtMs = nowMs + Int64(minutes) * 60_000
      if !entry.snoozeSoundUris.isEmpty {
        entry.soundUris = entry.snoozeSoundUris[record.snoozeIndex % entry.snoozeSoundUris.count]
      } // Exhausted preplanned snoozes cycle the finite plan; no new random choice is made.
      var next = NativeAlarmRecord(entry: entry, systemId: Self.systemId(for: entry.id), backend: record.backend)
      next.isSnooze = true
      next.snoozeIndex = record.snoozeIndex + 1
      next.plannedOccurrenceId = record.occurrenceId
      next = try prepare(next)
      next.phase = "pending"
      nextSnooze = next
    }
    state.action = NativeAlarmAction(sourceId: systemId, snooze: nextSnooze, atMs: nowMs)
    try persist()
    try await finishAction()
  }

  private func finishAction() async throws {
    guard let action = state.action,
          let index = state.records.firstIndex(where: { $0.systemId == action.sourceId }) else { return }
    let record = state.records[index]
    if let next = action.snooze {
      if !state.records.contains(where: { $0.systemId == next.systemId }) {
        state.records.append(next)
        try persist()
      }
      // Reusing the journal's ID makes a repeated action registration idempotent.
      if next.entry.fireAtMs > nowMs {
        try await install(next)
      } else {
        if let nextIndex = state.records.firstIndex(where: { $0.systemId == next.systemId }) {
          state.records[nextIndex].phase = "completed"
        }
        emit("missed", record: next, at: nowMs)
      }
      try stop(record)
      emit("snooze", record: record, at: action.atMs)
    } else {
      try stop(record)
      for other in state.records.indices where state.records[other].entry.alarmId == record.entry.alarmId
          && state.records[other].isSnooze && state.records[other].phase == "pending" {
        try cancel(state.records[other])
        state.records[other].phase = "completed"
      }
      emit("dismiss", record: record, at: action.atMs)
    }
    state.records[index].phase = "completed"
    state.action = nil
    state.needsReplan = true
    try persist()
  }

  // Notification actions run even when Flutter has not initialized its implicit engine.
  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    Task { @MainActor in
      self.enqueue {
        defer { completionHandler([.banner, .list, .sound]) }
        if let systemId = notification.request.content.userInfo["systemId"] as? String {
          self.observeRing(systemId: systemId, at: self.nowMs)
          try self.persist()
        }
      }
    }
  }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
    Task { @MainActor in
      self.enqueue {
        defer { completionHandler() }
        try self.checkStore()
        guard let systemId = response.notification.request.content.userInfo["systemId"] as? String else { return }
        // A notification from the previous plan remains actionable after a replacement.
        if !self.state.records.contains(where: { $0.systemId == systemId }),
           let text = response.notification.request.content.userInfo["record"] as? String,
           let data = Data(base64Encoded: text) {
          let record = try JSONDecoder().decode(NativeAlarmRecord.self, from: data)
          self.state.records.append(record)
        }
        self.observeRing(systemId: systemId, at: Int64(response.notification.date.timeIntervalSince1970 * 1000), confirmedByAction: true)
        if response.actionIdentifier == "SNOOZE" {
          try await self.act(systemId: systemId, snooze: true)
        } else if ["DISMISS", UNNotificationDismissActionIdentifier].contains(response.actionIdentifier) {
          try await self.act(systemId: systemId, snooze: false)
        }
        try self.persist()
      }
    }
  }

  // Copy/convert audio now: notification delivery cannot execute a fallback chain.
  // PCM CAF is supported by UserNotifications, unlike arbitrary imported MP3/AAC bytes.
  private func resolveSound(_ uris: [String]) throws -> (name: String?, uri: String, fallback: Bool) {
    for (index, uri) in (uris + ["asset:///sounds/fallback.wav", "asset:///assets/sounds/gentle.wav"]).enumerated() {
      do {
        guard let url = sourceURL(uri) else { continue }
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let size = attributes[.size] as? NSNumber, size.intValue > 0, size.intValue <= 20_000_000 else { continue }
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let name = "smartshuffle-v1-\(digest).caf"
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        let directory = library.appendingPathComponent("Sounds")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(name)
        if !FileManager.default.fileExists(atPath: destination.path) {
          let input = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
          let format = input.processingFormat
          let duration = Double(input.length) / format.sampleRate
          guard duration > 0, duration < 30, (1...2).contains(Int(format.channelCount)),
                format.sampleRate > 0, format.sampleRate <= 96_000 else { continue }
          let temporary = directory.appendingPathComponent(UUID().uuidString + ".caf")
          defer { try? FileManager.default.removeItem(at: temporary) }
          do {
            let output = try AVAudioFile(forWriting: temporary, settings: [
              AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate,
              AVNumberOfChannelsKey: format.channelCount, AVLinearPCMBitDepthKey: 16,
              AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
              AVLinearPCMIsNonInterleaved: false], commonFormat: .pcmFormatFloat32, interleaved: false)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { continue }
            while input.framePosition < input.length {
              try input.read(into: buffer)
              guard buffer.frameLength > 0 else { throw NativeAlarmError.invalid("Audio decoder returned no frames") }
              try output.write(from: buffer)
            }
          } // Closing AVAudioFile finalizes the CAF header before the atomic rename.
          try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: temporary.path)
          try FileManager.default.moveItem(at: temporary, to: destination)
        }
        return (name, uri, index > 0)
      } catch { continue } // Exhaust all candidates; a bad import never blocks the alarm.
    }
    return (nil, "system:default", true)
  }

  private func sourceURL(_ uri: String) -> URL? {
    if let url = URL(string: uri), url.isFileURL {
      // Only local app-container files; external imports must first be copied by the picker.
      let resolved = url.resolvingSymlinksInPath().standardizedFileURL
      let root = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).resolvingSymlinksInPath().path + "/"
      return resolved.path.hasPrefix(root) ? resolved : nil
    }
    if uri.hasPrefix("/") { return sourceURL(URL(fileURLWithPath: uri).absoluteString) }
    var path = uri
    if let range = path.range(of: "://") {
      guard ["asset", "flutter-asset", "bundled"].contains(String(path[..<range.lowerBound])) else { return nil }
      path = String(path[range.upperBound...])
    }
    path = (path.removingPercentEncoding ?? path).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard !path.split(separator: "/").contains("..") else { return nil }
    if path.hasPrefix("sounds/") { path = "assets/" + path }
    if !path.contains("/") { path = "assets/sounds/" + path }
    guard path.hasPrefix("assets/sounds/") else { return nil }
    let candidates = [Bundle.main.bundleURL.appendingPathComponent(assetLookup(path)),
      Bundle.main.bundleURL.appendingPathComponent("Frameworks/App.framework/flutter_assets/" + path)]
    return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
  }

  #if canImport(AlarmKit)
  @available(iOS 26.0, *)
  private func installAlarmKit(_ record: NativeAlarmRecord) async throws {
    if try AlarmManager.shared.alarms.contains(where: {
      $0.id.uuidString == record.systemId && $0.state == .alerting
    }) { return } // Replacing a plan must not restart an alert that just began.
    let canSnooze = record.entry.snoozeMinutes != nil
    let snoozeButton = AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz")
    let alert = AlarmPresentation.Alert(
      title: LocalizedStringResource(stringLiteral: record.entry.label.isEmpty ? "Alarm" : record.entry.label),
      stopButton: AlarmButton(text: "Dismiss", textColor: .white, systemImageName: "stop.circle"),
      secondaryButton: canSnooze ? snoozeButton : nil, secondaryButtonBehavior: canSnooze ? .custom : nil)
    let attributes = AlarmAttributes<ShuffleAlarmMetadata>(presentation: AlarmPresentation(alert: alert),
      metadata: ShuffleAlarmMetadata(), tintColor: .orange)
    let configuration = AlarmManager.AlarmConfiguration<ShuffleAlarmMetadata>(
      schedule: .fixed(Date(timeIntervalSince1970: Double(record.entry.fireAtMs) / 1000)),
      attributes: attributes, stopIntent: ShuffleDismissIntent(systemId: record.systemId,
        payload: try JSONEncoder().encode(record).base64EncodedString()),
      secondaryIntent: canSnooze ? ShuffleSnoozeIntent(systemId: record.systemId,
        payload: try JSONEncoder().encode(record).base64EncodedString()) : nil,
      sound: record.soundName.map { AlertConfiguration.AlertSound.named($0) } ?? .default)
    _ = try await AlarmManager.shared.schedule(id: UUID(uuidString: record.systemId)!, configuration: configuration)
  }

  @available(iOS 26.0, *)
  func performIntent(systemId: String, snooze: Bool, payload: String) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      enqueue {
        do {
          try self.checkStore()
          if !self.state.records.contains(where: { $0.systemId == systemId }),
             let data = Data(base64Encoded: payload) {
            let record = try JSONDecoder().decode(NativeAlarmRecord.self, from: data)
            try record.entry.validate()
            guard record.systemId == systemId, Self.systemId(for: record.entry.id) == systemId else {
              throw NativeAlarmError.invalid("Invalid alarm action payload")
            }
            self.state.records.append(record)
          }
          self.observeRing(systemId: systemId, at: self.nowMs, confirmedByAction: true)
          try await self.act(systemId: systemId, snooze: snooze)
          continuation.resume()
        } catch { continuation.resume(throwing: error) }
      }
    }
  }
  #endif
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
struct ShuffleAlarmMetadata: AlarmMetadata {}

@available(iOS 26.0, *)
struct ShuffleDismissIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Dismiss alarm"
  static var openAppWhenRun = false
  @Parameter(title: "System alarm ID") var systemId: String
  @Parameter(title: "Occurrence payload") var payload: String
  init() {}
  init(systemId: String, payload: String) { self.systemId = systemId; self.payload = payload }
  func perform() async throws -> some IntentResult {
    try await NativeAlarmScheduler.shared.performIntent(systemId: systemId, snooze: false, payload: payload)
    return .result()
  }
}

@available(iOS 26.0, *)
struct ShuffleSnoozeIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Snooze alarm"
  static var openAppWhenRun = false
  @Parameter(title: "System alarm ID") var systemId: String
  @Parameter(title: "Occurrence payload") var payload: String
  init() {}
  init(systemId: String, payload: String) { self.systemId = systemId; self.payload = payload }
  func perform() async throws -> some IntentResult {
    try await NativeAlarmScheduler.shared.performIntent(systemId: systemId, snooze: true, payload: payload)
    return .result()
  }
}
#endif
