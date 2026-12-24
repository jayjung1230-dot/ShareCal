import 'package:calendar_app/core/theme/app_theme.dart';
import 'package:calendar_app/data/local/app_state_controller.dart';
import 'package:calendar_app/features/ai_capture/quick_capture_confirm_sheet.dart';
import 'package:calendar_app/features/anniversary/anniversary_tab_view.dart';
import 'package:calendar_app/features/calendar/month_calendar_view.dart';
import 'package:calendar_app/features/calendar/visit_counter_strip.dart';
import 'package:calendar_app/features/settings/more_and_reports_view.dart';
import 'package:calendar_app/features/settings/visit_counter_report_card.dart';
import 'package:calendar_app/features/share_and_maps/weekly_summary_card_dialog.dart';
import 'package:calendar_app/features/shift/shift_schedule_view.dart';
import 'package:calendar_app/features/timetable/timetable_view.dart';
import 'package:calendar_app/features/todo/shopping_list_panel.dart';
import 'package:calendar_app/features/todo/todo_memo_board.dart';
import 'package:calendar_app/features/todo/todo_view.dart';
import 'package:calendar_app/features/tracker/project_tracker_view.dart';
import 'package:calendar_app/features/tracker/reverse_planner_sheet.dart';
import 'package:calendar_app/platform_bridges/native_bridge/native_platform_bridge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrapSmallScreen(
    Widget child, {
    required ProviderContainer container,
    double textScale = 1.3,
  }) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(360, 640),
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  testWidgets('360x640 + 1.3x font scale renders all calendar modes (month/week/day/year) without overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      wrapSmallScreen(
        const MonthCalendarView(showInlineDetailPanel: false),
        container: container,
      ),
    );
    await tester.pumpAndSettle();

    for (final mode in CalendarViewMode.values) {
      container.read(appStateProvider.notifier).setViewMode(mode);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('360x640 + 1.3x font scale renders Todo, Timetable, Tracker, and More views without overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(appStateProvider.notifier).loadSampleFamilyTimetables();
    container.read(appStateProvider.notifier).setEnableShoppingList(true);
    container.read(appStateProvider.notifier).setEnableVisitCounter(true);
    container.read(appStateProvider.notifier).incrementVisitCounter('vc_coffee');
    container.read(appStateProvider.notifier).addShoppingItem(
          groupId: 'grp_grocery',
          title: '우유 900ml',
          memo: '2개',
        );

    for (final entry in <String, Widget>{
      'TodoTabView': const TodoTabView(),
      'TodoMemoBoardView': const TodoMemoBoardView(),
      'ShoppingListPanel': const ShoppingListPanel(),
      'VisitCounterStrip': VisitCounterStrip(targetDate: DateTime.now()),
      'VisitCounterReportCard': const SingleChildScrollView(child: VisitCounterReportCard()),
      'TimetableTabView': const TimetableTabView(),
      'ProjectTrackerTabView': const ProjectTrackerTabView(),
      'MoreAndReportsView': const MoreAndReportsView(),
    }.entries) {
      await tester.pumpWidget(
        wrapSmallScreen(entry.value, container: container),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Overflow in ${entry.key}');
    }
  });

  testWidgets('360x640 + 1.3x font scale renders WeeklySummaryCard, ReversePlanner, and QuickCapture modals without overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      wrapSmallScreen(
        Consumer(
          builder: (context, ref, _) => Column(
            children: [
              ElevatedButton(
                onPressed: () => showWeeklySummaryCardDialog(context, ref),
                child: const Text('open_weekly'),
              ),
              ElevatedButton(
                onPressed: () => showReversePlannerSheet(context, ref),
                child: const Text('open_reverse'),
              ),
              ElevatedButton(
                onPressed: () => showQuickCaptureConfirmSheet(
                  context,
                  ref,
                  payload: SharedCapturePayload(
                    text: '< 2026학년도 2학년 2학기 기말고사 실시 변경 안내 >\n2026년 12월 9일(수) ~ 12월 15일(화)',
                    source: 'android_share',
                    receivedAtMs: 1000,
                  ),
                ),
                child: const Text('open_ocr'),
              ),
            ],
          ),
        ),
        container: container,
      ),
    );
    await tester.pumpAndSettle();

    for (final btn in ['open_weekly', 'open_reverse', 'open_ocr']) {
      await tester.tap(find.text(btn));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Overflow in modal $btn');
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Light and Dark themes preserve readable button and chip text contrast', (tester) async {
    Future<Color?> resolvedLabelColor(ThemeData theme, Widget child, String label) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(body: Center(child: child)),
        ),
      );
      await tester.pumpAndSettle();
      final textElement = tester.element(find.text(label));
      return DefaultTextStyle.of(textElement).style.color;
    }

    // Light theme: labels on white/soft surfaces must be dark (luminance < 0.45), never white!
    final lightWidgets = <(String, Widget)>[
      ('choice_l', ChoiceChip(label: const Text('choice_l'), selected: false, onSelected: (_) {})),
      ('choice_ls', ChoiceChip(label: const Text('choice_ls'), selected: true, onSelected: (_) {})),
      ('filter_l', FilterChip(label: const Text('filter_l'), selected: false, onSelected: (_) {})),
      ('input_l', InputChip(label: const Text('input_l'), selected: false, onSelected: (_) {})),
      ('action_l', ActionChip(label: const Text('action_l'), onPressed: () {})),
      ('outlined_l', OutlinedButton(style: AppButtonStyles.toolbarOutlined, onPressed: () {}, child: const Text('outlined_l'))),
      ('tonal_l', FilledButton.tonal(style: AppButtonStyles.toolbarFilled, onPressed: () {}, child: const Text('tonal_l'))),
    ];
    for (final (label, widget) in lightWidgets) {
      final color = await resolvedLabelColor(AppTheme.light(), widget, label);
      expect(color, isNotNull, reason: 'Light $label color should be resolved');
      expect(
        color!.computeLuminance(),
        lessThan(0.45),
        reason: 'Light $label text color $color must be dark and readable on light surface',
      );
    }

    // Dark theme: labels on dark surfaces must be bright (luminance > 0.45)
    final darkWidgets = <(String, Widget)>[
      ('choice_d', ChoiceChip(label: const Text('choice_d'), selected: false, onSelected: (_) {})),
      ('filter_d', FilterChip(label: const Text('filter_d'), selected: false, onSelected: (_) {})),
      ('outlined_d', OutlinedButton(style: AppButtonStyles.toolbarOutlined, onPressed: () {}, child: const Text('outlined_d'))),
      ('tonal_d', FilledButton.tonal(style: AppButtonStyles.toolbarFilled, onPressed: () {}, child: const Text('tonal_d'))),
    ];
    for (final (label, widget) in darkWidgets) {
      final color = await resolvedLabelColor(AppTheme.dark(), widget, label);
      expect(color, isNotNull, reason: 'Dark $label color should be resolved');
      expect(
        color!.computeLuminance(),
        greaterThan(0.45),
        reason: 'Dark $label text color $color must be bright and readable on dark surface',
      );
    }
  });

  testWidgets('ShiftScheduleTabView and AnniversaryTabView render without overflow at 360x640 (1.3x)', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);
    notifier.setEnableShiftTab(true);
    notifier.setEnableAnniversaryTab(true);

    await tester.pumpWidget(
      wrapSmallScreen(const ShiftScheduleTabView(), container: container),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'Overflow in ShiftScheduleTabView');

    await tester.pumpWidget(
      wrapSmallScreen(const AnniversaryTabView(), container: container),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'Overflow in AnniversaryTabView');
  });
}
