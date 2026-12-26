import AppIntents
import Contacts
import EventKit
import Flutter
import Security
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private static let eventStore = EKEventStore()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()

    // 1) 기기 연락처 채널
    let contactsChannel = FlutterMethodChannel(name: "com.smartcal/contacts", binaryMessenger: messenger)
    contactsChannel.setMethodCallHandler { call, result in
      if call.method == "getContacts" {
        Self.fetchDeviceContacts(result: result)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    // 2) 통합 네이티브 브릿지 (EventKit 기기 기본 달력 · 로컬 예약 알림 · iOS/iPadOS 네이티브 공유 시트)
    let nativeChannel = FlutterMethodChannel(name: "com.smartcal/native", binaryMessenger: messenger)
    nativeChannel.setMethodCallHandler { call, result in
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
        Self.presentIOSShareSheet(text: text, imageData: imageData)
        result(true)
      case "shareToTargetApp":
        guard let args = call.arguments as? [String: Any],
              let target = args["target"] as? String else {
          result(false)
          return
        }
        let imageData = (args["imageBytes"] as? FlutterStandardTypedData)?.data
        Self.shareToIOSTargetApp(target: target, imageData: imageData, result: result)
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
      case "updateHomeWidget":
        let args = call.arguments as? [String: Any]
        let defaults = UserDefaults.standard
        defaults.set((args?["title"] as? String) ?? "ShareCal", forKey: "sharecal_widget_title")
        defaults.set((args?["summary"] as? String) ?? "", forKey: "sharecal_widget_summary")
        defaults.set((args?["lines"] as? [String]) ?? [], forKey: "sharecal_widget_lines")
        defaults.set((args?["pomodoroStatus"] as? String) ?? "", forKey: "sharecal_widget_pomodoro")
        defaults.set((args?["pomodoroRemaining"] as? String) ?? "", forKey: "sharecal_widget_pomodoro_remaining")
        defaults.set((args?["pomodoroRunning"] as? Bool) ?? false, forKey: "sharecal_widget_pomodoro_running")
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound, .list])
  }

  private static func presentIOSShareSheet(text: String, imageData: Data?) {
    DispatchQueue.main.async {
      guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
            let rootVC = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
        return
      }
      var topVC = rootVC
      while let presented = topVC.presentedViewController {
        topVC = presented
      }
      var items: [Any] = [text]
      if let data = imageData, let uiImage = UIImage(data: data) {
        items.insert(uiImage, at: 0)
      }
      let activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)
      if let popover = activityVC.popoverPresentationController {
        popover.sourceView = topVC.view
        popover.sourceRect = CGRect(x: topVC.view.bounds.midX, y: topVC.view.bounds.midY, width: 1, height: 1)
        popover.permittedArrowDirections = []
      }
      topVC.present(activityVC, animated: true)
    }
  }

  private static func shareToIOSTargetApp(
    target: String,
    imageData: Data?,
    result: @escaping FlutterResult
  ) {
    DispatchQueue.main.async {
      guard let data = imageData, !data.isEmpty else {
        result(false)
        return
      }
      let scheme: String
      let pasteboardKey: String
      switch target {
      case "instagram_story":
        scheme = "instagram-stories://share"
        pasteboardKey = "com.instagram.sharedSticker.backgroundImage"
      case "facebook_story":
        scheme = "facebook-stories://share"
        pasteboardKey = "com.facebook.sharedSticker.backgroundImage"
      default:
        result(false)
        return
      }
      guard let url = URL(string: scheme), UIApplication.shared.canOpenURL(url) else {
        result(false)
        return
      }
      let pasteboardItems: [[String: Any]] = [[pasteboardKey: data]]
      let options: [UIPasteboard.OptionsKey: Any] = [
        .expirationDate: Date().addingTimeInterval(300)
      ]
      UIPasteboard.general.setItems(pasteboardItems, options: options)
      UIApplication.shared.open(url, options: [:]) { success in
        result(success)
      }
    }
  }

  private static func requestCalendarAccess(completion: @escaping (Bool) -> Void) {
    if #available(iOS 17.0, *) {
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

@available(iOS 16.0, *)
struct OpenShareCalTodayIntent: AppIntent {
  static var title: LocalizedStringResource = "ShareCal 오늘 일정 보기"
  static var description = IntentDescription("ShareCal에서 오늘 일정과 할 일을 확인합니다.")
  static var openAppWhenRun: Bool = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let summary = UserDefaults.standard.string(forKey: "sharecal_widget_summary") ?? "오늘 일정을 확인합니다."
    return .result(dialog: IntentDialog("\(summary)"))
  }
}

@available(iOS 16.0, *)
struct StartShareCalPomodoroIntent: AppIntent {
  static var title: LocalizedStringResource = "ShareCal 포모도로 집중 시작"
  static var description = IntentDescription("ShareCal 프로젝트 트래커의 포모도로 집중 타이머를 엽니다.")
  static var openAppWhenRun: Bool = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let pomo = UserDefaults.standard.string(forKey: "sharecal_widget_pomodoro") ?? ""
    let msg = pomo.isEmpty ? "ShareCal 포모도로 집중 타이머를 열었습니다." : pomo
    return .result(dialog: IntentDialog("\(msg)"))
  }
}

@available(iOS 16.0, *)
struct ShareCalAppShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: OpenShareCalTodayIntent(),
      phrases: [
        "\(.applicationName) 오늘 일정 알려줘",
        "\(.applicationName) 오늘 일정 보기",
      ],
      shortTitle: "오늘 일정 보기",
      systemImageName: "calendar"
    )
    AppShortcut(
      intent: StartShareCalPomodoroIntent(),
      phrases: [
        "\(.applicationName) 포모도로 시작",
        "\(.applicationName) 집중 타이머 열어줘",
      ],
      shortTitle: "포모도로 집중",
      systemImageName: "timer"
    )
  }
}
