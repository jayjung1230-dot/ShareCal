import AppIntents
import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

@available(macOS 13.0, *)
struct OpenShareCalTodayIntent: AppIntent {
  static var title: LocalizedStringResource = "ShareCal 오늘 일정 보기"
  static var description = IntentDescription("ShareCal에서 오늘 일정과 할 일을 확인합니다.")
  static var openAppWhenRun: Bool = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let summary = UserDefaults.standard.string(forKey: "sharecal_widget_summary") ?? "오늘 일정을 확인합니다."
    return .result(dialog: IntentDialog("\(summary)"))
  }
}

@available(macOS 13.0, *)
struct StartShareCalPomodoroIntent: AppIntent {
  static var title: LocalizedStringResource = "ShareCal 포모도로 집중 시작"
  static var description = IntentDescription("ShareCal 프로젝트 트래커의 포모도로 타이머를 엽니다.")
  static var openAppWhenRun: Bool = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    return .result(dialog: "ShareCal 포모도로 집중 타이머를 열었습니다.")
  }
}

@available(macOS 13.0, *)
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
