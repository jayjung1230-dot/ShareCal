import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:calendar_app/core/adaptive_shell/adaptive_layout.dart';
import 'package:calendar_app/core/l10n/app_l10n.dart';
import 'package:calendar_app/core/widgets/swipe_to_delete.dart';
import 'package:calendar_app/core/utils/html_description_cleaner.dart';
import 'package:calendar_app/data/billing/tip_jar_service.dart';
import 'package:calendar_app/data/feedback/feedback_service.dart';
import 'package:calendar_app/data/update/app_update_service.dart';
import 'package:calendar_app/data/google_cloud/google_calendar_api_client.dart';
import 'package:calendar_app/data/google_cloud/google_lww_client.dart';
import 'package:calendar_app/data/google_cloud/google_oauth_service.dart';
import 'package:calendar_app/data/google_cloud/google_tasks_api_client.dart';
import 'package:calendar_app/data/local/app_state_controller.dart';
import 'package:calendar_app/domain/calendar_engine/ics_and_backup_service.dart';
import 'package:calendar_app/domain/calendar_engine/clipboard_schedule_detector.dart';
import 'package:calendar_app/domain/calendar_engine/reminder_scheduler.dart';
import 'package:calendar_app/domain/calendar_engine/reverse_planner_engine.dart';
import 'package:calendar_app/domain/calendar_engine/weekly_summary_card_engine.dart';
import 'package:calendar_app/domain/calendar_engine/year_overview_engine.dart';
import 'package:calendar_app/domain/calendar_engine/smart_suggestion_engine.dart';
import 'package:calendar_app/domain/calendar_engine/spanning_layout.dart';
import 'package:calendar_app/domain/models/calendar_models.dart';
import 'package:calendar_app/domain/models/project_tracker_models.dart';
import 'package:calendar_app/domain/models/shift_models.dart';
import 'package:calendar_app/domain/models/shopping_models.dart';
import 'package:calendar_app/domain/models/visit_counter_models.dart';
import 'package:calendar_app/domain/models/timetable_models.dart';
import 'package:calendar_app/domain/models/weather_models.dart';
import 'package:calendar_app/features/ai_capture/ai_extractor_service.dart';
import 'package:calendar_app/features/search/universal_search_dialog.dart';
import 'package:calendar_app/features/tracker/pomodoro_timer_panel.dart';
import 'package:calendar_app/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ko_KR', null);
    await initializeDateFormatting('en_US', null);
  });

  test('Interval packing places overlapping multi-day events on separate lanes', () {
    final weekStart = DateTime(2026, 12, 6);
    final ev1 = CalendarEvent(
      id: '1',
      calendarId: 'c1',
      categoryId: 'cat1',
      title: 'Long Trip',
      isAllDay: true,
      startAt: DateTime(2026, 12, 7),
      endAt: DateTime(2026, 12, 10),
      updatedAtMs: 1,
    );
    final ev2 = CalendarEvent(
      id: '2',
      calendarId: 'c1',
      categoryId: 'cat1',
      title: 'Overlapping Sprint',
      isAllDay: true,
      startAt: DateTime(2026, 12, 8),
      endAt: DateTime(2026, 12, 11),
      updatedAtMs: 1,
    );

    final bars = CalendarLayoutEngine.computeWeekSpanningBars(
      weekStart: weekStart,
      events: [ev1, ev2],
    );
    expect(bars.length, 2);
    expect(bars[0].lane, 0);
    expect(bars[1].lane, 1);
  });

  test('Conflict detector catches overlapping timed events', () {
    final existing = CalendarEvent(
      id: 'e1',
      calendarId: 'c1',
      categoryId: 'cat1',
      title: '치과',
      startAt: DateTime(2026, 12, 5, 14, 0),
      endAt: DateTime(2026, 12, 5, 15, 0),
      updatedAtMs: 1,
    );
    final conflicts = CalendarLayoutEngine.findConflicts(
      startAt: DateTime(2026, 12, 5, 14, 30),
      endAt: DateTime(2026, 12, 5, 16, 0),
      isAllDay: false,
      existingEvents: [existing],
    );
    expect(conflicts.length, 1);
    expect(conflicts.first.id, 'e1');
  });

  test('Recurrence engine expands weekly, biweekly INTERVAL=2, and UNTIL rules', () {
    final base = CalendarEvent(
      id: 'rec1',
      calendarId: 'c1',
      categoryId: 'cat1',
      title: '주간 회의',
      startAt: DateTime(2026, 12, 1, 10, 0),
      endAt: DateTime(2026, 12, 1, 11, 0),
      rrule: 'FREQ=WEEKLY',
      updatedAtMs: 1,
    );
    final expanded = CalendarLayoutEngine.expandRecurringEventsForRange(
      events: [base],
      rangeStart: DateTime(2026, 12, 1),
      rangeEnd: DateTime(2026, 12, 31),
    );
    expect(expanded.length, 5);

    final biweekly = base.copyWith(rrule: 'FREQ=WEEKLY;INTERVAL=2');
    final biExpanded = CalendarLayoutEngine.expandRecurringEventsForRange(
      events: [biweekly],
      rangeStart: DateTime(2026, 12, 1),
      rangeEnd: DateTime(2026, 12, 31),
    );
    expect(biExpanded.length, 3); // Dec 1, Dec 15, Dec 29
  });

  test('On-device Korean NLP extracts date, time, location, and category accurately', () {
    final refDate = DateTime(2026, 12, 1);
    final res = AiExtractorService.parseOnDeviceKoreanNlp(
      '내일 오후 2시 성수동 카페에서 디자인 미팅',
      refDate,
    );
    expect(res.isTodo, false);
    expect(res.startDate, DateTime(2026, 12, 2));
    expect(res.startHour, 14);
    expect(res.categoryId, 'cat_work');
    expect(res.location, isNotNull);
  });

  test('HTML description cleaner strips tags, decodes entities, and preserves paragraph line breaks', () {
    const sample =
        '<p><b>Pushing out the meeting to the following week (Nov. 17).</b></p>'
        '<p>\u00A0</p><p>Dear All,</p><p>\u00A0</p>'
        '<p>Invite to <b>Korea Ramp &amp; SAR Monthly Review</b>.</p>';
    final cleaned = HtmlDescriptionCleaner.clean(sample);
    expect(cleaned.contains('<p>'), false);
    expect(cleaned.contains('<b>'), false);
    expect(cleaned.contains('Korea Ramp & SAR Monthly Review'), true);
    expect(cleaned.contains('\n\nDear All,\n\n'), true);
  });

  test('ReminderScheduler computes precision future triggers and skips past reminders', () {
    final now = DateTime(2026, 12, 10, 12, 0);
    final ev = CalendarEvent(
      id: 'ev_rem',
      calendarId: 'c1',
      categoryId: 'cat_work',
      title: '고객사 발표',
      startAt: DateTime(2026, 12, 10, 14, 0),
      endAt: DateTime(2026, 12, 10, 15, 0),
      reminderMinutes: const [30, 1440], // 1440분 전(어제)은 이미 지남 -> 제외되어야 함
      updatedAtMs: 1,
    );
    final evSpecs = ReminderScheduler.computeEventNotifications(ev, now: now);
    expect(evSpecs.length, 1);
    expect(evSpecs.first.id, 'ev_ev_rem_30');
    expect(evSpecs.first.triggerAt, DateTime(2026, 12, 10, 13, 30));

    final td = TodoItem(
      id: 'td_rem',
      calendarId: 'c1',
      categoryId: 'cat_finance',
      title: '법인카드 정산',
      dueDate: DateTime(2026, 12, 11),
      dueTime: '17:00',
      reminders: const ['하루 전 09:00', '당일 09:00', '1시간 전'],
      updatedAtMs: 1,
    );
    // now = 12/10 12:00 -> '하루 전 09:00'(12/10 09:00)은 지났으므로 2개만 예약
    final tdSpecs = ReminderScheduler.computeTodoNotifications(td, now: now);
    expect(tdSpecs.length, 2);
    expect(tdSpecs[0].triggerAt, DateTime(2026, 12, 11, 9, 0));
    expect(tdSpecs[1].triggerAt, DateTime(2026, 12, 11, 16, 0));
  });

  test('SmartSuggestionEngine detects weekly pattern and enforces all 5 Decay criteria', () {
    final refNow = DateTime(2026, 11, 28, 9, 0);
    final hist1 = CalendarEvent(
      id: 'p1',
      calendarId: 'c1',
      categoryId: 'cat_health',
      title: '필라테스 1회차',
      startAt: DateTime(2026, 11, 18, 19, 0),
      endAt: DateTime(2026, 11, 18, 20, 0),
      updatedAtMs: 1,
    );
    final hist2 = CalendarEvent(
      id: 'p2',
      calendarId: 'c1',
      categoryId: 'cat_health',
      title: '필라테스 2회차',
      startAt: DateTime(2026, 11, 25, 19, 0),
      endAt: DateTime(2026, 11, 25, 20, 0),
      updatedAtMs: 1,
    );

    // 정상 활성 주간 패턴 -> 다음 수요일(12월 2일) 추천 생성
    final activeSuggestions = SmartSuggestionEngine.generateSuggestions(
      rawEvents: [hist1, hist2],
      expandedVisibleEvents: [hist1, hist2],
      visibleTodos: const [],
      dismissedPatternKeys: const {},
      skippedInstanceKeys: const {},
      referenceNow: refNow,
      rangeStart: DateTime(2026, 11, 28),
      rangeEnd: DateTime(2026, 12, 10),
      fallbackCalendarId: 'c1',
      fallbackCategoryId: 'cat_health',
    );
    expect(activeSuggestions.any((s) => s.dateOnly == DateTime(2026, 12, 2)), true);

    // Decay 기준 1 (주기 2.2배 초과 공백): 마지막 일정 후 25일 경과 시 추천 중단
    final staleSuggestions = SmartSuggestionEngine.generateSuggestions(
      rawEvents: [hist1, hist2],
      expandedVisibleEvents: [hist1, hist2],
      visibleTodos: const [],
      dismissedPatternKeys: const {},
      skippedInstanceKeys: const {},
      referenceNow: DateTime(2026, 12, 22, 9, 0),
      rangeStart: DateTime(2026, 12, 22),
      rangeEnd: DateTime(2026, 12, 31),
      fallbackCalendarId: 'c1',
      fallbackCategoryId: 'cat_health',
    );
    expect(staleSuggestions.where((s) => s.patternKey == 'rec:필라테스'), isEmpty);

    // Decay 기준 3 (영구 차단): dismissedPatternKeys에 포함 시 추천 중단
    final dismissed = SmartSuggestionEngine.generateSuggestions(
      rawEvents: [hist1, hist2],
      expandedVisibleEvents: [hist1, hist2],
      visibleTodos: const [],
      dismissedPatternKeys: const {'rec:필라테스'},
      skippedInstanceKeys: const {},
      referenceNow: refNow,
      rangeStart: DateTime(2026, 11, 28),
      rangeEnd: DateTime(2026, 12, 10),
      fallbackCalendarId: 'c1',
      fallbackCategoryId: 'cat_health',
    );
    expect(dismissed.where((s) => s.patternKey == 'rec:필라테스'), isEmpty);

    // Decay 기준 5 (종료 키워드): 마지막 회차에 '종강' 포함 시 추천 중단
    final endedLast = hist2.copyWith(title: '필라테스 종강');
    final endedSuggestions = SmartSuggestionEngine.generateSuggestions(
      rawEvents: [hist1, endedLast],
      expandedVisibleEvents: [hist1, endedLast],
      visibleTodos: const [],
      dismissedPatternKeys: const {},
      skippedInstanceKeys: const {},
      referenceNow: refNow,
      rangeStart: DateTime(2026, 11, 28),
      rangeEnd: DateTime(2026, 12, 10),
      fallbackCalendarId: 'c1',
      fallbackCategoryId: 'cat_health',
    );
    expect(endedSuggestions, isEmpty);
  });

  test('SmartSuggestionEngine suggests non-conflicting free slot for upcoming To-Do', () {
    final refNow = DateTime(2026, 11, 28, 9, 0);
    final busy10am = CalendarEvent(
      id: 'b1',
      calendarId: 'c1',
      categoryId: 'cat_work',
      title: '오전 회의',
      startAt: DateTime(2026, 11, 29, 10, 0),
      endAt: DateTime(2026, 11, 29, 11, 0),
      updatedAtMs: 1,
    );
    final todo = TodoItem(
      id: 'td1',
      calendarId: 'c1',
      categoryId: 'cat_work',
      title: '분기 보고서 초안 작성',
      dueDate: DateTime(2026, 11, 29),
      updatedAtMs: 1,
    );

    final suggestions = SmartSuggestionEngine.generateSuggestions(
      rawEvents: [busy10am],
      expandedVisibleEvents: [busy10am],
      visibleTodos: [todo],
      dismissedPatternKeys: const {},
      skippedInstanceKeys: const {},
      referenceNow: refNow,
      rangeStart: DateTime(2026, 11, 28),
      rangeEnd: DateTime(2026, 11, 30),
      fallbackCalendarId: 'c1',
      fallbackCategoryId: 'cat_work',
    );

    final todoBlock = suggestions.firstWhere((s) => s.kind == SuggestionKind.todoTimeBlock);
    // 10:00 슬롯은 오전 회의와 충돌하므로 다음 빈 시간인 14:00 추천
    expect(todoBlock.suggestedStart, DateTime(2026, 11, 29, 14, 0));
  });

  test('GoogleOAuthService computes exact RFC 7636 S256 PKCE challenge and token expiry', () {
    // RFC 7636 Appendix B 공식 테스트 벡터 검증
    const rfcVerifier = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
    const rfcExpectedChallenge = 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM';
    expect(GoogleOAuthService.computeS256Challenge(rfcVerifier), rfcExpectedChallenge);

    final randomVerifier = GoogleOAuthService.generateCodeVerifier();
    expect(randomVerifier.length, greaterThanOrEqualTo(43));

    final expired = GoogleOAuthTokens(
      accessToken: 'abc',
      expiresAtMs: DateTime.now().millisecondsSinceEpoch + 60000, // 1분 남음 -> 선제 갱신 대상
    );
    expect(expired.isExpired, true);

    final fresh = GoogleOAuthTokens(
      accessToken: 'abc',
      expiresAtMs: DateTime.now().millisecondsSinceEpoch + 1800000, // 30분 남음 -> 유효
    );
    expect(fresh.isExpired, false);
  });

  test('Must-Keep and Sticker fields serialize cleanly and filter visibleEvents', () {
    final ev = CalendarEvent(
      id: 'mk1',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_work',
      title: '최종 계약 서명',
      startAt: DateTime(2026, 12, 12, 14, 0),
      endAt: DateTime(2026, 12, 12, 15, 30),
      isMustKeep: true,
      stickerId: 'star',
      emphasisColorValue: 0xFFB91C1C,
      updatedAtMs: 100,
    );
    final roundTrip = CalendarEvent.fromJson(ev.toJson());
    expect(roundTrip.isMustKeep, true);
    expect(roundTrip.stickerId, 'star');
    expect(roundTrip.emphasisColorValue, 0xFFB91C1C);

    final cleared = roundTrip.copyWith(clearSticker: true, clearEmphasisColor: true);
    expect(cleared.stickerId, isNull);
    expect(cleared.emphasisColorValue, isNull);
  });

  test('Context menu quick actions (must-keep, sticker, category, dday, duplicate, postpone) work with Undo', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    final ev = CalendarEvent(
      id: 'ctx_ev_1',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_work',
      title: '중요 회의',
      startAt: DateTime(2026, 12, 10, 10, 0),
      endAt: DateTime(2026, 12, 10, 11, 0),
      updatedAtMs: 1,
    );
    notifier.saveEvent(ev);
    notifier.toggleEventMustKeep('ctx_ev_1');
    notifier.setEventSticker('ctx_ev_1', 'fire');
    notifier.changeEventCategory('ctx_ev_1', 'cat_family');
    notifier.toggleEventDday('ctx_ev_1');
    notifier.moveEventToDate('ctx_ev_1', DateTime(2026, 12, 11));

    final updated = container.read(appStateProvider).events.firstWhere((e) => e.id == 'ctx_ev_1');
    expect(updated.isMustKeep, true);
    expect(updated.stickerId, 'fire');
    expect(updated.categoryId, 'cat_family');
    expect(updated.showDday, true);
    expect(updated.startDateOnly, DateTime(2026, 12, 11));

    notifier.duplicateEvent('ctx_ev_1');
    expect(container.read(appStateProvider).events.where((e) => e.title.contains('중요 회의')).length, 2);

    // Undo 직전 작업(복제) 되돌리기
    expect(notifier.undoLatest(), true);
    expect(container.read(appStateProvider).events.where((e) => e.title.contains('중요 회의')).length, 1);

    // 날짜 탭 정밀 이동 모드 검증
    notifier.startPendingMove(id: 'ctx_ev_1', title: '중요 회의', isTodo: false);
    expect(container.read(appStateProvider).pendingMoveItem?.id, 'ctx_ev_1');
    notifier.completePendingMoveOnDate(DateTime(2026, 12, 20));
    expect(container.read(appStateProvider).pendingMoveItem, isNull);
    final movedFinal = container.read(appStateProvider).events.firstWhere((e) => e.id == 'ctx_ev_1');
    expect(movedFinal.startDateOnly, DateTime(2026, 12, 20));
    expect(movedFinal.startAt.hour, 10); // 시간은 그대로 유지되고 날짜만 평행 이동

    // 복사 -> 여러 날짜에 연속 붙여넣기 -> 클립보드 해제 검증
    notifier.copyEventToClipboard('ctx_ev_1');
    expect(container.read(appStateProvider).copiedItem?.title, '중요 회의');
    final pasted1 = notifier.pasteCopiedItemToDate(DateTime(2026, 12, 24));
    final pasted2 = notifier.pasteCopiedItemToDate(DateTime(2026, 12, 27));
    expect(pasted1, isNotNull);
    expect(pasted2, isNotNull);
    final ev24 = container.read(appStateProvider).events.firstWhere((e) => e.id == pasted1);
    expect(ev24.startDateOnly, DateTime(2026, 12, 24));
    expect(ev24.startAt.hour, 10);
    expect(ev24.isMustKeep, true);
    expect(ev24.stickerId, 'fire');
    notifier.clearCopiedItem();
    expect(container.read(appStateProvider).copiedItem, isNull);
  });

  testWidgets('SmartCalUniversalApp renders onboarding, live Korean/English switching, and 6-week months', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    // 기본 시스템 언어 우선 동작 검증 (테스트 환경에서 한국어로 명시 전환 후 영어로 실시간 전환 검증)
    container.read(appStateProvider.notifier).setLanguageMode(AppLanguageMode.ko);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SmartCalUniversalApp(),
      ),
    );
    // 오프닝 스플래시(1.35s) + 페이드아웃(0.35s) 완료 대기
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('다음 단계로 →'), findsOneWidget);
    await tester.tap(find.text('다음 단계로 →'));
    await tester.pumpAndSettle();

    expect(find.text('Google 계정 연결하기 (권장)'), findsOneWidget);
    await tester.tap(find.text('나중에 연결하고 계속 →'));
    await tester.pumpAndSettle();

    expect(find.text('ShareCal 시작하기'), findsOneWidget);
    await tester.tap(find.text('ShareCal 시작하기'));
    await tester.pumpAndSettle();

    expect(find.text('오늘'), findsOneWidget);
    expect(find.text('월간'), findsOneWidget);
    expect(find.text('주간'), findsOneWidget);
    expect(find.text('일간'), findsOneWidget);

    // 6주 달력(2026년 5월: 1일 금요일 시작 -> 31일 일요일 6번째 줄) 잘림 방지 검증
    container.read(appStateProvider.notifier).selectDate(DateTime(2026, 5, 15));
    await tester.pumpAndSettle();
    expect(find.text('2026년 5월'), findsOneWidget);
    expect(find.text('31'), findsWidgets);

    // 설정에서 영어로 실시간 전환 검증 (앱 재시작 불필요)
    container.read(appStateProvider.notifier).setLanguageMode(AppLanguageMode.en);
    await tester.pumpAndSettle();
    expect(find.text('May 2026'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);
    expect(find.text('Week'), findsOneWidget);
    expect(find.text('Day'), findsOneWidget);
  });

  test('AdaptiveLayoutSpec adapts to phone, tablet, split-view, and foldable hinges', () {
    // 1) Compact phone / iPad 1/3 Split View
    final phone = AdaptiveLayoutSpec.from(width: 390, height: 844);
    expect(phone.sizeClass, WindowSizeClass.compact);
    expect(phone.navigationKind, AdaptiveNavKind.bottomBar);
    expect(phone.detailLayout, CalendarDetailLayout.bottomSheet);
    expect(phone.useDialogModals, false);

    // 2) Medium portrait: Galaxy Z Fold unfolded / iPad mini portrait -> bottomBar + bottomSplit
    final foldPortrait = AdaptiveLayoutSpec.from(width: 673, height: 841);
    expect(foldPortrait.sizeClass, WindowSizeClass.medium);
    expect(foldPortrait.navigationKind, AdaptiveNavKind.bottomBar);
    expect(foldPortrait.detailLayout, CalendarDetailLayout.bottomSplit);
    expect(foldPortrait.useDialogModals, true);

    // 2-b) Phone landscape -> left rail
    final phoneLand = AdaptiveLayoutSpec.from(width: 844, height: 390);
    expect(phoneLand.orientation, Orientation.landscape);
    expect(phoneLand.navigationKind, AdaptiveNavKind.rail);

    // 3) Expanded landscape: iPad Pro 11" landscape -> rail + sidePanel
    final ipad11Land = AdaptiveLayoutSpec.from(width: 1194, height: 834);
    expect(ipad11Land.sizeClass, WindowSizeClass.expanded);
    expect(ipad11Land.navigationKind, AdaptiveNavKind.rail);
    expect(ipad11Land.detailLayout, CalendarDetailLayout.sidePanel);

    // 4) Large landscape: iPad Pro 13" / Galaxy Tab Ultra -> sidebar + sidePanel
    final ipad13Land = AdaptiveLayoutSpec.from(width: 1366, height: 1024);
    expect(ipad13Land.sizeClass, WindowSizeClass.large);
    expect(ipad13Land.navigationKind, AdaptiveNavKind.sidebar);
    expect(ipad13Land.detailLayout, CalendarDetailLayout.sidePanel);
    expect(ipad13Land.gridColumns, 3);

    // 5) Foldable Book posture (vertical hinge half-opened)
    const verticalHinge = ui.DisplayFeature(
      bounds: ui.Rect.fromLTWH(340, 0, 24, 840),
      type: ui.DisplayFeatureType.hinge,
      state: ui.DisplayFeatureState.postureHalfOpened,
    );
    final bookFold = AdaptiveLayoutSpec.from(
      width: 704,
      height: 840,
      displayFeatures: const [verticalHinge],
    );
    expect(bookFold.posture, FoldablePosture.halfOpenedBook);
    expect(bookFold.detailLayout, CalendarDetailLayout.hingeBookSplit);

    // 6) Foldable Tabletop posture (horizontal hinge half-opened)
    const horizontalHinge = ui.DisplayFeature(
      bounds: ui.Rect.fromLTWH(0, 410, 840, 20),
      type: ui.DisplayFeatureType.fold,
      state: ui.DisplayFeatureState.postureHalfOpened,
    );
    final tabletopFold = AdaptiveLayoutSpec.from(
      width: 840,
      height: 840,
      displayFeatures: const [horizontalHinge],
    );
    expect(tabletopFold.posture, FoldablePosture.halfOpenedTabletop);
    expect(tabletopFold.detailLayout, CalendarDetailLayout.hingeTabletopSplit);

    // 7) Dynamic calendar cell item density scaling
    expect(AdaptiveLayoutSpec.maxSingleEventsForRowHeight(72, 26), 1);
    expect(AdaptiveLayoutSpec.maxSingleEventsForRowHeight(140, 26), 4);
  });

  test('compareHangulThenAlpha sorts Hangul 가나다 first, then English A-Z, then numbers/symbols', () {
    final names = ['Work', '가족 달력', '123 프로젝트', 'apple', '개인 일정', 'Beta', '대한민국 공휴일'];
    names.sort(compareHangulThenAlpha);
    expect(names, ['가족 달력', '개인 일정', '대한민국 공휴일', 'apple', 'Beta', 'Work', '123 프로젝트']);
  });

  test('Shared calendar creation, member invite, role update, and removal work cleanly', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    final calId = notifier.createSharedCalendar(
      name: '우리 가족 달력',
      colorValue: 0xFF10B981,
    );
    expect(calId.isNotEmpty, true);

    notifier.inviteSharedMember(
      calId,
      email: 'family@gmail.com',
      displayName: '가족',
      role: SharedCalendarRole.writer,
    );
    var cal = container.read(appStateProvider).calendars.firstWhere((c) => c.id == calId);
    expect(cal.members.any((m) => m.email == 'family@gmail.com' && m.role == SharedCalendarRole.writer), true);

    notifier.updateSharedMemberRole(calId, 'family@gmail.com', SharedCalendarRole.reader);
    cal = container.read(appStateProvider).calendars.firstWhere((c) => c.id == calId);
    expect(cal.members.firstWhere((m) => m.email == 'family@gmail.com').role, SharedCalendarRole.reader);

    notifier.removeSharedMember(calId, 'family@gmail.com');
    cal = container.read(appStateProvider).calendars.firstWhere((c) => c.id == calId);
    expect(cal.members.any((m) => m.email == 'family@gmail.com'), false);

    notifier.deleteSharedCalendar(calId);
    expect(container.read(appStateProvider).calendars.any((c) => c.id == calId), false);
  });

  test('Korea standard SchoolLevel presets compute period slots with lunch break accurately', () {
    expect(SchoolLevel.elementary.periodMinutes, 40);
    expect(SchoolLevel.middle.periodMinutes, 45);
    expect(SchoolLevel.high.periodMinutes, 50);
    expect(SchoolLevel.university50.periodMinutes, 50);
    expect(SchoolLevel.university75.periodMinutes, 75);

    const elem = SchoolTimetable(
      id: 't1',
      profileId: 'p1',
      title: '2026년 2학기',
      schoolLevel: SchoolLevel.elementary,
      firstPeriodStartMinutes: 9 * 60, // 09:00
      periodCount: 5,
      lunchAfterPeriod: 4,
      lunchMinutes: 45,
      updatedAtMs: 1,
    );
    final slots = elem.computePeriodSlots();
    expect(slots.length, 5);
    expect(slots[0].rangeLabel, '09:00~09:40');
    expect(slots[3].rangeLabel, '11:30~12:10');
    // 4교시 종료(12:10) + 점심 45분 -> 5교시 12:55~13:35
    expect(slots[4].rangeLabel, '12:55~13:35');
  });

  test('TimetableFreeSlotEngine finds common family free slots across overlaid multi-child timetables', () {
    const ttChild1 = SchoolTimetable(
      id: 'tt1',
      profileId: 'p1',
      title: '2026년 2학기',
      schoolLevel: SchoolLevel.elementary,
      firstPeriodStartMinutes: 9 * 60,
      periodCount: 5,
      lunchAfterPeriod: 4,
      lunchMinutes: 45,
      updatedAtMs: 1,
      entries: [
        TimetableEntry(
          id: 'e1',
          weekday: 3, // 수요일
          startMinutes: 9 * 60,
          endMinutes: 14 * 60,
          subject: '정규수업',
          colorValue: 0xFF4F46E5,
        ),
        TimetableEntry(
          id: 'e2',
          weekday: 3,
          startMinutes: 15 * 60,
          endMinutes: 16 * 60,
          subject: '영어학원',
          kind: TimetableEntryKind.academy,
          colorValue: 0xFF4F46E5,
        ),
      ],
    );
    const ttChild2 = SchoolTimetable(
      id: 'tt2',
      profileId: 'p2',
      title: '2026년 2학기',
      schoolLevel: SchoolLevel.elementary,
      firstPeriodStartMinutes: 9 * 60,
      periodCount: 4,
      lunchAfterPeriod: 4,
      lunchMinutes: 45,
      updatedAtMs: 1,
      entries: [
        TimetableEntry(
          id: 'e3',
          weekday: 3,
          startMinutes: 9 * 60,
          endMinutes: 13 * 60,
          subject: '정규수업',
          colorValue: 0xFF059669,
        ),
        TimetableEntry(
          id: 'e4',
          weekday: 3,
          startMinutes: 14 * 60,
          endMinutes: 15 * 60,
          subject: '태권도',
          kind: TimetableEntryKind.academy,
          colorValue: 0xFF059669,
        ),
      ],
    );

    final slots = TimetableFreeSlotEngine.findCommonFreeSlots(
      timetables: const [ttChild1, ttChild2],
      dayStartMin: 9 * 60,
      dayEndMin: 20 * 60,
      minDurationMin: 60,
    );
    final wedSlots = slots.where((s) => s.weekday == 3).toList();
    // 수요일 09:00~16:00은 두 자녀가 번갈아 바쁨 -> 16:00~20:00 (4시간) 공통 빈 시간
    expect(wedSlots.length, 1);
    expect(wedSlots.first.rangeLabel, '16:00~20:00');
    expect(wedSlots.first.durationLabelKo, '4시간');
  });

  test('AppStateNotifier manages timetable profiles, semester archive cloning, and sample family loader', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    notifier.loadSampleFamilyTimetables();
    var st = container.read(appStateProvider);
    expect(st.timetableProfiles.length, 2);
    expect(st.activeTimetables.length, 2);

    // 이전 학기 복제 시 기존 활성 학기는 자동 보관(isActive: false)되고 새 학기가 활성화됨
    final clonedId = notifier.cloneTimetable(
      'tt_sample_child1_active',
      newTitle: '2026년 여름 계절학기',
      termType: TimetableTermType.seasonal,
    );
    expect(clonedId.isNotEmpty, true);
    st = container.read(appStateProvider);
    final cloned = st.timetables.firstWhere((t) => t.id == clonedId);
    final prev = st.timetables.firstWhere((t) => t.id == 'tt_sample_child1_active');
    expect(cloned.isActive, true);
    expect(cloned.termType, TimetableTermType.seasonal);
    expect(cloned.entries.length, prev.entries.length);
    expect(prev.isActive, false);

    expect(container.read(appStateProvider).enableTimetableTab, false);
    notifier.setEnableTimetableTab(true);
    expect(container.read(appStateProvider).enableTimetableTab, true);

    notifier.setShowTimetableOnCalendar(true);
    expect(container.read(appStateProvider).showTimetableOnCalendar, true);
  });

  test('TrackerTaskItem evaluates date ranges, weekday repeats, 3-state progress, and streaks', () {
    // 2026-12-01 (화) ~ 2026-12-07 (월), 평일(월~금)만 반복
    final item = TrackerTaskItem(
      id: 'i1',
      title: '수학 기출',
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 7),
      repeatWeekdays: const {1, 2, 3, 4, 5},
      colorValue: 0xFF4F46E5,
      records: {
        '2026-12-01': const TrackerDayRecord(status: TrackerCheckStatus.done), // 1.0
        '2026-12-02': const TrackerDayRecord(status: TrackerCheckStatus.partial, note: '절반'), // 0.5
        '2026-12-03': const TrackerDayRecord(status: TrackerCheckStatus.done), // 1.0
      },
    );

    expect(item.isScheduledOn(DateTime(2026, 12, 1)), true); // 화
    expect(item.isScheduledOn(DateTime(2026, 12, 5)), false); // 토 (주말 제외)
    expect(item.isScheduledOn(DateTime(2026, 11, 30)), false); // 시작일 이전

    // 12/1~12/4 평일 4일 중 (1.0 + 0.5 + 1.0 + 0.0) / 4 = 2.5 / 4 = 0.625
    expect(item.progressRate(referenceDate: DateTime(2026, 12, 4)), closeTo(0.625, 0.001));
    // 오늘(12/4)은 미체크여도 어제(12/3)까지 3일 연속 달성 유지
    expect(item.currentStreak(referenceDate: DateTime(2026, 12, 4)), 3);
  });

  test('AppStateNotifier toggles enableTrackerTab and cycles 3-state tracker day records', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    expect(container.read(appStateProvider).enableTrackerTab, false);
    notifier.setEnableTrackerTab(true);
    expect(container.read(appStateProvider).enableTrackerTab, true);

    notifier.loadSampleTrackerProjects();
    var proj = container.read(appStateProvider).trackerProjects.firstWhere((p) => p.id == 'trk_sample_study');
    final targetDate = DateTime.now();

    // 1탭: none -> done -> partial -> none
    notifier.setTrackerDayRecord(proj.id, 'trki_sample_1', targetDate);
    proj = container.read(appStateProvider).trackerProjects.firstWhere((p) => p.id == 'trk_sample_study');
    expect(proj.items.first.recordOn(targetDate).status, TrackerCheckStatus.done);

    notifier.setTrackerDayRecord(proj.id, 'trki_sample_1', targetDate);
    proj = container.read(appStateProvider).trackerProjects.firstWhere((p) => p.id == 'trk_sample_study');
    expect(proj.items.first.recordOn(targetDate).status, TrackerCheckStatus.partial);

    notifier.setTrackerDayRecord(proj.id, 'trki_sample_1', targetDate);
    proj = container.read(appStateProvider).trackerProjects.firstWhere((p) => p.id == 'trk_sample_study');
    expect(proj.items.first.recordOn(targetDate).status, TrackerCheckStatus.none);

    // 포모도로 집중 시간 누적 + 자동 완료 체크 검증
    notifier.recordTrackerFocusSession(
      proj.id,
      'trki_sample_1',
      targetDate,
      addedMinutes: 25,
      markStatus: TrackerCheckStatus.done,
    );
    proj = container.read(appStateProvider).trackerProjects.firstWhere((p) => p.id == 'trk_sample_study');
    expect(proj.items.first.recordOn(targetDate).focusMinutes, 25);
    expect(proj.items.first.recordOn(targetDate).status, TrackerCheckStatus.done);
    expect(proj.totalFocusMinutesOn(referenceDate: targetDate), 25);

    // PomodoroController 프리셋 전환 검증
    final pCtrl = container.read(pomodoroProvider.notifier);
    pCtrl.selectPreset(PomodoroPreset.exam50);
    expect(container.read(pomodoroProvider).remainingSeconds, 50 * 60);
    expect(container.read(pomodoroProvider).formattedRemaining, '50:00');
  });

  test('Universal on-device search finds events, todos, timetables, and tracker projects', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    notifier.loadSampleDemoData();
    notifier.loadSampleFamilyTimetables();
    notifier.loadSampleTrackerProjects();

    final st = container.read(appStateProvider);
    final eventHits = runUniversalOnDeviceSearch(st, '제주도');
    expect(eventHits.any((h) => h.tab == SearchTargetTab.calendar), true);

    final ttHits = runUniversalOnDeviceSearch(st, '미적분');
    expect(ttHits.any((h) => h.tab == SearchTargetTab.timetable), true);

    final projHits = runUniversalOnDeviceSearch(st, '기말고사');
    expect(projHits.any((h) => h.tab == SearchTargetTab.tracker), true);

    // GoogleLwwCloudClient LWW 병합 검증 (TrackerProject updatedAtMs 최신본 채택)
    final oldProj = TrackerProject(
      id: 'p_sync',
      title: '이전 제목',
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 10),
      updatedAtMs: 100,
    );
    final newProj = oldProj.copyWith(title: '최신 제목', updatedAtMs: 200);
    final merged = GoogleLwwCloudClient.mergeByLastWriteWins<TrackerProject>(
      localList: [oldProj],
      remoteList: [newProj],
      getId: (p) => p.id,
      getUpdatedAtMs: (p) => p.updatedAtMs,
    );
    expect(merged.length, 1);
    expect(merged.first.title, '최신 제목');
  });

  test('Recurring To-Do spawns next cycle on completion and overdue To-Dos auto-rollover', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    final pastDue = DateTime(2026, 12, 1);
    final td = TodoItem(
      id: 'td_rec_1',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_finance',
      title: '월세 이체',
      dueDate: pastDue,
      autoRollover: true,
      repeatRule: 'MONTHLY',
      updatedAtMs: 100,
    );
    notifier.saveTodo(td);

    // 12월 4일 기준 12월 1일 미완료 할 일이 자동 이월됨
    final rolled = notifier.rolloverOverdueTodos(referenceDate: DateTime(2026, 12, 4));
    expect(rolled, 1);
    var cur = container.read(appStateProvider).todos.firstWhere((t) => t.id == 'td_rec_1');
    expect(cur.dueDateOnly, DateTime(2026, 12, 4));

    // 완료 처리 시 다음 달(2027-01-04) 반복 할 일이 자동 생성됨
    notifier.toggleTodoCompleted('td_rec_1');
    final allTodos = container.read(appStateProvider).todos;
    expect(allTodos.any((t) => !t.isCompleted && t.title == '월세 이체' && t.dueDateOnly == DateTime(2027, 1, 4)), true);
  });

  test('IcsService and ShareCalBackupPayload round-trip events and full app backup accurately', () {
    final ev = CalendarEvent(
      id: 'ev_ics_1',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_work',
      title: '프로젝트 킥오프',
      isAllDay: false,
      startAt: DateTime(2026, 12, 10, 10, 0),
      endAt: DateTime(2026, 12, 10, 11, 30),
      locationName: '강남역 3번 출구',
      description: '자료 지참',
      updatedAtMs: 100,
    );

    final ics = IcsService.exportEventsToIcs([ev]);
    expect(ics.contains('BEGIN:VCALENDAR'), true);
    expect(ics.contains('SUMMARY:프로젝트 킥오프'), true);

    final parsed = IcsService.parseIcsEvents(ics, calendarId: 'c1', categoryId: 'cat_work');
    expect(parsed.length, 1);
    expect(parsed.first.title, '프로젝트 킥오프');
    expect(parsed.first.locationName, '강남역 3번 출구');

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);
    notifier.loadSampleFamilyTimetables();
    notifier.loadSampleTrackerProjects();
    final backupJson = notifier.exportFullBackupJson();
    final decoded = ShareCalBackupPayload.tryDecodeJson(backupJson);
    expect(decoded, isNotNull);
    expect(decoded!.profiles.length, 2);
    expect(decoded.trackerProjects.length, 2);
  });

  test('Morning briefing summary and fixed-expense monthly presets work accurately', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    notifier.setEnableMorningBriefing(true);
    notifier.setMorningBriefingTime('07:30');
    expect(container.read(appStateProvider).enableMorningBriefing, true);
    expect(container.read(appStateProvider).morningBriefingTime, '07:30');

    notifier.addFixedExpensePreset(title: '월세 이체', amountWon: 650000, dayOfMonth: 25);
    final created = container.read(appStateProvider).todos.firstWhere((t) => t.title == '월세 이체');
    expect(created.amountWon, 650000);
    expect(created.repeatRule, 'MONTHLY');

    // 완료 시 다음 달 반복 할 일에도 amountWon(650000)이 유지됨
    notifier.toggleTodoCompleted(created.id);
    final nextMonth = container.read(appStateProvider).todos.firstWhere((t) => !t.isCompleted && t.title == '월세 이체');
    expect(nextMonth.amountWon, 650000);

    // 아침 브리핑 요약에 일정·할 일 카운트가 포함됨
    final briefing = notifier.buildMorningBriefingBody();
    expect(briefing.contains('오늘 일정'), true);
    expect(briefing.contains('마감 할 일'), true);

    // 말일(1월 31일) 매월 반복 할 일 완료 시 2월 28일로 정확히 클램프됨
    final jan31 = TodoItem(
      id: 'td_jan31',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_finance',
      title: '말일 정산',
      dueDate: DateTime(2026, 1, 31),
      repeatRule: 'MONTHLY',
      updatedAtMs: 100,
    );
    notifier.saveTodo(jan31);
    notifier.toggleTodoCompleted('td_jan31');
    final febSpawned = container
        .read(appStateProvider)
        .todos
        .firstWhere((t) => !t.isCompleted && t.title == '말일 정산');
    expect(febSpawned.dueDateOnly, DateTime(2026, 2, 28));
  });

  test('ReversePlannerEngine distributes tasks avoiding busy days and respects buffer/rest days', () {
    final start = DateTime(2026, 12, 7); // 월요일
    final target = DateTime(2026, 12, 13); // 일요일 (D-6)

    // 화요일(12/8)에 바쁜 일정 3개 배치
    final busyEvents = List.generate(
      3,
      (i) => CalendarEvent(
        id: 'busy_$i',
        calendarId: 'cal_google_primary',
        categoryId: 'cat_work',
        title: '긴 회의 $i',
        startAt: DateTime(2026, 12, 8, 9 + i * 3, 0),
        endAt: DateTime(2026, 12, 8, 11 + i * 3, 0),
        updatedAtMs: 100,
      ),
    );

    final draft = ReversePlannerEngine.generateDraft(
      input: ReversePlanInput(
        title: '기말고사 수학',
        startDate: start,
        targetDate: target,
        unitPrefix: '단원',
        totalUnits: 10,
        bufferDays: 1, // 토요일(12/12)까지 배분
        excludedWeekdays: const {6}, // 토요일 제외 -> 월~금 5일 가용
        respectBusySchedule: true,
      ),
      existingEvents: busyEvents,
    );

    expect(draft.totalItemCount, 10);
    expect(draft.days.length, 5);
    expect(draft.usedFallbackIgnoreRestDays, false);
    final totalAssigned = draft.days.fold<int>(0, (s, d) => s + d.assignedTitles.length);
    expect(totalAssigned, 10);

    // 바쁜 화요일(12/8)이 여유로운 월요일(12/7)보다 적거나 같게 배정됨
    final mon = draft.days.firstWhere((d) => d.date == DateTime(2026, 12, 7));
    final tue = draft.days.firstWhere((d) => d.date == DateTime(2026, 12, 8));
    expect(tue.busyScore > mon.busyScore, true);
    expect(tue.assignedTitles.length <= mon.assignedTitles.length, true);

    // TrackerProject 변환 검증
    final project = draft.toTrackerProject(id: 'trk_rev_1', updatedAtMs: 1234);
    expect(project.items.length, 10);
    expect(project.targetDate, target);
  });

  test('ClipboardScheduleDetector and Korean school notice OCR parser handle real notice samples accurately', () {
    // 1) 클립보드 감지기 정확도
    expect(ClipboardScheduleDetector.looksLikeSchedule('금요일 오후 7시 강남역 회식'), true);
    expect(ClipboardScheduleDetector.looksLikeSchedule('https://example.com/notice/123'), false);
    expect(ClipboardScheduleDetector.looksLikeSchedule('안녕'), false);
    expect(
      ClipboardScheduleDetector.contentFingerprint('  금요일  7시 '),
      ClipboardScheduleDetector.contentFingerprint('금요일 7시'),
    );

    // 2) 실제 샘플 1: 가정통신문 기말고사 기간 공지 (하단 발행일 12월 4일 오인 방지 + 기간 12/9~12/15 추출)
    const sampleExamNotice = '''
하나로! 세계로! 미래로! 서울고등학교
가정통신문
< 2026학년도 2학년 2학기 기말고사 실시 변경 안내 >
1. 2학기 기말고사 기간 : 2026년 12월 9일(수) ~ 12월 15일(화)
2. 등교 시간 안내: 2학년 학생 등교 08:00, 시험 시작 08:40
3. 스마트기기 활용 부정행위 예방을 위하여 학생은 흑색 연필만 소지가 가능합니다.
2026년 12월 4일
서울고등학교장
''';
    final examParsed = AiExtractorService.parseOnDeviceKoreanNlp(
      sampleExamNotice,
      DateTime(2026, 12, 5),
    );
    expect(examParsed.title, '2026학년도 2학년 2학기 기말고사 실시 변경 안내');
    expect(examParsed.hasExplicitDate, true);
    expect(examParsed.startDate, DateTime(2026, 12, 9));
    expect(examParsed.endDate, DateTime(2026, 12, 15));
    expect(examParsed.isAllDay, true);
    expect(examParsed.suggestedDday, true);

    // 3) 실제 샘플 2: 날짜 없는 성취평가 분할점수 안내 공지
    const sampleScoreNotice = '''
서울고등학교 가정통신문
<2026학년도 2학년 2학기 성취평가 분할점수 안내>
학부모님 안녕하십니까? 성취평가제 분할점수를 안내해 드립니다.
독서와 작문 91.19 68.82 49.43 29.43
미적분 I 59.01 43.43 29.21 13.40
''';
    final scoreParsed = AiExtractorService.parseOnDeviceKoreanNlp(
      sampleScoreNotice,
      DateTime(2026, 12, 5),
    );
    expect(scoreParsed.title, '2026학년도 2학년 2학기 성취평가 분할점수 안내');
    expect(scoreParsed.hasExplicitDate, false);
  });

  test('WeeklySummaryCardEngine and YearOverviewEngine compute weekly privacy cards and yearly heatmaps accurately', () {
    final mon = DateTime(2026, 12, 7);
    final examEv = CalendarEvent(
      id: 'ev_exam',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_work',
      title: '기말고사',
      isAllDay: true,
      startAt: DateTime(2026, 12, 9),
      endAt: DateTime(2026, 12, 11),
      showDday: true,
      isMustKeep: true,
      updatedAtMs: 100,
    );
    final expenseTodo = TodoItem(
      id: 'td_rent',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_finance',
      title: '관리비 이체',
      dueDate: DateTime(2026, 12, 10),
      amountWon: 250000,
      updatedAtMs: 100,
    );

    // 1) 프라이버시(금액 숨김 ON) vs OFF 검증
    final hiddenCard = WeeklySummaryCardEngine.build(
      options: WeeklySummaryOptions(referenceDate: mon, hideExpenseAmounts: true),
      events: [examEv],
      todos: [expenseTodo],
    );
    expect(hiddenCard.weekStart, DateTime(2026, 12, 7));
    expect(hiddenCard.weekEnd, DateTime(2026, 12, 13));
    expect(hiddenCard.totalEvents, 1); // 3일 일정이 중복 카운트되지 않고 1건으로 집계
    expect(hiddenCard.mustKeepCount, 1);
    expect(hiddenCard.featuredDdayTitle, '기말고사');
    expect(hiddenCard.featuredDdayLabel, 'D-2');
    expect(hiddenCard.toPlainTextSummary().contains('250,000원'), false);

    final shownCard = WeeklySummaryCardEngine.build(
      options: WeeklySummaryOptions(referenceDate: mon, hideExpenseAmounts: false),
      events: [examEv],
      todos: [expenseTodo],
    );
    expect(shownCard.toPlainTextSummary().contains('250,000원'), true);

    // 2) 연간 한눈에 보기 & 집중 잔디 히트맵 집계 검증
    final proj = TrackerProject(
      id: 'trk_y1',
      title: '수능 대비',
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 31),
      targetDate: DateTime(2026, 12, 4),
      items: [
        TrackerTaskItem(
          id: 'it_1',
          title: '수학',
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 31),
          colorValue: 0xFF4F46E5,
          records: const {
            '2026-12-01': TrackerDayRecord(status: TrackerCheckStatus.done, focusMinutes: 30),
            '2026-12-02': TrackerDayRecord(status: TrackerCheckStatus.done, focusMinutes: 130),
            '2026-12-03': TrackerDayRecord(status: TrackerCheckStatus.partial, focusMinutes: 65),
          },
        ),
      ],
      updatedAtMs: 100,
    );
    final yearData = YearOverviewEngine.build(
      year: 2026,
      events: [examEv],
      projects: [proj],
      referenceToday: DateTime(2026, 12, 5),
    );
    expect(yearData.totalFocusMinutes, 225);
    expect(yearData.longestStreakDays, 3);
    expect(yearData.activeDaysCount, 3);
    expect(yearData.summaryFor(DateTime(2026, 12, 2)).activityLevel, 4);
    expect(yearData.summaryFor(DateTime(2026, 12, 9)).hasDday, true);
  });

  test('Lightweight universal Shopping List manages groups, favorites, check/clear, and share text cleanly', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    expect(container.read(appStateProvider).enableShoppingList, false);
    notifier.setEnableShoppingList(true);
    expect(container.read(appStateProvider).enableShoppingList, true);

    // 커스텀 그룹 추가 & 품목 추가
    final customGrpId = notifier.addShoppingGroup(name: '다이소', emoji: '🏪');
    notifier.addShoppingItem(groupId: kShoppingGroupGroceryId, title: '우유', memo: '2개');
    notifier.addShoppingItem(groupId: kShoppingGroupStudyId, title: '수능특강 수학');
    notifier.addShoppingItem(groupId: customGrpId, title: '정리함');

    final items = container.read(appStateProvider).visibleShoppingItems;
    expect(items.length, 3);

    // 체크 및 구매 완료 비우기
    final milk = items.firstWhere((i) => i.title == '우유');
    notifier.toggleShoppingItemChecked(milk.id);
    expect(
      container.read(appStateProvider).visibleShoppingItems.firstWhere((i) => i.id == milk.id).isChecked,
      true,
    );

    final shareText = formatShoppingShareText(
      groupLabel: '🛒 장보기',
      items: container.read(appStateProvider).visibleShoppingItems,
    );
    expect(shareText.contains('수능특강 수학'), true);
    expect(shareText.contains('구매 완료 (1개): 우유'), true);

    notifier.clearCheckedShoppingItems();
    expect(container.read(appStateProvider).visibleShoppingItems.length, 2);

    // 커스텀 그룹 삭제 시 해당 그룹 품목이 장보기 그룹으로 안전 이동
    notifier.deleteShoppingGroup(customGrpId);
    final moved = container
        .read(appStateProvider)
        .visibleShoppingItems
        .firstWhere((i) => i.title == '정리함');
    expect(moved.groupId, kShoppingGroupGroceryId);

    // 현장 가격 입력 시 자동 체크 완료 & 합계 검증
    notifier.updateShoppingItemPrice(moved.id, 14500, autoCheck: true);
    final priced = container
        .read(appStateProvider)
        .visibleShoppingItems
        .firstWhere((i) => i.id == moved.id);
    expect(priced.priceWon, 14500);
    expect(priced.isChecked, true);
  });

  test('VisitCounterStatsEngine computes daily multi-visits and week/month/year trends + TodoItem memo fields', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    notifier.setEnableVisitCounter(true);
    final day1 = DateTime(2026, 12, 5);
    notifier.incrementVisitCounter('vc_coffee', date: day1, delta: 1);
    notifier.incrementVisitCounter('vc_coffee', date: day1, delta: 1); // 하루 2회
    notifier.incrementVisitCounter('vc_dining', date: day1, delta: 1);

    final counters = container.read(appStateProvider).visibleVisitCounters;
    final weekReport = VisitCounterStatsEngine.compute(
      counters: counters,
      period: VisitStatsPeriod.week,
      referenceDate: day1,
    );
    expect(weekReport.totalVisits, 3);
    expect(weekReport.totalEstimatedWon, 25000); // 5000*2 + 15000*1
    expect(weekReport.trendBuckets.length, 7);

    final monthReport = VisitCounterStatsEngine.compute(
      counters: counters,
      period: VisitStatsPeriod.month,
      referenceDate: day1,
    );
    expect(monthReport.trendBuckets.length, 5);

    final yearReport = VisitCounterStatsEngine.compute(
      counters: counters,
      period: VisitStatsPeriod.year,
      referenceDate: day1,
    );
    expect(yearReport.trendBuckets.length, 12);
    expect(yearReport.trendBuckets[11].count, 3); // 12월

    // TodoItem 포스트잇 자유 메모 + Google Tasks 필드 직렬화 왕복 검증
    final memoTodo = TodoItem(
      id: 'td_memo_1',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_personal',
      title: '분할점수 참고',
      memo: '미적분 A 59.01',
      dueDate: day1,
      isFreeMemo: true,
      isPinned: true,
      noteColorValue: 0xFFFEF9C3,
      googleTaskId: 'gtask_abc',
      updatedAtMs: 500,
    );
    final decoded = TodoItem.fromJson(memoTodo.toJson());
    expect(decoded.isFreeMemo, true);
    expect(decoded.isPinned, true);
    expect(decoded.noteColorValue, 0xFFFEF9C3);
    expect(decoded.googleTaskId, 'gtask_abc');
  });

  test('Cross-feature isolation: free memos excluded from calendar/rollover/briefing/reminders, backup v3 & search include shopping/visits', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    final pastDay = DateTime(2026, 12, 1);
    final today = DateTime(2026, 12, 5);
    final freeMemo = TodoItem(
      id: 'td_free_memo_iso',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_personal',
      title: '자유 아이디어 메모',
      memo: '주차장 출구 위치 기억하기',
      dueDate: pastDay,
      autoRollover: true,
      reminders: const ['당일 09:00'],
      isFreeMemo: true,
      updatedAtMs: 1000,
    );
    notifier.saveTodo(freeMemo);

    // 1) 자유 메모는 visibleTodos(할 일·메모 보드)에는 포함되지만 calendarVisibleTodos(달력)에서는 격리됨
    final st1 = container.read(appStateProvider);
    expect(st1.visibleTodos.any((t) => t.id == 'td_free_memo_iso'), true);
    expect(st1.calendarVisibleTodos.any((t) => t.id == 'td_free_memo_iso'), false);

    // 2) 자유 메모는 자동 이월(rollover) 대상에서 제외되며 날짜가 변하지 않음
    notifier.rolloverOverdueTodos(referenceDate: today);
    final memoAfterRollover = container
        .read(appStateProvider)
        .todos
        .firstWhere((t) => t.id == 'td_free_memo_iso');
    expect(memoAfterRollover.dueDateOnly, pastDay);

    // 3) 자유 메모는 ReminderScheduler 알림 계산 및 주간 요약 카드에서 제외됨
    expect(
      ReminderScheduler.computeTodoNotifications(freeMemo, now: DateTime(2026, 11, 30)),
      isEmpty,
    );
    final weekly = WeeklySummaryCardEngine.build(
      options: WeeklySummaryOptions(referenceDate: pastDay),
      events: const [],
      todos: [freeMemo],
    );
    expect(weekly.totalTodos, 0);

    // 4) 쇼핑 아이템 & 방문 카운터가 JSON 전체 백업(schemaVersion 3)에 왕복 포함되고 통합 검색에서 찾아짐
    notifier.setEnableShoppingList(true);
    notifier.addShoppingItem(groupId: 'shop_mart', title: '제주 감귤 한 박스');
    final addedShop = container
        .read(appStateProvider)
        .shoppingItems
        .firstWhere((i) => i.title == '제주 감귤 한 박스');
    notifier.updateShoppingItemPrice(addedShop.id, 14900);
    notifier.setEnableVisitCounter(true);
    final firstVisitId = container.read(appStateProvider).visitCounters.first.id;
    notifier.incrementVisitCounter(firstVisitId, date: today, delta: 2);

    final searchHits = runUniversalOnDeviceSearch(container.read(appStateProvider), '감귤');
    expect(
      searchHits.any((h) => h.tab == SearchTargetTab.shopping && h.badge == '쇼핑' && h.title.contains('제주 감귤')),
      true,
    );
    final memoHits = runUniversalOnDeviceSearch(container.read(appStateProvider), '주차장 출구');
    expect(memoHits.any((h) => h.badge == '메모' && h.title == '자유 아이디어 메모'), true);

    // 5) Google Tasks UTC 자정 due 문자열이 시간대 밀림 없이 정확한 날짜로 파싱됨
    expect(
      GoogleTasksApiClient.parseGoogleTaskDueDate('2026-12-05T00:00:00.000Z'),
      DateTime(2026, 12, 5),
    );
    expect(GoogleTasksApiClient.parseGoogleTaskDueDate(null), isNull);

    final backupJson = notifier.exportFullBackupJson();
    final decoded = ShareCalBackupPayload.tryDecodeJson(backupJson);
    expect(decoded, isNotNull);
    expect(decoded!.shoppingItems.any((i) => i.title == '제주 감귤 한 박스' && i.priceWon == 14900), true);
    expect(decoded.visitCounters.firstWhere((v) => v.id == firstVisitId).countOn(today), 2);

    // 6) 기기 OS 달력 이벤트(ek_ev_)는 JSON 전체 백업에서 자동 제외됨
    notifier.saveEvent(
      CalendarEvent(
        id: 'ek_ev_device_only_1',
        calendarId: 'ek_1',
        categoryId: 'cat_personal',
        title: '기기 전용 OS 일정',
        isAllDay: true,
        startAt: today,
        endAt: today,
        updatedAtMs: 2000,
      ),
    );
    final backupAfterOsEvent = ShareCalBackupPayload.tryDecodeJson(notifier.exportFullBackupJson());
    expect(backupAfterOsEvent!.events.any((e) => e.id == 'ek_ev_device_only_1'), false);

    // 7) 프로필 삭제 시 연결된 프로젝트 트래커의 profileId가 고아 참조 없이 자동 해제됨
    notifier.loadSampleFamilyTimetables();
    notifier.loadSampleTrackerProjects();
    final targetProfileId = container.read(appStateProvider).timetableProfiles.first.id;
    expect(
      container.read(appStateProvider).trackerProjects.any((p) => p.profileId == targetProfileId),
      true,
    );
    notifier.deleteTimetableProfile(targetProfileId);
    expect(
      container.read(appStateProvider).trackerProjects.any((p) => p.profileId == targetProfileId),
      false,
    );
  });

  test('Anniversary & Gift History: JSON round-trip, ledger totals, search indexing, and privacy isolation', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    final day = DateTime(2026, 12, 20);
    final anniv = CalendarEvent(
      id: 'ev_anniv_mom',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_family',
      title: '어머니 음력 생신',
      isAllDay: true,
      startAt: day,
      endAt: day,
      isLunar: true,
      showDday: true,
      anniversaryKind: AnniversaryKind.birthday,
      updatedAtMs: 1000,
    );
    notifier.saveEvent(anniv);
    notifier.addGiftHistoryEntry(
      eventId: 'ev_anniv_mom',
      year: 2025,
      direction: GiftDirection.sent,
      amountWon: 200000,
      itemNote: '카네이션 꽃바구니',
      memo: '아주 좋아하심',
    );
    notifier.addGiftHistoryEntry(
      eventId: 'ev_anniv_mom',
      year: 2026,
      direction: GiftDirection.received,
      amountWon: 100000,
      itemNote: '용돈 봉투',
    );

    final saved = container.read(appStateProvider).events.firstWhere((e) => e.id == 'ev_anniv_mom');
    expect(saved.giftHistory.length, 2);
    expect(saved.giftHistory.first.year, 2026);
    expect(saved.giftHistory.last.formatOneLineKo(), '2025 · 보냄 · 20만원 · 카네이션 꽃바구니');

    // JSON 왕복 직렬화 검증
    final decoded = CalendarEvent.fromJson(saved.toJson());
    expect(decoded.anniversaryKind, AnniversaryKind.birthday);
    expect(decoded.giftHistory.length, 2);
    expect(decoded.giftHistory.last.amountWon, 200000);

    // 장부 합계 계산 검증
    final rows = saved.giftHistory
        .map(
          (g) => AnniversaryLedgerRow(
            eventId: saved.id,
            eventTitle: saved.title,
            kind: AnniversaryKind.birthday,
            isLunar: true,
            eventDate: day,
            entry: g,
          ),
        )
        .toList();
    final totals = AnniversaryLedgerStats.computeTotals(rows);
    expect(totals.sentTotalWon, 200000);
    expect(totals.receivedTotalWon, 100000);
    expect(totals.entryCount, 2);

    // 통합 검색에서 선물명('꽃바구니')으로 경조사 배지 검색됨
    final hits = runUniversalOnDeviceSearch(container.read(appStateProvider), '꽃바구니');
    expect(hits.any((h) => h.badge == '경조사' && h.title == '어머니 음력 생신'), true);

    // 프라이버시 격리: .ics 내보내기 및 주간 요약 카드에 금액/축의금이 노출되지 않음
    final ics = IcsService.exportEventsToIcs([saved]);
    expect(ics.contains('200000'), false);
    expect(ics.contains('꽃바구니'), false);
    final weekly = WeeklySummaryCardEngine.build(
      options: WeeklySummaryOptions(referenceDate: day),
      events: [saved],
      todos: const [],
    );
    expect(weekly.toPlainTextSummary().contains('200000'), false);
    expect(weekly.toPlainTextSummary().contains('꽃바구니'), false);

    // 기록 삭제 동작 검증
    final delId = saved.giftHistory.first.id;
    notifier.deleteGiftHistoryEntry(eventId: 'ev_anniv_mom', entryId: delId);
    expect(
      container.read(appStateProvider).events.firstWhere((e) => e.id == 'ev_anniv_mom').giftHistory.length,
      1,
    );
  });

  test('Cancelled events skip reminders/conflicts/briefing, and WeeklySummaryCard sorts chronologically with profile badges', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    final mon = DateTime(2026, 12, 7); // 월요일
    final evLate = CalendarEvent(
      id: 'ev_late',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_family',
      title: '저녁 외식',
      isAllDay: false,
      startAt: DateTime(2026, 12, 7, 19, 0),
      endAt: DateTime(2026, 12, 7, 20, 30),
      reminderMinutes: const [30],
      updatedAtMs: 1000,
    );
    final evCancelled = CalendarEvent(
      id: 'ev_cancel',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_personal',
      title: '치과 예약',
      isAllDay: false,
      startAt: DateTime(2026, 12, 7, 19, 0),
      endAt: DateTime(2026, 12, 7, 20, 0),
      reminderMinutes: const [30],
      updatedAtMs: 1000,
    );
    notifier.saveEvent(evLate);
    notifier.saveEvent(evCancelled);

    // 취소 전에는 19:00 겹침 충돌 감지됨
    expect(
      CalendarLayoutEngine.findConflicts(
        startAt: evLate.startAt,
        endAt: evLate.endAt,
        isAllDay: false,
        existingEvents: container.read(appStateProvider).events,
        excludeEventId: evLate.id,
      ).length,
      1,
    );

    // 일정 취소 토글 -> 충돌 제외 + 미리 알림 0건
    notifier.toggleEventCancelled('ev_cancel');
    final cancelledSaved =
        container.read(appStateProvider).events.firstWhere((e) => e.id == 'ev_cancel');
    expect(cancelledSaved.isCancelled, true);
    expect(
      ReminderScheduler.computeEventNotifications(cancelledSaved, now: DateTime(2026, 12, 7, 10, 0)),
      isEmpty,
    );
    expect(
      CalendarLayoutEngine.findConflicts(
        startAt: evLate.startAt,
        endAt: evLate.endAt,
        isAllDay: false,
        existingEvents: container.read(appStateProvider).events,
        excludeEventId: evLate.id,
      ),
      isEmpty,
    );

    // 주간 공유 카드 v2: 할 일(-2) -> 15:00 시간표(프로필명 포함) -> 19:00 일정 시간순 정렬 & 취소 일정 제외
    final profile = FamilyProfile(
      id: 'p_kid1',
      name: '첫째',
      subtitle: '초5',
      colorValue: 0xFF8B5CF6,
      updatedAtMs: 100,
    );
    final tt = SchoolTimetable(
      id: 'tt_1',
      profileId: 'p_kid1',
      title: '2026 2학기',
      schoolLevel: SchoolLevel.elementary,
      firstPeriodStartMinutes: 9 * 60,
      periodCount: 6,
      lunchAfterPeriod: 4,
      lunchMinutes: 50,
      isActive: true,
      entries: const [
        TimetableEntry(
          id: 'te_1',
          weekday: 1,
          startMinutes: 15 * 60,
          endMinutes: 16 * 60,
          subject: '영어 학원',
          colorValue: 0xFF8B5CF6,
        ),
      ],
      updatedAtMs: 100,
    );
    final td = TodoItem(
      id: 'td_mon',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_personal',
      title: '준비물 챙기기',
      dueDate: mon,
      updatedAtMs: 100,
    );
    final summary = WeeklySummaryCardEngine.build(
      options: WeeklySummaryOptions(referenceDate: mon),
      events: [evLate, cancelledSaved],
      todos: [td],
      activeTimetables: [tt],
      categories: container.read(appStateProvider).categories,
      profiles: [profile],
    );
    final monLines = summary.days.first.lines;
    expect(monLines.length, 3); // 치과 예약(취소) 제외
    expect(monLines[0].title, '준비물 챙기기'); // 할 일 최상단
    expect(monLines[1].title, '영어 학원'); // 15:00
    expect(monLines[1].ownerLabel, '첫째'); // 프로필 배지
    expect(monLines[2].title, '저녁 외식'); // 19:00
    expect(summary.toPlainTextSummary().contains('[첫째]'), true);

    // 4) 스코프 엄격 필터링 검증: 사용자 본인(selfOnly) vs 프로필(첫째)
    final evChild = CalendarEvent(
      id: 'ev_child_1',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_family',
      title: '첫째 소아과 진료',
      startAt: DateTime(2026, 12, 7, 16, 0),
      endAt: DateTime(2026, 12, 7, 17, 0),
      updatedAtMs: 100,
    );
    final selfOnly = WeeklySummaryCardEngine.build(
      options: WeeklySummaryOptions(
        referenceDate: mon,
        scope: WeeklySummaryScope.selfOnly,
      ),
      events: [evLate, evChild],
      todos: [td],
      activeTimetables: [tt],
      categories: container.read(appStateProvider).categories,
      profiles: [profile],
    );
    final selfTitles = selfOnly.days.first.lines.map((l) => l.title).toList();
    expect(selfTitles, contains('저녁 외식'));
    expect(selfTitles, contains('준비물 챙기기'));
    expect(selfTitles, isNot(contains('영어 학원'))); // 가족 시간표 제외
    expect(selfTitles, isNot(contains('첫째 소아과 진료'))); // 가족 이름 일정 제외

    final childOnly = WeeklySummaryCardEngine.build(
      options: WeeklySummaryOptions(
        referenceDate: mon,
        scope: WeeklySummaryScope.profile,
        profileId: 'p_kid1',
      ),
      events: [evLate, evChild],
      todos: [td],
      activeTimetables: [tt],
      categories: container.read(appStateProvider).categories,
      profiles: [profile],
    );
    final childTitles = childOnly.days.first.lines.map((l) => l.title).toList();
    expect(childTitles, contains('영어 학원'));
    expect(childTitles, contains('첫째 소아과 진료'));
    expect(childTitles, isNot(contains('저녁 외식'))); // 본인 일정 제외
    expect(childTitles, isNot(contains('준비물 챙기기'))); // 본인 할 일 제외
  });

  test('ShiftLaborEngine computes overnight, meal/break deduction, overtime, holiday, pay & v4 backup accurately', () {
    // 1) 심야 교대 N (22:30~07:30 = 9h 체류, 60분 휴게 -> 8h 실근무, 비심야 90분에서 휴게 60분 공제 -> 심야 450분 = 7.5h)
    final nightShift = ShiftAssignment(
      dateKey: '2026-12-01', // 화요일
      presetId: 'shift_n',
      code: 'N',
      label: '심야',
      startMinutes: 22 * 60 + 30,
      endMinutes: 7 * 60 + 30,
      breakMinutes: 60,
      colorValue: 0xFF6366F1,
      updatedAtMs: 100,
    );
    expect(nightShift.grossMinutes, 540);
    expect(nightShift.netWorkMinutes, 480);
    expect(ShiftLaborEngine.computeNightMinutes(nightShift), 450);

    // 2) 주간 연장 근무 (09:00~20:30 = 11.5h 체류, 점심+저녁 90분 공제 -> 10h 실근무 -> 2h 연장)
    final overtimeShift = ShiftAssignment(
      dateKey: '2026-12-02', // 수요일
      presetId: 'custom',
      code: '근무',
      label: '야근',
      startMinutes: 9 * 60,
      endMinutes: 20 * 60 + 30,
      breakMinutes: 90,
      colorValue: 0xFF10B981,
      updatedAtMs: 100,
    );
    expect(overtimeShift.netWorkMinutes, 600);
    expect(ShiftLaborEngine.computeNightMinutes(overtimeShift), 0);

    // 3) 일요일 휴일 근무 (09:00~18:00, 60분 휴게 -> 8h 휴일근로)
    final sundayShift = ShiftAssignment(
      dateKey: '2026-12-06', // 일요일
      presetId: 'shift_day96',
      code: '근무',
      label: '휴일',
      startMinutes: 9 * 60,
      endMinutes: 18 * 60,
      breakMinutes: 60,
      colorValue: 0xFF0EA5E9,
      updatedAtMs: 100,
    );
    final offShift = ShiftAssignment(
      dateKey: '2026-12-03',
      presetId: 'shift_off',
      code: 'OFF',
      label: '휴무',
      startMinutes: 0,
      endMinutes: 0,
      breakMinutes: 0,
      colorValue: 0xFF94A3B8,
      isOff: true,
      updatedAtMs: 100,
    );

    final payConfig = const ShiftPayConfig(monthlySalaryWon: 3000000, monthlyStandardHours: 209);
    final summary = ShiftLaborEngine.computeMonthlySummary(
      year: 2026,
      month: 12,
      assignments: [nightShift, overtimeShift, sundayShift, offShift],
      payConfig: payConfig,
    );
    expect(summary.workDays, 3);
    expect(summary.offDays, 1);
    expect(summary.totalNetMinutes, 480 + 600 + 480);
    expect(summary.regularDayMinutes + summary.nightMinutes, summary.totalNetMinutes);
    expect(summary.overtimeMinutes, 120);
    expect(summary.nightMinutes, 450);
    expect(summary.holidayMinutes, 480);
    expect(summary.hourlyWageWon, (3000000 / 209).round());
    expect(summary.estimatedExtraPayWon, greaterThan(0));

    // 3-2) 근무표 공유 텍스트: 근무일·시간 포함, 급여/수당 금액은 프라이버시상 비노출
    final shareText = ShiftLaborEngine.buildPlainTextShareSummary(
      year: 2026,
      month: 12,
      assignments: [nightShift, overtimeShift, sundayShift, offShift],
      summary: summary,
    );
    expect(shareText.contains('2026년 12월 근무표'), true);
    expect(shareText.contains('[N]'), true);
    expect(shareText.contains('3000000'), false);
    expect(shareText.contains('원'), false);

    // 3-3) 시급제(파트타임) 주휴수당 + 5인 이상/미만 가산수당 검증 (이중 계산 없음)
    final partTimeShifts = [
      ShiftAssignment(
        dateKey: '2026-12-07', // 월 10h (2h 연장)
        presetId: 'custom',
        code: '근무',
        label: '파트',
        startMinutes: 9 * 60,
        endMinutes: 20 * 60,
        breakMinutes: 60,
        colorValue: 0xFF0EA5E9,
        updatedAtMs: 100,
      ),
      ShiftAssignment(
        dateKey: '2026-12-09', // 수 10h -> 해당 주 총 20h (>= 15h -> 주휴 4h 발생)
        presetId: 'custom',
        code: '근무',
        label: '파트',
        startMinutes: 9 * 60,
        endMinutes: 20 * 60,
        breakMinutes: 60,
        colorValue: 0xFF0EA5E9,
        updatedAtMs: 100,
      ),
    ];
    final hourlyOver5 = ShiftLaborEngine.computeMonthlySummary(
      year: 2026,
      month: 12,
      assignments: partTimeShifts,
      payConfig: const ShiftPayConfig(
        payType: ShiftPayType.hourly,
        hourlyWageInputWon: 10000,
        includeWeeklyHolidayPay: true,
        isOverFiveEmployees: true,
      ),
    );
    expect(hourlyOver5.basePayWon, 200000); // 20h * 10,000
    expect(hourlyOver5.weeklyHolidayEligibleWeeks, 1);
    expect(hourlyOver5.weeklyHolidayPayWon, 40000); // (20/40)*8 * 10,000
    expect(hourlyOver5.estimatedExtraPayWon, 20000); // 연장 4h * 0.5 * 10,000 (기본급 1.0x 중복 제외)
    expect(hourlyOver5.estimatedTotalPayWon, 260000);

    final hourlyUnder5 = ShiftLaborEngine.computeMonthlySummary(
      year: 2026,
      month: 12,
      assignments: partTimeShifts,
      payConfig: const ShiftPayConfig(
        payType: ShiftPayType.hourly,
        hourlyWageInputWon: 10000,
        includeWeeklyHolidayPay: true,
        isOverFiveEmployees: false,
      ),
    );
    expect(hourlyUnder5.estimatedExtraPayWon, 0);
    expect(hourlyUnder5.estimatedTotalPayWon, 240000); // 기본급 + 주휴수당만

    // 3-4) 월 경계 주(11/30 월 8h + 12/2 수 8h = 주 16h) -> 일요일(12/6)이 속한 12월에 주휴수당 귀속, 11월 중복 없음
    final boundaryShifts = [
      ShiftAssignment(
        dateKey: '2026-11-30',
        presetId: 'custom',
        code: '근무',
        label: '파트',
        startMinutes: 9 * 60,
        endMinutes: 18 * 60,
        breakMinutes: 60,
        colorValue: 0xFF0EA5E9,
        updatedAtMs: 100,
      ),
      ShiftAssignment(
        dateKey: '2026-12-02',
        presetId: 'custom',
        code: '근무',
        label: '파트',
        startMinutes: 9 * 60,
        endMinutes: 18 * 60,
        breakMinutes: 60,
        colorValue: 0xFF0EA5E9,
        updatedAtMs: 100,
      ),
    ];
    const hourlyCfg = ShiftPayConfig(
      payType: ShiftPayType.hourly,
      hourlyWageInputWon: 10000,
      includeWeeklyHolidayPay: true,
      isOverFiveEmployees: false,
    );
    final novSum = ShiftLaborEngine.computeMonthlySummary(
      year: 2026,
      month: 11,
      assignments: boundaryShifts,
      payConfig: hourlyCfg,
    );
    final decSum = ShiftLaborEngine.computeMonthlySummary(
      year: 2026,
      month: 12,
      assignments: boundaryShifts,
      payConfig: hourlyCfg,
    );
    expect(novSum.weeklyHolidayEligibleWeeks, 0);
    expect(decSum.weeklyHolidayEligibleWeeks, 1);
    expect(decSum.weeklyHolidayPayWon, 32000); // (16/40)*8 * 10,000

    // 4) 컨트롤러 패턴 채우기 + 백업 v4 라운드트립
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);
    notifier.setEnableShiftTab(true);
    notifier.updateShiftPayConfig(payConfig);
    notifier.applyShiftPattern(
      startDate: DateTime(2026, 12, 1),
      daysCount: 4,
      pattern: [kDefaultShiftPresets[0], kDefaultShiftPresets[2]],
      breakMinutesOverride: 90,
    );
    expect(container.read(appStateProvider).visibleShiftAssignments.length, 4);
    expect(container.read(appStateProvider).visibleShiftAssignments.first.breakMinutes, 90);

    final jsonStr = notifier.exportFullBackupJson();
    expect(RegExp(r'"schemaVersion"\s*:\s*4').hasMatch(jsonStr), true);
    final decoded = ShareCalBackupPayload.tryDecodeJson(jsonStr);
    expect(decoded, isNotNull);
    expect(decoded!.shiftAssignments.length, 4);
    expect(decoded.shiftPayConfig?.monthlySalaryWon, 3000000);
  });

  test('AnniversaryMilestoneCalc and GiftHistoryEntry placeMealNote work accurately', () {
    final origin = DateTime(2020, 5, 14);
    expect(AnniversaryMilestoneCalc.yearsElapsed(origin, DateTime(2026, 5, 13)), 5);
    expect(AnniversaryMilestoneCalc.yearsElapsed(origin, DateTime(2026, 5, 14)), 6);
    expect(AnniversaryMilestoneCalc.daysSinceOrigin(origin, DateTime(2020, 5, 14)), 1);
    expect(
      AnniversaryMilestoneCalc.formatMilestoneBadgeKo(origin, DateTime(2026, 5, 14)),
      contains('6주년'),
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);
    final anniv = CalendarEvent(
      id: 'ev_anniv_test',
      calendarId: 'cal_google_primary',
      categoryId: 'cat_family',
      title: '결혼기념일',
      isAllDay: true,
      startAt: DateTime(2020, 5, 14),
      endAt: DateTime(2020, 5, 14),
      rrule: 'FREQ=YEARLY',
      anniversaryKind: AnniversaryKind.wedding,
      anniversaryOriginDate: origin,
      updatedAtMs: 100,
    );
    notifier.saveEvent(anniv);
    notifier.addGiftHistoryEntry(
      eventId: 'ev_anniv_test',
      year: 2026,
      direction: GiftDirection.sent,
      amountWon: 200000,
      itemNote: '꽃다발',
      placeMealNote: '성수동 스테이크',
      memo: '분위기 좋았음',
    );
    final saved = container.read(appStateProvider).events.firstWhere((e) => e.id == 'ev_anniv_test');
    expect(saved.anniversaryOriginDate, origin);
    expect(saved.giftHistory.length, 1);
    expect(saved.giftHistory.first.formatOneLineKo(), contains('🍽 성수동 스테이크'));
    expect(saved.giftHistory.first.formatOneLineKo(), contains('꽃다발'));
  });

  test('GoogleCalendarApiClient builds/parses all-day & timed shared events and merges LWW accurately', () {
    // 1) 종일 일정 직렬화 시 Google 표준 exclusive endDate (+1일) 생성 & 역변환 시 inclusive 복원
    final allDay = CalendarEvent(
      id: 'ev_shared_1',
      calendarId: 'cal_shared_family',
      categoryId: 'cat_family',
      title: '가족 제주 여행',
      isAllDay: true,
      startAt: DateTime(2026, 12, 20),
      endAt: DateTime(2026, 12, 22),
      locationName: '제주도',
      updatedAtMs: 1000,
    );
    final body = GoogleCalendarApiClient.buildGoogleEventBody(allDay);
    expect((body['start'] as Map)['date'], '2026-12-20');
    expect((body['end'] as Map)['date'], '2026-12-23'); // exclusive +1 day

    final parsed = GoogleCalendarApiClient.parseGoogleEvent(
      item: {
        'id': 'gev_100',
        'status': 'confirmed',
        'summary': '가족 제주 여행 (수정)',
        'location': '서귀포',
        'start': {'date': '2026-12-20'},
        'end': {'date': '2026-12-23'},
        'updated': DateTime.fromMillisecondsSinceEpoch(2000).toUtc().toIso8601String(),
        'extendedProperties': {
          'private': {'sharecalId': 'ev_shared_1'},
        },
      },
      localCalendarId: 'cal_shared_family',
      fallbackCategoryId: 'cat_family',
    );
    expect(parsed, isNotNull);
    expect(parsed!.googleEventId, 'gev_100');
    expect(parsed.isAllDay, true);
    expect(parsed.endDateOnly, DateTime(2026, 12, 22)); // inclusive 복원

    // 2) 원격 최신 수정본 LWW 병합 + 로컬 전용 필드(isMustKeep 등) 보존
    final localMustKeep = allDay.copyWith(isMustKeep: true, googleEventId: 'gev_100');
    final merged = GoogleCalendarApiClient.mergeSharedCalendarEvents(
      localEvents: [localMustKeep],
      remoteEvents: [parsed],
    );
    expect(merged.length, 1);
    expect(merged.first.title, '가족 제주 여행 (수정)');
    expect(merged.first.locationName, '서귀포');
    expect(merged.first.isMustKeep, true); // 로컬 전용 강조 보존

    // 3) 원격 삭제(status: cancelled) -> isDeleted: true 반영
    final remoteDeleted = GoogleCalendarApiClient.parseGoogleEvent(
      item: {
        'id': 'gev_100',
        'status': 'cancelled',
        'updated': DateTime.fromMillisecondsSinceEpoch(3000).toUtc().toIso8601String(),
      },
      localCalendarId: 'cal_shared_family',
      fallbackCategoryId: 'cat_family',
    )!;
    final afterDel = GoogleCalendarApiClient.mergeSharedCalendarEvents(
      localEvents: merged,
      remoteEvents: [remoteDeleted],
    );
    expect(afterDel.first.isDeleted, true);
  });

  test('MET Norway weather parser aggregates daily min/max/current temp, humidity, and rain/snow + default OFF settings', () {
    const defaultSettings = WeatherDisplaySettings();
    expect(defaultSettings.enabled, false);
    expect(defaultSettings.cityId, 'seoul');
    expect(WeatherDisplaySettings.fromJson(defaultSettings.toJson()).enabled, false);

    final refNow = DateTime(2026, 12, 20, 12, 0);
    final mockJson = <String, dynamic>{
      'properties': {
        'timeseries': [
          {
            'time': DateTime(2026, 12, 20, 9, 0).toUtc().toIso8601String(),
            'data': {
              'instant': {'details': {'air_temperature': -1.0, 'relative_humidity': 55.0}},
              'next_1_hours': {
                'summary': {'symbol_code': 'clearsky_day'},
                'details': {'precipitation_amount': 0.0},
              },
            },
          },
          {
            'time': DateTime(2026, 12, 20, 12, 0).toUtc().toIso8601String(),
            'data': {
              'instant': {'details': {'air_temperature': 4.0, 'relative_humidity': 48.0}},
              'next_1_hours': {
                'summary': {'symbol_code': 'partlycloudy_day'},
                'details': {'precipitation_amount': 0.0},
              },
            },
          },
          {
            'time': DateTime(2026, 12, 21, 12, 0).toUtc().toIso8601String(),
            'data': {
              'instant': {'details': {'air_temperature': 2.0, 'relative_humidity': 82.0}},
              'next_1_hours': {
                'summary': {'symbol_code': 'heavyrain'},
                'details': {'precipitation_amount': 4.5},
              },
            },
          },
          {
            'time': DateTime(2026, 12, 22, 12, 0).toUtc().toIso8601String(),
            'data': {
              'instant': {'details': {'air_temperature': -3.0, 'relative_humidity': 74.0}},
              'next_1_hours': {
                'summary': {'symbol_code': 'snow'},
                'details': {'precipitation_amount': 2.2},
              },
            },
          },
        ],
      },
    };

    final parsed = MetNorwayParser.parseLocationForecastJson(mockJson, referenceNow: refNow);
    expect(parsed.length, 3);

    final d0 = parsed['2026-12-20']!;
    expect(d0.minTempC, -1.0);
    expect(d0.maxTempC, 4.0);
    expect(d0.currentTempC, 4.0);
    expect(d0.humidityPct, 48);
    expect(d0.condition, WeatherCondition.partlyCloudy);

    final d1 = parsed['2026-12-21']!;
    expect(d1.condition, WeatherCondition.rain);
    expect(d1.precipitationMm, 4.5);
    expect(d1.isRainOrSnow, true);
    expect(d1.isSnow, false);

    final d2 = parsed['2026-12-22']!;
    expect(d2.condition, WeatherCondition.snow);
    expect(d2.isSnow, true);
    expect(d2.precipitationMm, 2.2);
  });

  test('100% free unlocked mode, all-features onboarding preset, and Tip Jar catalog work cleanly', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(appStateProvider.notifier);

    // 1) 모든 기능이 기본 무료·무제한 활성화되어 있는지 검증
    expect(container.read(appStateProvider).isPro, true);
    final beforeUsed = container.read(appStateProvider).aiMonthlyUsed;
    notifier.consumeAiUsage();
    expect(container.read(appStateProvider).aiMonthlyUsed, beforeUsed);

    // 2) 온보딩 '전체 기능 켜기(all)' 프리셋 적용 검증
    notifier.applyOnboardingLifestylePreset('all');
    final st = container.read(appStateProvider);
    expect(st.enableTimetableTab, true);
    expect(st.enableShiftTab, true);
    expect(st.enableAnniversaryTab, true);
    expect(st.enableTrackerTab, true);
    expect(st.enableSharedCalendarsTab, true);
    expect(st.enableShoppingList, true);
    expect(st.enableVisitCounter, true);

    // 3) Tip Jar $1/$2/$3/Custom 4종 카탈로그 및 GitHub Sponsors one-time URL 생성 검증
    expect(TipJarService.tiers.length, 4);
    expect(
      TipJarService.buildLaunchUrlForTier(
        TipJarService.tiers.first,
        baseUrlOverride: 'https://github.com/sponsors/jayjung1230-dot',
      ),
      'https://github.com/sponsors/jayjung1230-dot?frequency=one-time&amount=1',
    );
    expect(
      TipJarService.buildLaunchUrlForTier(
        TipJarService.tiers.last,
        baseUrlOverride: 'https://github.com/sponsors/jayjung1230-dot',
      ),
      'https://github.com/sponsors/jayjung1230-dot?frequency=one-time',
    );
    final res = await TipJarService.requestTipPurchase(TipJarService.tiers.first);
    expect(res.completed, true);
    expect(res.externalLaunchUrl?.contains('frequency=one-time'), true);
  });

  test('AppState.deduplicateVisibleEventsByLww resolves cross-source Google/EventKit overlaps by latest updatedAtMs', () {
    final start = DateTime(2026, 12, 25, 14, 0);
    final end = DateTime(2026, 12, 25, 15, 0);

    // 1) 서로 다른 달력(ek_ vs gshared_)에서 동일 일정이 겹칠 때 최종 수정시간(updatedAtMs)이 더 최신인 항목 선택
    final olderGoogle = CalendarEvent(
      id: 'gcal_ev_1',
      calendarId: 'gshared_100',
      categoryId: 'cat_work',
      title: '주간 팀 미팅',
      isAllDay: false,
      startAt: start,
      endAt: end,
      locationName: '구 회의실',
      updatedAtMs: 1000000,
    );
    final newerEventKit = CalendarEvent(
      id: 'ek_ev_1',
      calendarId: 'ek_mac_google',
      categoryId: 'cat_personal',
      title: '주간 팀 미팅',
      isAllDay: false,
      startAt: start,
      endAt: end,
      locationName: '새 회의실 (맥에서 수정)',
      updatedAtMs: 2000000,
    );
    final merged1 = AppState.deduplicateVisibleEventsByLww([olderGoogle, newerEventKit]);
    expect(merged1.length, 1);
    expect(merged1.first.id, 'ek_ev_1');
    expect(merged1.first.locationName, '새 회의실 (맥에서 수정)');

    // 2) 수정시간이 같으면(1초 이내) 메타데이터가 보존되는 비-EventKit 원본 우선
    final sameTimeGoogle = olderGoogle.copyWith(updatedAtMs: 2000500, stickerId: 'star');
    final merged2 = AppState.deduplicateVisibleEventsByLww([newerEventKit, sameTimeGoogle]);
    expect(merged2.length, 1);
    expect(merged2.first.id, 'gcal_ev_1');
    expect(merged2.first.stickerId, 'star');

    // 3) 동일 달력 내부의 의도적 중복 일정은 제거하지 않음
    final sameCalA = CalendarEvent(
      id: 'local_a',
      calendarId: 'gshared_100',
      categoryId: 'cat_work',
      title: '주간 팀 미팅',
      isAllDay: false,
      startAt: start,
      endAt: end,
      updatedAtMs: 1000000,
    );
    final sameCalB = CalendarEvent(
      id: 'local_b',
      calendarId: 'gshared_100',
      categoryId: 'cat_work',
      title: '주간 팀 미팅',
      isAllDay: false,
      startAt: start,
      endAt: end,
      updatedAtMs: 1000000,
    );
    final merged3 = AppState.deduplicateVisibleEventsByLww([sameCalA, sameCalB]);
    expect(merged3.length, 2);
  });

  test('AppUpdateService compares semantic/build versions and picks platform-matched GitHub Release assets', () {
    expect(AppUpdateService.isNewerVersion('v1.0.1', '1.0.0'), true);
    expect(AppUpdateService.isNewerVersion('1.10.0', '1.2.0'), true);
    expect(AppUpdateService.isNewerVersion('v1.0.0', '1.0.0'), false);
    expect(AppUpdateService.isNewerVersion('v0.9.9', '1.0.0'), false);
    expect(AppUpdateService.isNewerVersion('v1.0.0+55', '1.0.0', currentBuild: 54), true);
    expect(AppUpdateService.isNewerVersion('v1.0.0+54', '1.0.0', currentBuild: 54), false);

    final mockAssets = [
      {'name': 'ShareCal-Full-Android-universal.apk', 'browser_download_url': 'https://example.com/universal.apk'},
      {'name': 'ShareCal-Full-Android-arm64.apk', 'browser_download_url': 'https://example.com/arm64.apk'},
      {'name': 'ShareCal-macOS.dmg', 'browser_download_url': 'https://example.com/mac.dmg'},
      {'name': 'ShareCal-Windows.exe', 'browser_download_url': 'https://example.com/win.exe'},
    ];
    expect(
      AppUpdateService.selectPlatformAssetUrl(
        assets: mockAssets,
        platform: TargetPlatform.android,
        fallbackHtmlUrl: 'https://example.com/release',
      ),
      'https://example.com/arm64.apk',
    );
    expect(
      AppUpdateService.selectPlatformAssetUrl(
        assets: mockAssets,
        platform: TargetPlatform.macOS,
        fallbackHtmlUrl: 'https://example.com/release',
      ),
      'https://example.com/mac.dmg',
    );
    expect(
      AppUpdateService.selectPlatformAssetUrl(
        assets: mockAssets,
        platform: TargetPlatform.windows,
        fallbackHtmlUrl: 'https://example.com/release',
      ),
      'https://example.com/win.exe',
    );
    expect(
      AppUpdateService.selectPlatformAssetUrl(
        assets: const [],
        platform: TargetPlatform.iOS,
        fallbackHtmlUrl: 'https://example.com/release',
      ),
      'https://example.com/release',
    );
  });

  test('FeedbackService builds privacy-safe formatted feedback and GitHub Issue URLs', () {
    final body = FeedbackService.buildFormattedBody(
      category: FeedbackCategory.featureRequest,
      message: '주간 달력에 메모도 같이 표시되면 좋겠어요.',
      isKo: true,
      platformOverride: TargetPlatform.macOS,
    );
    expect(body.contains('기능 제안'), true);
    expect(body.contains('주간 달력에 메모도 같이 표시되면 좋겠어요.'), true);
    expect(body.contains('macOS'), true);
    expect(body.contains('ShareCal v1.0.0'), true);

    final uri = FeedbackService.buildGithubIssueUri(
      category: FeedbackCategory.bugReport,
      title: '시간표 저장 오류',
      message: '저장 버튼을 눌러도 반영되지 않아요.',
      isKo: true,
      platformOverride: TargetPlatform.android,
    );
    expect(uri.host, 'github.com');
    expect(uri.path, '/jayjung1230-dot/ShareCal/issues/new');
    expect(uri.queryParameters['labels'], 'bug');
    expect(uri.queryParameters['title'], '[버그 제보] 시간표 저장 오류');
    expect(uri.queryParameters['body']?.contains('Android'), true);
  });
}
