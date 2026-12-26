import Cocoa
import Contacts
import CoreLocation
import EventKit
import FlutterMacOS
import Security
import UserNotifications

class MainFlutterWindow: NSWindow, UNUserNotificationCenterDelegate {
  private static let eventStore = EKEventStore()
  private var statusItem: NSStatusItem?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    UNUserNotificationCenter.current().delegate = self

    // 1) 기기 연락처 채널
    let contactsChannel = FlutterMethodChannel(
      name: "com.smartcal/contacts",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    contactsChannel.setMethodCallHandler { call, result in
      if call.method == "getContacts" {
        Self.fetchDeviceContacts(result: result)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    // 2) 통합 네이티브 브릿지 (EventKit 기기 기본 달력 · 로컬 예약 알림 · macOS 네이티브 공유 시트)
    let nativeChannel = FlutterMethodChannel(
      name: "com.smartcal/native",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    nativeChannel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "getDeviceCalendarsAndEvents":
        Self.fetchDeviceCalendarsAndEvents(result: result)
      case "createDeviceEvent":
        guard let args = call.arguments as? [String: Any] else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing args", details: nil))
          return
        }
        Self.createDeviceEvent(args: args, result: result)
      case "scheduleLocalNotification":
        guard let args = call.arguments as? [String: Any] else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing args", details: nil))
          return
        }
        Self.scheduleLocalNotification(args: args, result: result)
      case "cancelNotificationsByPrefix":
        let args = call.arguments as? [String: Any]
        let prefix = (args?["prefix"] as? String) ?? ""
        Self.cancelNotificationsByPrefix(prefix: prefix, result: result)
      case "cancelAllNotifications":
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        result(true)
      case "shareNative":
        guard let args = call.arguments as? [String: Any],
              let text = args["text"] as? String else {
          result(false)
          return
        }
        let imageData = (args["imageBytes"] as? FlutterStandardTypedData)?.data
        self?.presentMacShareSheet(text: text, imageData: imageData)
        result(true)
      case "saveSecureValue":
        guard let args = call.arguments as? [String: Any],
              let key = args["key"] as? String,
              let value = args["value"] as? String else {
          result(false)
          return
        }
        result(Self.saveKeychainValue(key: key, value: value))
      case "readSecureValue":
        let args = call.arguments as? [String: Any]
        let key = (args?["key"] as? String) ?? ""
        result(Self.readKeychainValue(key: key))
      case "deleteSecureValue":
        let args = call.arguments as? [String: Any]
        let key = (args?["key"] as? String) ?? ""
        result(Self.deleteKeychainValue(key: key))
      case "getCoarseLocation":
        let manager = CLLocationManager()
        let status = manager.authorizationStatus
        if status == .authorizedAlways || status == .authorized {
          if let loc = manager.location {
            result(["lat": loc.coordinate.latitude, "lon": loc.coordinate.longitude])
          } else {
            manager.startUpdatingLocation()
            result(nil)
          }
        } else {
          manager.requestWhenInUseAuthorization()
          result(nil)
        }
      case "updateHomeWidget":
        let args = call.arguments as? [String: Any]
        let defaults = UserDefaults.standard
        let title = (args?["title"] as? String) ?? "ShareCal"
        let summary = (args?["summary"] as? String) ?? ""
        let lines = (args?["lines"] as? [String]) ?? []
        let ddayLines = (args?["ddayLines"] as? [String]) ?? (defaults.stringArray(forKey: "sharecal_widget_ddays") ?? [])
        let todayShift = (args?["todayShiftLabel"] as? String) ?? (defaults.string(forKey: "sharecal_widget_shift") ?? "")
        let pomodoroStatus = (args?["pomodoroStatus"] as? String) ?? (defaults.string(forKey: "sharecal_widget_pomodoro") ?? "")
        let pomodoroRemaining = (args?["pomodoroRemaining"] as? String) ?? (defaults.string(forKey: "sharecal_widget_pomodoro_rem") ?? "")
        let pomodoroRunning = (args?["pomodoroRunning"] as? Bool) ?? defaults.bool(forKey: "sharecal_widget_pomodoro_run")
        self?.updateMenuBarWidget(
          title: title,
          summary: summary,
          lines: lines,
          ddayLines: ddayLines,
          todayShift: todayShift,
          pomodoroStatus: pomodoroStatus,
          pomodoroRemaining: pomodoroRemaining,
          pomodoroRunning: pomodoroRunning
        )
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound, .list])
  }

  private func updateMenuBarWidget(
    title: String,
    summary: String,
    lines: [String],
    ddayLines: [String],
    todayShift: String,
    pomodoroStatus: String,
    pomodoroRemaining: String,
    pomodoroRunning: Bool
  ) {
    // WidgetKit 공유 대비 UserDefaults 저장
    let defaults = UserDefaults.standard
    defaults.set(title, forKey: "sharecal_widget_title")
    defaults.set(summary, forKey: "sharecal_widget_summary")
    defaults.set(lines, forKey: "sharecal_widget_lines")
    defaults.set(ddayLines, forKey: "sharecal_widget_ddays")
    defaults.set(todayShift, forKey: "sharecal_widget_shift")
    defaults.set(pomodoroStatus, forKey: "sharecal_widget_pomodoro")
    defaults.set(pomodoroRemaining, forKey: "sharecal_widget_pomodoro_rem")
    defaults.set(pomodoroRunning, forKey: "sharecal_widget_pomodoro_run")

    DispatchQueue.main.async {
      if self.statusItem == nil {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
      }
      guard let item = self.statusItem else { return }
      if let button = item.button {
        let symbolName = pomodoroRunning ? "timer" : "calendar"
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "ShareCal") {
          img.isTemplate = true
          button.image = img
          button.imagePosition = .imageLeading
        }
        button.title = pomodoroRunning && !pomodoroRemaining.isEmpty
          ? " \(pomodoroRemaining)"
          : " ShareCal"
      }
      let menu = NSMenu()
      let headerItem = NSMenuItem(title: "\(title)  ·  \(summary)", action: nil, keyEquivalent: "")
      headerItem.isEnabled = false
      menu.addItem(headerItem)
      if !todayShift.isEmpty {
        let shiftItem = NSMenuItem(title: todayShift, action: nil, keyEquivalent: "")
        shiftItem.isEnabled = false
        menu.addItem(shiftItem)
      }
      if !pomodoroStatus.isEmpty {
        let pomoItem = NSMenuItem(title: pomodoroStatus, action: nil, keyEquivalent: "")
        pomoItem.isEnabled = false
        menu.addItem(pomoItem)
      }
      if !ddayLines.isEmpty {
        menu.addItem(NSMenuItem.separator())
        for d in ddayLines.prefix(3) {
          let dItem = NSMenuItem(title: d, action: nil, keyEquivalent: "")
          dItem.isEnabled = false
          menu.addItem(dItem)
        }
      }
      menu.addItem(NSMenuItem.separator())
      for line in lines.prefix(7) {
        let entry = NSMenuItem(title: line, action: nil, keyEquivalent: "")
        entry.isEnabled = false
        menu.addItem(entry)
      }
      menu.addItem(NSMenuItem.separator())
      let openItem = NSMenuItem(title: "ShareCal 열기", action: #selector(self.activateShareCalWindow), keyEquivalent: "o")
      openItem.target = self
      menu.addItem(openItem)
      item.menu = menu
    }
  }

  @objc private func activateShareCalWindow() {
    NSApp.activate(ignoringOtherApps: true)
    self.makeKeyAndOrderFront(nil)
  }

  private func presentMacShareSheet(text: String, imageData: Data?) {
    DispatchQueue.main.async {
      guard let contentView = self.contentView else { return }
      var shareItems: [Any] = [text]
      if let data = imageData {
        let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent("ShareCal_Card.png")
        if (try? data.write(to: tempUrl)) != nil {
          shareItems.insert(tempUrl, at: 0)
        }
      }
      let picker = NSSharingServicePicker(items: shareItems)
      let rect = NSRect(x: contentView.bounds.midX - 20, y: contentView.bounds.midY - 20, width: 40, height: 40)
      picker.show(relativeTo: rect, of: contentView, preferredEdge: .minY)
    }
  }

  private static func requestCalendarAccess(completion: @escaping (Bool) -> Void) {
    if #available(macOS 14.0, *) {
      eventStore.requestFullAccessToEvents { granted, _ in
        completion(granted)
      }
    } else {
      eventStore.requestAccess(to: .event) { granted, _ in
        completion(granted)
      }
    }
  }

  private static func fetchDeviceCalendarsAndEvents(result: @escaping FlutterResult) {
    requestCalendarAccess { granted in
      guard granted else {
        DispatchQueue.main.async {
          result(["granted": false, "calendars": [], "events": []])
        }
        return
      }

      let ekCalendars = eventStore.calendars(for: .event)
      var calList: [[String: Any]] = []
      for cal in ekCalendars {
        calList.append([
          "id": "ek_\(cal.calendarIdentifier)",
          "rawId": cal.calendarIdentifier,
          "rawTitle": cal.title,
          "name": "\(cal.title) (\(cal.source.title))",
          "sourceTitle": cal.source.title,
          "isSubscribed": cal.type == .subscription || cal.type == .birthday,
        ])
      }

      let now = Date()
      let start = Calendar.current.date(byAdding: .day, value: -365, to: now) ?? now
      let end = Calendar.current.date(byAdding: .day, value: 730, to: now) ?? now
      let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: ekCalendars)
      let ekEvents = eventStore.events(matching: predicate)

      var evList: [[String: Any]] = []
      var seenIds = Set<String>()
      for ev in ekEvents {
        let startMs = Int(ev.startDate.timeIntervalSince1970 * 1000)
        let endMs = Int(ev.endDate.timeIntervalSince1970 * 1000)
        let modDate: Date = ev.lastModifiedDate ?? ev.creationDate ?? ev.startDate ?? Date()
        let updatedMs = Int(modDate.timeIntervalSince1970 * 1000)
        let uniqueId = "ek_ev_\(ev.eventIdentifier ?? UUID().uuidString)_\(startMs)"
        if !seenIds.insert(uniqueId).inserted { continue }
        evList.append([
          "id": uniqueId,
          "calendarId": "ek_\(ev.calendar.calendarIdentifier)",
          "title": ev.title ?? "(제목 없음)",
          "isAllDay": ev.isAllDay,
          "startAtMs": startMs,
          "endAtMs": endMs,
          "updatedAtMs": updatedMs,
          "location": ev.location ?? "",
          "notes": ev.notes ?? "",
        ])
      }

      DispatchQueue.main.async {
        result([
          "granted": true,
          "calendars": calList,
          "events": evList,
        ])
      }
    }
  }

  private static func createDeviceEvent(args: [String: Any], result: @escaping FlutterResult) {
    requestCalendarAccess { granted in
      guard granted else {
        DispatchQueue.main.async { result(false) }
        return
      }
      let ev = EKEvent(eventStore: eventStore)
      ev.title = (args["title"] as? String) ?? "일정"
      ev.isAllDay = (args["isAllDay"] as? Bool) ?? false
      let startMs = (args["startAtMs"] as? Int) ?? Int(Date().timeIntervalSince1970 * 1000)
      let endMs = (args["endAtMs"] as? Int) ?? (startMs + 3600000)
      ev.startDate = Date(timeIntervalSince1970: Double(startMs) / 1000.0)
      ev.endDate = Date(timeIntervalSince1970: Double(endMs) / 1000.0)
      ev.location = args["location"] as? String
      ev.notes = args["notes"] as? String
      if let rawCalId = args["rawCalendarId"] as? String,
         !rawCalId.isEmpty,
         let targetCal = eventStore.calendar(withIdentifier: rawCalId) {
        ev.calendar = targetCal
      } else {
        ev.calendar = eventStore.defaultCalendarForNewEvents
      }
      if let reminderMins = args["reminderMinutes"] as? [Int] {
        for m in reminderMins {
          ev.addAlarm(EKAlarm(relativeOffset: TimeInterval(-m * 60)))
        }
      }

      do {
        try eventStore.save(ev, span: .thisEvent)
        DispatchQueue.main.async { result(true) }
      } catch {
        DispatchQueue.main.async { result(false) }
      }
    }
  }

  private static func scheduleLocalNotification(args: [String: Any], result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
      guard granted else {
        DispatchQueue.main.async { result(false) }
        return
      }
      let content = UNMutableNotificationContent()
      content.title = (args["title"] as? String) ?? "ShareCal 알림"
      content.body = (args["body"] as? String) ?? ""
      content.sound = .default

      let delaySeconds = max(1.0, (args["delaySeconds"] as? Double) ?? 2.0)
      let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delaySeconds, repeats: false)
      let id = (args["id"] as? String) ?? UUID().uuidString
      let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
      center.add(req) { error in
        DispatchQueue.main.async {
          result(error == nil)
        }
      }
    }
  }

  private static func cancelNotificationsByPrefix(prefix: String, result: @escaping FlutterResult) {
    guard !prefix.isEmpty else {
      result(false)
      return
    }
    let center = UNUserNotificationCenter.current()
    center.getPendingNotificationRequests { requests in
      let matchingIds = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
      if !matchingIds.isEmpty {
        center.removePendingNotificationRequests(withIdentifiers: matchingIds)
      }
      DispatchQueue.main.async {
        result(true)
      }
    }
  }

  private static func saveKeychainValue(key: String, value: String) -> Bool {
    guard let data = value.data(using: .utf8) else { return false }
    _ = deleteKeychainValue(key: key)
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.smartcal.calendarApp.oauth",
      kSecAttrAccount as String: key,
      kSecValueData as String: data,
    ]
    return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
  }

  private static func readKeychainValue(key: String) -> String? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.smartcal.calendarApp.oauth",
      kSecAttrAccount as String: key,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  private static func deleteKeychainValue(key: String) -> Bool {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.smartcal.calendarApp.oauth",
      kSecAttrAccount as String: key,
    ]
    let status = SecItemDelete(query as CFDictionary)
    return status == errSecSuccess || status == errSecItemNotFound
  }

  private static func fetchDeviceContacts(result: @escaping FlutterResult) {
    let store = CNContactStore()
    store.requestAccess(for: .contacts) { granted, error in
      if let error = error {
        DispatchQueue.main.async {
          result(FlutterError(code: "CONTACTS_ERROR", message: error.localizedDescription, details: nil))
        }
        return
      }
      guard granted else {
        DispatchQueue.main.async {
          result(FlutterError(code: "PERMISSION_DENIED", message: "연락처 접근 권한이 거부되었습니다.", details: nil))
        }
        return
      }

      DispatchQueue.global(qos: .userInitiated).async {
        let keys: [CNKeyDescriptor] = [
          CNContactGivenNameKey as CNKeyDescriptor,
          CNContactFamilyNameKey as CNKeyDescriptor,
          CNContactOrganizationNameKey as CNKeyDescriptor,
          CNContactPhoneNumbersKey as CNKeyDescriptor,
        ]
        let request = CNContactFetchRequest(keysToFetch: keys)
        var list: [[String: String]] = []

        do {
          try store.enumerateContacts(with: request) { contact, _ in
            let fullName = "\(contact.familyName)\(contact.givenName)".trimmingCharacters(in: .whitespaces)
            let displayName = fullName.isEmpty ? contact.organizationName : fullName
            for phone in contact.phoneNumbers {
              let rawNumber = phone.value.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
              if !rawNumber.isEmpty {
                list.append([
                  "name": displayName.isEmpty ? rawNumber : displayName,
                  "phone": rawNumber,
                ])
              }
            }
          }
          DispatchQueue.main.async {
            result(list)
          }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "FETCH_FAILED", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }
}
