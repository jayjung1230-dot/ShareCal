import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/calendar_engine/ics_and_backup_service.dart';
import '../../domain/calendar_engine/reminder_scheduler.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/calendar_engine/smart_suggestion_engine.dart';
import '../../domain/models/calendar_models.dart';
import '../../domain/models/project_tracker_models.dart';
import '../../domain/models/shopping_models.dart';
import '../../domain/models/shift_models.dart';
import '../../domain/models/timetable_models.dart';
import '../../domain/models/visit_counter_models.dart';
import '../../domain/models/weather_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';
import '../google_cloud/google_calendar_api_client.dart';
import '../google_cloud/google_lww_client.dart';
import '../google_cloud/google_oauth_service.dart';
import '../google_cloud/google_tasks_api_client.dart';
import '../weather/met_norway_client.dart';
import 'app_state.dart';
import 'app_state_persistence.dart';
import 'sample_data_factory.dart';

export 'app_state.dart';

part 'app_state_controller_sync.dart';
part 'app_state_controller_timetable.dart';
part 'app_state_controller_tracker.dart';
part 'app_state_controller_lifestyle.dart';
part 'app_state_controller_shift.dart';
part 'app_state_controller_weather.dart';
part 'app_state_controller_shared.dart';

class _NativeReminderGateway implements ReminderNotificationGateway {
  const _NativeReminderGateway();

  @override
  Future<bool> schedule({
    required String id,
    required String title,
    required String body,
    required double delaySeconds,
  }) {
    return NativePlatformBridge.scheduleLocalNotification(
      id: id,
      title: title,
      body: body,
      delaySeconds: delaySeconds,
    );
  }

  @override
  Future<bool> cancelByPrefix(String prefix) {
    return NativePlatformBridge.cancelNotificationsByPrefix(prefix);
  }
}

abstract class _AppStateBase extends StateNotifier<AppState> {
  static const _storageKey = 'smartcal_universal_v2_state';
  static const _secureOAuthKey = 'google_oauth_tokens';
  static const _secureGeminiKey = 'gemini_api_key';
  static const _secureNeisKey = 'neis_api_key';
  final _uuid = const Uuid();
  bool _isSyncing = false;
  DateTime? _lastSyncCompletedAt;

  _AppStateBase(super.state);

  Future<void> _saveToDisk({bool skipAutoSync = false});
  List<UndoRecord> _pushUndo(String summary);
}

class AppStateNotifier extends _AppStateBase
    with
        _AppStateSyncMixin,
        _AppStateTimetableMixin,
        _AppStateTrackerMixin,
        _AppStateLifestyleMixin,
        _AppStateShiftMixin,
        _AppStateWeatherMixin,
        _AppStateSharedCalendarsMixin {
  Timer? _autoSyncTimer;

  AppStateNotifier() : super(_buildCleanInitialState()) {
    ReminderScheduler.gateway = const _NativeReminderGateway();
    _initialize();
  }

  @override
  void dispose() {
    _autoSyncTimer?.cancel();
    super.dispose();
  }

  void _scheduleAutoGoogleSync() {
    if (!mounted || _isSyncing || state.googleOAuthTokens == null) return;
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted || _isSyncing || state.googleOAuthTokens == null) return;
      syncDeviceAndGoogleCalendars();
    });
  }

  /// 앱 포그라운드 복귀 시(최소 30초 간격) 백그라운드 자동 동기화
  void syncOnAppResume() {
    if (!mounted || _isSyncing || state.googleOAuthTokens == null) return;
    final last = _lastSyncCompletedAt;
    if (last != null && DateTime.now().difference(last).inSeconds < 30) return;
    syncDeviceAndGoogleCalendars();
  }

  Future<void> _initialize() async {
    await _loadFromDisk();
    if (!mounted) return;
    rolloverOverdueTodos();
    await syncDeviceAndGoogleCalendars();
  }

  /// 스토어 심사 기준 준수: 최초 실행 시 가짜 더미 일정 없이 깨끗한 기본 달력·카테고리·기본 도장으로 시작
  static AppState _buildCleanInitialState() {
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final y = now.year;
    final m = now.month;

    final calendars = [
      AppCalendar(
        id: 'cal_google_primary',
        name: '내 기본 달력',
        sourceType: CalendarSourceType.googlePrimary,
        colorValue: AppColors.primary.toARGB32(),
        updatedAtMs: nowMs,
      ),
      AppCalendar(
        id: 'cal_shared_family',
        name: '가족 · 커플 공동 달력',
        sourceType: CalendarSourceType.googleShared,
        colorValue: AppColors.coral.toARGB32(),
        updatedAtMs: nowMs,
      ),
      AppCalendar(
        id: 'cal_shared_team',
        name: '팀 · 프로젝트 공동 달력',
        sourceType: CalendarSourceType.googleShared,
        colorValue: AppColors.emerald.toARGB32(),
        updatedAtMs: nowMs,
      ),
    ];

    final categories = [
      CalendarCategory(id: 'cat_work', name: '업무', colorValue: AppColors.primary.toARGB32(), googleColorId: 9, updatedAtMs: nowMs),
      CalendarCategory(id: 'cat_family', name: '가족', colorValue: AppColors.coral.toARGB32(), googleColorId: 11, updatedAtMs: nowMs),
      CalendarCategory(id: 'cat_travel', name: '여행', colorValue: AppColors.sky.toARGB32(), googleColorId: 7, updatedAtMs: nowMs),
      CalendarCategory(id: 'cat_finance', name: '금융/결제', colorValue: AppColors.amber.toARGB32(), googleColorId: 5, updatedAtMs: nowMs),
      CalendarCategory(id: 'cat_health', name: '건강/병원', colorValue: AppColors.emerald.toARGB32(), googleColorId: 2, updatedAtMs: nowMs),
      CalendarCategory(id: 'cat_personal', name: '약속/개인', colorValue: AppColors.violet.toARGB32(), googleColorId: 3, updatedAtMs: nowMs),
    ];

    final templates = [
      const EventTemplate(id: 'tpl_night', name: '야간근무', categoryId: 'cat_work', startHour: 22, defaultDurationMinutes: 480),
      const EventTemplate(id: 'tpl_gym', name: '운동 루틴', categoryId: 'cat_health', startHour: 19, defaultDurationMinutes: 60),
      const EventTemplate(id: 'tpl_pickup', name: '아이 학원픽업', categoryId: 'cat_family', startHour: 17, defaultDurationMinutes: 40),
      const EventTemplate(id: 'tpl_rent', name: '월세 이체(할일)', isTodo: true, categoryId: 'cat_finance'),
    ];

    return AppState(
      onboardingDone: false,
      isGoogleLinked: false,
      isPro: true,
      aiMonthlyUsed: 0,
      aiAdBonus: 0,
      themeMode: ThemeMode.system,
      fontScale: 1.0,
      morningBriefingTime: '08:00',
      viewMode: CalendarViewMode.month,
      focusedMonth: DateTime(y, m, 1),
      selectedDate: DateTime(y, m, now.day),
      calendars: calendars,
      categories: categories,
      events: const [],
      todos: const [],
      templates: templates,
      scheduledShares: const [],
      undoHistory: const [],
    );
  }

  /// 사용자가 원할 때 설정 또는 온보딩에서 예시 일정을 불러와 체험하는 기능
  void loadSampleDemoData() {
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final y = now.year;
    final m = now.month;
    final history = _pushUndo('예시 일정 불러오기');

    final sampleEvents = [
      CalendarEvent(
        id: 'ev_trip_demo',
        calendarId: 'cal_shared_family',
        categoryId: 'cat_travel',
        title: '제주도 가족 여행 (3박 4일)',
        isAllDay: true,
        startAt: DateTime(y, m, 2),
        endAt: DateTime(y, m, 5),
        locationName: '제주국제공항',
        description: '연속 연결선 표시 예시 일정',
        showDday: true,
        isMustKeep: true,
        stickerId: 'plane',
        emphasisColorValue: 0xFFB91C1C,
        updatedAtMs: nowMs,
      ),
      CalendarEvent(
        id: 'ev_meeting_demo',
        calendarId: 'cal_shared_team',
        categoryId: 'cat_work',
        title: '성수동 오프라인 미팅',
        isAllDay: false,
        startAt: DateTime(y, m, now.day, 14, 0),
        endAt: DateTime(y, m, now.day, 15, 30),
        locationName: '서울 성동구 성수이로 82 (카페 어니언 성수)',
        description: '주소 클릭 시 4대 지도 연동 테스트 가능',
        showDday: true,
        isMustKeep: true,
        stickerId: 'star',
        emphasisColorValue: 0xFFB91C1C,
        reminderMinutes: const [1440, 60, 10],
        updatedAtMs: nowMs,
      ),
      // 온디바이스 반복 패턴 자동 감지 체험용 과거 2회 기록
      CalendarEvent(
        id: 'ev_pilates_hist_1',
        calendarId: 'cal_google_primary',
        categoryId: 'cat_health',
        title: '저녁 필라테스 클래스',
        isAllDay: false,
        startAt: DateTime(now.year, now.month, now.day, 19, 30).subtract(const Duration(days: 13)),
        endAt: DateTime(now.year, now.month, now.day, 20, 30).subtract(const Duration(days: 13)),
        locationName: '리포머 스튜디오',
        updatedAtMs: nowMs,
      ),
      CalendarEvent(
        id: 'ev_pilates_hist_2',
        calendarId: 'cal_google_primary',
        categoryId: 'cat_health',
        title: '저녁 필라테스 클래스',
        isAllDay: false,
        startAt: DateTime(now.year, now.month, now.day, 19, 30).subtract(const Duration(days: 6)),
        endAt: DateTime(now.year, now.month, now.day, 20, 30).subtract(const Duration(days: 6)),
        locationName: '리포머 스튜디오',
        updatedAtMs: nowMs,
      ),
    ];

    final sampleTodos = [
      TodoItem(
        id: 'td_tax_demo',
        calendarId: 'cal_google_primary',
        categoryId: 'cat_finance',
        title: '세금계산서 발행 마감',
        dueDate: DateTime(y, m, now.day),
        dueTime: '17:00',
        reminders: const ['하루 전 09:00', '1시간 전'],
        updatedAtMs: nowMs,
      ),
    ];

    final mergedEvents = GoogleLwwCloudClient.mergeByLastWriteWins<CalendarEvent>(
      localList: state.events,
      remoteList: sampleEvents,
      getId: (e) => e.id,
      getUpdatedAtMs: (e) => e.updatedAtMs,
    );
    final mergedTodos = GoogleLwwCloudClient.mergeByLastWriteWins<TodoItem>(
      localList: state.todos,
      remoteList: sampleTodos,
      getId: (t) => t.id,
      getUpdatedAtMs: (t) => t.updatedAtMs,
    );

    state = state.copyWith(
      events: mergedEvents,
      todos: mergedTodos,
      undoHistory: history,
      lastUndoBannerMessage: '예시 일정이 추가됨',
    );
    _saveToDisk();
  }

  /// 스토어 심사 필수: 모든 로컬 데이터 초기화 및 계정 연동 해제 (대기 중인 모든 로컬 알림 및 Keychain 토큰도 즉시 회수)
  Future<void> resetAllLocalData() async {
    await NativePlatformBridge.cancelAllNotifications();
    await NativePlatformBridge.deleteSecureValue(_AppStateBase._secureOAuthKey);
    await NativePlatformBridge.deleteSecureValue(_AppStateBase._secureGeminiKey);
    await NativePlatformBridge.deleteSecureValue(_AppStateBase._secureNeisKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_AppStateBase._storageKey);
    state = _buildCleanInitialState();
  }

  Future<void> _loadFromDisk() async {
    try {
      GoogleOAuthTokens? savedTokens;
      final secureRaw = await NativePlatformBridge.readSecureValue(_AppStateBase._secureOAuthKey);
      final savedGeminiKey = await NativePlatformBridge.readSecureValue(_AppStateBase._secureGeminiKey);
      if (!mounted) return;
      if (secureRaw != null && secureRaw.isNotEmpty) {
        try {
          savedTokens = GoogleOAuthTokens.fromJson(jsonDecode(secureRaw) as Map<String, dynamic>);
        } catch (_) {}
      }
      final loaded = await AppStatePersistence.load(
        storageKey: _AppStateBase._storageKey,
        fallbackState: state,
        savedTokens: savedTokens,
      );
      if (!mounted) return;
      if (loaded != null) {
        final trimmedGemini = savedGeminiKey?.trim();
        state = (trimmedGemini != null && trimmedGemini.isNotEmpty)
            ? loaded.copyWith(geminiApiKey: trimmedGemini)
            : loaded;
        if (loaded.weatherSettings.enabled) {
          unawaited(refreshWeatherForecast());
        }
      } else if (savedGeminiKey != null && savedGeminiKey.trim().isNotEmpty) {
        state = state.copyWith(geminiApiKey: savedGeminiKey.trim());
      }
    } catch (_) {}
  }

  @override
  Future<void> _saveToDisk({bool skipAutoSync = false}) async {
    if (!mounted) return;
    final snapshot = state;
    await AppStatePersistence.save(storageKey: _AppStateBase._storageKey, state: snapshot);
    if (!mounted) return;
    _pushHomeWidgetSnapshot();
    if (state.enableMorningBriefing) {
      scheduleMorningBriefingNotification();
    }
    if (!skipAutoSync) {
      _scheduleAutoGoogleSync();
    }
  }

  /// 사회 초년생용 고정 지출 · 구독 리마인더(매월 반복 할 일) 1탭 추가
  void addFixedExpensePreset({
    required String title,
    required int amountWon,
    required int dayOfMonth,
  }) {
    final now = DateTime.now();
    final safeDay = dayOfMonth.clamp(1, 28);
    var due = DateTime(now.year, now.month, safeDay);
    if (due.isBefore(DateTime(now.year, now.month, now.day))) {
      due = DateTime(now.year, now.month + 1, safeDay);
    }
    final fallbackCalId = state.calendars.isNotEmpty ? state.calendars.first.id : 'cal_google_primary';
    final financeCatId = state.categories.any((c) => c.id == 'cat_finance')
        ? 'cat_finance'
        : (state.categories.isNotEmpty ? state.categories.first.id : 'cat_finance');
    saveTodo(
      TodoItem(
        id: _uuid.v4(),
        calendarId: fallbackCalId,
        categoryId: financeCatId,
        title: title.trim(),
        memo: '매월 $safeDay일 고정 지출 · 구독 리마인더',
        dueDate: due,
        autoRollover: true,
        repeatRule: 'MONTHLY',
        amountWon: amountWon,
        reminders: const ['하루 전 09:00', '당일 09:00'],
        updatedAtMs: now.millisecondsSinceEpoch,
      ),
    );
  }

  @override
  List<UndoRecord> _pushUndo(String summary) {
    final rec = UndoRecord(
      id: _uuid.v4(),
      summary: summary,
      snapshotJson: UndoRecord.encodeStateSnapshot(
        events: state.events,
        todos: state.todos,
      ),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    return [rec, ...state.undoHistory].take(30).toList();
  }

  void completeOnboarding({required bool linkGoogle, String? email}) {
    state = state.copyWith(
      onboardingDone: true,
      isGoogleLinked: linkGoogle,
      googleEmail: linkGoogle ? email : null,
    );
    _saveToDisk();
    syncDeviceAndGoogleCalendars(googleEmail: email);
  }

  void setViewMode(CalendarViewMode mode) {
    state = state.copyWith(viewMode: mode);
  }

  void selectDate(DateTime date) {
    state = state.copyWith(
      selectedDate: DateTime(date.year, date.month, date.day),
      focusedMonth: DateTime(date.year, date.month, 1),
    );
  }

  void changeMonth(int delta) {
    final next = DateTime(state.focusedMonth.year, state.focusedMonth.month + delta, 1);
    state = state.copyWith(focusedMonth: next);
  }

  void setCategoryFilter(String? categoryId) {
    if (categoryId == null) {
      state = state.copyWith(clearCategoryFilter: true);
    } else {
      state = state.copyWith(activeCategoryFilterId: categoryId);
    }
  }

  void toggleShowOnlyMustKeep() {
    state = state.copyWith(showOnlyMustKeep: !state.showOnlyMustKeep);
  }

  void startPendingMove({required String id, required String title, required bool isTodo}) {
    state = state.copyWith(
      pendingMoveItem: PendingMoveItem(id: id, title: title, isTodo: isTodo),
    );
  }

  void cancelPendingMove() {
    state = state.copyWith(clearPendingMove: true);
  }

  /// 날짜 탭 이동 모드에서 사용자가 선택한 날짜로 즉시 이동하고 모드 종료
  void completePendingMoveOnDate(DateTime targetDate) {
    final pending = state.pendingMoveItem;
    if (pending == null) return;
    state = state.copyWith(clearPendingMove: true);
    if (pending.isTodo) {
      moveTodoToDate(pending.id, targetDate);
    } else {
      moveEventToDate(pending.id, targetDate);
    }
  }

  /// 일정 복사 (앱 클립보드에 보관하여 원하는 여러 날짜에 연속 붙여넣기 가능)
  void copyEventToClipboard(String eventId) {
    final ev = state.events.where((e) => e.id == eventId && !e.isDeleted).firstOrNull;
    if (ev == null) return;
    state = state.copyWith(
      copiedItem: CopiedCalendarItem.event(ev),
      clearPendingMove: true,
    );
  }

  /// 할 일 복사 (앱 클립보드에 보관하여 원하는 여러 날짜에 연속 붙여넣기 가능)
  void copyTodoToClipboard(String todoId) {
    final td = state.todos.where((t) => t.id == todoId && !t.isDeleted).firstOrNull;
    if (td == null) return;
    state = state.copyWith(
      copiedItem: CopiedCalendarItem.todo(td),
      clearPendingMove: true,
    );
  }

  void clearCopiedItem() {
    state = state.copyWith(clearCopiedItem: true);
  }

  /// 복사해 둔 일정 또는 할 일을 지정된 날짜에 붙여넣기 (기존 시간·기간·장소·스티커·필수 강조 유지, 연속 붙여넣기 가능)
  /// 새로 생성된 일정 ID 반환 (할 일인 경우 null)
  String? pasteCopiedItemToDate(DateTime targetDate) {
    final copied = state.copiedItem;
    if (copied == null) return null;
    final targetOnly = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    if (copied.event != null) {
      final ev = copied.event!;
      final diff = targetOnly.difference(ev.startDateOnly);
      final newId = _uuid.v4();
      final pasted = CalendarEvent(
        id: newId,
        calendarId: ev.calendarId,
        categoryId: ev.categoryId,
        title: ev.title,
        isAllDay: ev.isAllDay,
        startAt: ev.startAt.add(diff),
        endAt: ev.endAt.add(diff),
        timezone: ev.timezone,
        rrule: null, // 붙여넣은 단일 회차는 의도치 않은 무한 반복 중복 방지
        isLunar: false,
        locationName: ev.locationName,
        description: ev.description,
        conferenceUrl: ev.conferenceUrl,
        attendees: [...ev.attendees],
        reminderMinutes: [...ev.reminderMinutes],
        attachments: [...ev.attachments],
        visibility: ev.visibility,
        transparency: ev.transparency,
        showDday: ev.showDday,
        isMustKeep: ev.isMustKeep,
        stickerId: ev.stickerId,
        emphasisColorValue: ev.emphasisColorValue,
        updatedAtMs: nowMs,
      );
      saveEvent(pasted);
      return newId;
    }

    if (copied.todo != null) {
      final td = copied.todo!;
      final pastedTodo = TodoItem(
        id: _uuid.v4(),
        calendarId: td.calendarId,
        categoryId: td.categoryId,
        title: td.title,
        memo: td.memo,
        dueDate: targetOnly,
        dueTime: td.dueTime,
        autoRollover: td.autoRollover,
        reminders: [...td.reminders],
        isMustKeep: td.isMustKeep,
        stickerId: td.stickerId,
        emphasisColorValue: td.emphasisColorValue,
        isCompleted: false,
        updatedAtMs: nowMs,
      );
      saveTodo(pastedTodo);
    }
    return null;
  }

  void toggleCalendarVisibility(String calendarId) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.calendars.map((c) {
      if (c.id != calendarId) return c;
      return c.copyWith(isVisible: !c.isVisible, isAutoDeduplicated: false, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(calendars: next);
    _saveToDisk();
  }

  void saveEvent(CalendarEvent event) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final exists = state.events.any((e) => e.id == event.id);
    final history = _pushUndo(exists ? "'${event.title}' 일정 수정됨" : "'${event.title}' 일정 추가됨");
    final updated = event.copyWith(updatedAtMs: nowMs);
    final nextEvents = exists
        ? state.events.map((e) => e.id == event.id ? updated : e).toList()
        : [...state.events, updated];
    state = state.copyWith(
      events: nextEvents,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();

    // 기기 기본 달력에 새 일정을 만들 때만 실제 EventKit/CalendarContract에 직접 저장 후 OS 원본으로 교체(편집 시 중복 생성 방지)
    if (event.calendarId.startsWith('ek_') && !exists && !updated.id.startsWith('ek_ev_')) {
      Future<void>(() async {
        final savedToDevice = await NativePlatformBridge.createDeviceEvent(updated);
        if (!mounted || !savedToDevice) return;
        state = state.copyWith(
          events: state.events.where((e) => e.id != updated.id).toList(),
        );
        _saveToDisk(skipAutoSync: true);
        await syncDeviceAndGoogleCalendars();
      });
    }
    // Google 공동 달력 선택 시 즉시 Google Calendar v3 API로 Push (초대된 가족에게 실시간 반영)
    _pushSharedEventToGoogleIfLinked(updated);
    ReminderScheduler.syncEventReminders(updated);
  }

  void _pushSharedEventToGoogleIfLinked(CalendarEvent event) {
    final token = state.googleAccessToken;
    if (token == null || token.trim().isEmpty) return;
    final cal = state.calendars.where((c) => c.id == event.calendarId).firstOrNull;
    final gCalId = cal?.googleCalendarId;
    if (cal == null ||
        cal.sourceType != CalendarSourceType.googleShared ||
        gCalId == null ||
        gCalId.isEmpty) {
      return;
    }
    Future<void>(() async {
      if (event.isDeleted) {
        if (event.googleEventId != null && event.googleEventId!.isNotEmpty) {
          await GoogleCalendarApiClient.deleteEvent(
            accessToken: token,
            googleCalendarId: gCalId,
            googleEventId: event.googleEventId!,
          );
        }
        return;
      }
      final remoteId = await GoogleCalendarApiClient.upsertEvent(
        accessToken: token,
        googleCalendarId: gCalId,
        event: event,
      );
      if (remoteId != null &&
          remoteId.isNotEmpty &&
          remoteId != event.googleEventId &&
          mounted) {
        final nextEvents = state.events
            .map((e) => e.id == event.id ? e.copyWith(googleEventId: remoteId) : e)
            .toList();
        state = state.copyWith(events: nextEvents);
        _saveToDisk(skipAutoSync: true);
      }
    });
  }

  void moveEventToDate(String eventId, DateTime targetDate) {
    final idx = state.events.indexWhere((e) => e.id == eventId);
    if (idx == -1) return;
    final ev = state.events[idx];
    final diff = DateTime(targetDate.year, targetDate.month, targetDate.day)
        .difference(ev.startDateOnly);
    if (diff.inDays == 0) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo("'${ev.title}' 일정이 ${targetDate.month}/${targetDate.day}로 이동됨");
    final moved = ev.copyWith(
      startAt: ev.startAt.add(diff),
      endAt: ev.endAt.add(diff),
      updatedAtMs: nowMs,
    );
    final next = [...state.events];
    next[idx] = moved;
    state = state.copyWith(
      events: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    _pushSharedEventToGoogleIfLinked(moved);
    ReminderScheduler.syncEventReminders(moved);
  }

  void moveTodoToDate(String todoId, DateTime targetDate) {
    final idx = state.todos.indexWhere((t) => t.id == todoId);
    if (idx == -1) return;
    final td = state.todos[idx];
    final targetOnly = DateTime(targetDate.year, targetDate.month, targetDate.day);
    if (td.dueDateOnly == targetOnly) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo("'${td.title}' 할 일이 ${targetOnly.month}/${targetOnly.day}로 이동됨");
    final moved = td.copyWith(dueDate: targetOnly, updatedAtMs: nowMs);
    final next = [...state.todos];
    next[idx] = moved;
    state = state.copyWith(
      todos: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    ReminderScheduler.syncTodoReminders(moved);
  }

  void toggleEventMustKeep(String eventId) {
    final idx = state.events.indexWhere((e) => e.id == eventId);
    if (idx == -1) return;
    final ev = state.events[idx];
    final nextMustKeep = !ev.isMustKeep;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo(
      nextMustKeep ? "'${ev.title}' 필수 일정으로 강조됨" : "'${ev.title}' 필수 일정 강조 해제됨",
    );
    final nextReminders = nextMustKeep
        ? {...ev.reminderMinutes, ...(ev.isAllDay ? const [1440, 0] : const [1440, 60, 10])}.toList()
        : ev.reminderMinutes;
    final updated = ev.copyWith(
      isMustKeep: nextMustKeep,
      stickerId: nextMustKeep ? (ev.stickerId ?? 'star') : ev.stickerId,
      emphasisColorValue: nextMustKeep ? (ev.emphasisColorValue ?? 0xFFB91C1C) : null,
      clearEmphasisColor: !nextMustKeep,
      reminderMinutes: nextReminders,
      updatedAtMs: nowMs,
    );
    final next = [...state.events];
    next[idx] = updated;
    state = state.copyWith(
      events: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    ReminderScheduler.syncEventReminders(updated);
  }

  void toggleTodoMustKeep(String todoId) {
    final idx = state.todos.indexWhere((t) => t.id == todoId);
    if (idx == -1) return;
    final td = state.todos[idx];
    final nextMustKeep = !td.isMustKeep;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo(
      nextMustKeep ? "'${td.title}' 필수 할 일로 강조됨" : "'${td.title}' 필수 강조 해제됨",
    );
    final nextReminders = nextMustKeep
        ? {...td.reminders, '하루 전 09:00', '1시간 전'}.toList()
        : td.reminders;
    final updated = td.copyWith(
      isMustKeep: nextMustKeep,
      stickerId: nextMustKeep ? (td.stickerId ?? 'star') : td.stickerId,
      emphasisColorValue: nextMustKeep ? (td.emphasisColorValue ?? 0xFFB91C1C) : null,
      clearEmphasisColor: !nextMustKeep,
      reminders: nextReminders,
      updatedAtMs: nowMs,
    );
    final next = [...state.todos];
    next[idx] = updated;
    state = state.copyWith(
      todos: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    ReminderScheduler.syncTodoReminders(updated);
  }

  void setEventSticker(String eventId, String? stickerId) {
    final idx = state.events.indexWhere((e) => e.id == eventId);
    if (idx == -1) return;
    final ev = state.events[idx];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo(
      stickerId == null ? "'${ev.title}' 스티커 해제됨" : "'${ev.title}' 스티커 변경됨",
    );
    final updated = ev.copyWith(
      stickerId: stickerId,
      clearSticker: stickerId == null,
      updatedAtMs: nowMs,
    );
    final next = [...state.events];
    next[idx] = updated;
    state = state.copyWith(
      events: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
  }

  void setTodoSticker(String todoId, String? stickerId) {
    final idx = state.todos.indexWhere((t) => t.id == todoId);
    if (idx == -1) return;
    final td = state.todos[idx];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo(
      stickerId == null ? "'${td.title}' 스티커 해제됨" : "'${td.title}' 스티커 변경됨",
    );
    final updated = td.copyWith(
      stickerId: stickerId,
      clearSticker: stickerId == null,
      updatedAtMs: nowMs,
    );
    final next = [...state.todos];
    next[idx] = updated;
    state = state.copyWith(
      todos: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
  }

  void changeEventCategory(String eventId, String categoryId) {
    final idx = state.events.indexWhere((e) => e.id == eventId);
    if (idx == -1) return;
    final ev = state.events[idx];
    if (ev.categoryId == categoryId) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo("'${ev.title}' 카테고리 변경됨");
    final next = [...state.events];
    next[idx] = ev.copyWith(categoryId: categoryId, updatedAtMs: nowMs);
    state = state.copyWith(
      events: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
  }

  void changeTodoCategory(String todoId, String categoryId) {
    final idx = state.todos.indexWhere((t) => t.id == todoId);
    if (idx == -1) return;
    final td = state.todos[idx];
    if (td.categoryId == categoryId) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo("'${td.title}' 카테고리 변경됨");
    final next = [...state.todos];
    next[idx] = td.copyWith(categoryId: categoryId, updatedAtMs: nowMs);
    state = state.copyWith(
      todos: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
  }

  void toggleEventDday(String eventId) {
    final idx = state.events.indexWhere((e) => e.id == eventId);
    if (idx == -1) return;
    final ev = state.events[idx];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final nextShow = !ev.showDday;
    final history = _pushUndo(nextShow ? "'${ev.title}' D-Day 배지 켜짐" : "'${ev.title}' D-Day 배지 꺼짐");
    final next = [...state.events];
    next[idx] = ev.copyWith(showDday: nextShow, updatedAtMs: nowMs);
    state = state.copyWith(
      events: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
  }

  void duplicateEvent(String eventId) {
    final idx = state.events.indexWhere((e) => e.id == eventId);
    if (idx == -1) return;
    final ev = state.events[idx];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final copied = CalendarEvent(
      id: _uuid.v4(),
      calendarId: ev.calendarId,
      categoryId: ev.categoryId,
      title: '${ev.title} (복사)',
      isAllDay: ev.isAllDay,
      startAt: ev.startAt,
      endAt: ev.endAt,
      timezone: ev.timezone,
      rrule: ev.rrule,
      isLunar: ev.isLunar,
      lunarLabel: ev.lunarLabel,
      locationName: ev.locationName,
      description: ev.description,
      conferenceUrl: ev.conferenceUrl,
      attendees: [...ev.attendees],
      reminderMinutes: [...ev.reminderMinutes],
      attachments: [...ev.attachments],
      visibility: ev.visibility,
      transparency: ev.transparency,
      showDday: ev.showDday,
      isMustKeep: ev.isMustKeep,
      stickerId: ev.stickerId,
      emphasisColorValue: ev.emphasisColorValue,
      updatedAtMs: nowMs,
    );
    saveEvent(copied);
  }

  void duplicateTodo(String todoId) {
    final idx = state.todos.indexWhere((t) => t.id == todoId);
    if (idx == -1) return;
    final td = state.todos[idx];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final copied = TodoItem(
      id: _uuid.v4(),
      calendarId: td.calendarId,
      categoryId: td.categoryId,
      title: '${td.title} (복사)',
      memo: td.memo,
      dueDate: td.dueDate,
      dueTime: td.dueTime,
      autoRollover: td.autoRollover,
      reminders: [...td.reminders],
      isMustKeep: td.isMustKeep,
      stickerId: td.stickerId,
      emphasisColorValue: td.emphasisColorValue,
      isCompleted: false,
      updatedAtMs: nowMs,
    );
    saveTodo(copied);
  }

  void toggleEventCancelled(String eventId) {
    final idx = state.events.indexWhere((e) => e.id == eventId);
    if (idx == -1) return;
    final ev = state.events[idx];
    final nextCancelled = !ev.isCancelled;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo(
      nextCancelled ? "'${ev.title}' 일정 취소 표시됨" : "'${ev.title}' 일정 취소 해제됨",
    );
    final updated = ev.copyWith(isCancelled: nextCancelled, updatedAtMs: nowMs);
    final next = [...state.events];
    next[idx] = updated;
    state = state.copyWith(
      events: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    ReminderScheduler.syncEventReminders(updated);
  }

  void deleteEvent(String eventId) {
    final idx = state.events.indexWhere((e) => e.id == eventId);
    if (idx == -1) return;
    final ev = state.events[idx];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo("'${ev.title}' 일정 삭제됨");
    final next = [...state.events];
    final deletedEv = ev.copyWith(isDeleted: true, updatedAtMs: nowMs);
    next[idx] = deletedEv;
    state = state.copyWith(
      events: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    _pushSharedEventToGoogleIfLinked(deletedEv);
    ReminderScheduler.cancelEventReminders(eventId);
  }

  void saveTodo(TodoItem todo) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final exists = state.todos.any((t) => t.id == todo.id);
    final history = _pushUndo(exists ? "'${todo.title}' 할 일 수정됨" : "'${todo.title}' 할 일 추가됨");
    final updated = todo.copyWith(updatedAtMs: nowMs);
    final next = exists
        ? state.todos.map((t) => t.id == todo.id ? updated : t).toList()
        : [...state.todos, updated];
    state = state.copyWith(
      todos: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    ReminderScheduler.syncTodoReminders(updated);
  }

  void toggleTodoCompleted(String todoId) {
    final idx = state.todos.indexWhere((t) => t.id == todoId);
    if (idx == -1) return;
    final todo = state.todos[idx];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final nextCompleted = !todo.isCompleted;
    final history = _pushUndo(
      nextCompleted ? "'${todo.title}' 완료 처리됨" : "'${todo.title}' 미완료로 변경됨",
    );
    final updatedTodo = todo.copyWith(
      isCompleted: nextCompleted,
      completedAtMs: nextCompleted ? nowMs : null,
      clearCompletedAt: !nextCompleted,
      updatedAtMs: nowMs,
    );
    final next = [...state.todos];
    next[idx] = updatedTodo;

    // 반복 할 일(DAILY/WEEKLY/MONTHLY) 완료 시 다음 주기 할 일 자동 생성
    TodoItem? spawnedNext;
    if (nextCompleted && todo.repeatRule != null && todo.repeatRule!.isNotEmpty) {
      final base = todo.dueDateOnly;
      DateTime nextDue;
      switch (todo.repeatRule) {
        case 'DAILY':
          nextDue = DateTime(base.year, base.month, base.day + 1);
          break;
        case 'WEEKLY':
          nextDue = DateTime(base.year, base.month, base.day + 7);
          break;
        case 'MONTHLY':
          final nextMonthLastDay = DateTime(base.year, base.month + 2, 0).day;
          nextDue = DateTime(base.year, base.month + 1, base.day.clamp(1, nextMonthLastDay));
          break;
        default:
          nextDue = DateTime(base.year, base.month, base.day + 7);
      }
      final alreadyExists = next.any(
        (t) =>
            !t.isDeleted &&
            !t.isCompleted &&
            t.title == todo.title &&
            t.dueDateOnly == nextDue,
      );
      if (!alreadyExists) {
        spawnedNext = TodoItem(
          id: _uuid.v4(),
          calendarId: todo.calendarId,
          categoryId: todo.categoryId,
          title: todo.title,
          memo: todo.memo,
          dueDate: nextDue,
          dueTime: todo.dueTime,
          autoRollover: todo.autoRollover,
          repeatRule: todo.repeatRule,
          amountWon: todo.amountWon,
          reminders: [...todo.reminders],
          isMustKeep: todo.isMustKeep,
          stickerId: todo.stickerId,
          emphasisColorValue: todo.emphasisColorValue,
          isCompleted: false,
          updatedAtMs: nowMs + 1,
        );
        next.add(spawnedNext);
      }
    }

    state = state.copyWith(
      todos: next,
      undoHistory: history,
      lastUndoBannerMessage: spawnedNext != null
          ? "'${todo.title}' 완료 · 다음 반복(${spawnedNext.dueDateOnly.month}/${spawnedNext.dueDateOnly.day}) 자동 생성됨"
          : history.first.summary,
    );
    _saveToDisk();
    ReminderScheduler.syncTodoReminders(updatedTodo);
    if (spawnedNext != null) {
      ReminderScheduler.syncTodoReminders(spawnedNext);
    }
  }

  /// 어제까지 미완료된 autoRollover=true 할 일을 오늘 날짜로 자동 이월
  int rolloverOverdueTodos({DateTime? referenceDate}) {
    final ref = referenceDate ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final nowMs = ref.millisecondsSinceEpoch;
    int rolled = 0;
    final next = state.todos.map((t) {
      if (!t.isDeleted &&
          !t.isCompleted &&
          !t.isFreeMemo &&
          t.autoRollover &&
          t.dueDateOnly.isBefore(today)) {
        rolled++;
        return t.copyWith(dueDate: today, updatedAtMs: nowMs);
      }
      return t;
    }).toList();
    if (rolled > 0) {
      state = state.copyWith(todos: next);
      _saveToDisk();
    }
    return rolled;
  }

  void deleteTodo(String todoId) {
    final idx = state.todos.indexWhere((t) => t.id == todoId);
    if (idx == -1) return;
    final todo = state.todos[idx];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo("'${todo.title}' 할 일 삭제됨");
    final next = [...state.todos];
    next[idx] = todo.copyWith(isDeleted: true, updatedAtMs: nowMs);
    state = state.copyWith(
      todos: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    ReminderScheduler.cancelTodoReminders(todoId);
  }

  void applyTemplateToSelectedDate(EventTemplate tpl) {
    final d = state.selectedDate;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final defaultCalId = state.calendars.isNotEmpty
        ? state.calendars.first.id
        : 'cal_google_primary';
    if (tpl.isTodo) {
      saveTodo(
        TodoItem(
          id: _uuid.v4(),
          calendarId: defaultCalId,
          categoryId: tpl.categoryId,
          title: tpl.name.replaceAll('(할일)', '').trim(),
          dueDate: d,
          reminders: const ['당일 09:00'],
          updatedAtMs: nowMs,
        ),
      );
    } else {
      final start = DateTime(d.year, d.month, d.day, tpl.startHour, 0);
      saveEvent(
        CalendarEvent(
          id: _uuid.v4(),
          calendarId: defaultCalId,
          categoryId: tpl.categoryId,
          title: tpl.name,
          startAt: start,
          endAt: start.add(Duration(minutes: tpl.defaultDurationMinutes)),
          locationName: tpl.locationName,
          updatedAtMs: nowMs,
        ),
      );
    }
  }

  void addCategory(String name, int colorValue) {
    if (name.trim().isEmpty) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cat = CalendarCategory(
      id: 'cat_${_uuid.v4().substring(0, 8)}',
      name: name.trim(),
      colorValue: colorValue,
      updatedAtMs: nowMs,
    );
    state = state.copyWith(categories: [...state.categories, cat]);
    _saveToDisk();
  }

  void deleteCategory(String categoryId) {
    if (state.categories.length <= 1) return;
    final remaining = state.categories.where((c) => c.id != categoryId).toList();
    final fallbackId = remaining.first.id;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final reassignedEvents = state.events
        .map((e) => e.categoryId == categoryId ? e.copyWith(categoryId: fallbackId, updatedAtMs: nowMs) : e)
        .toList();
    final reassignedTodos = state.todos
        .map((t) => t.categoryId == categoryId ? t.copyWith(categoryId: fallbackId, updatedAtMs: nowMs) : t)
        .toList();
    state = state.copyWith(
      categories: remaining,
      events: reassignedEvents,
      todos: reassignedTodos,
      clearCategoryFilter: state.activeCategoryFilterId == categoryId,
    );
    _saveToDisk();
  }

  void addTemplate({
    required String name,
    required bool isTodo,
    required String categoryId,
    int startHour = 14,
    int durationMinutes = 60,
  }) {
    if (name.trim().isEmpty) return;
    final tpl = EventTemplate(
      id: 'tpl_${_uuid.v4().substring(0, 8)}',
      name: name.trim(),
      isTodo: isTodo,
      categoryId: categoryId,
      startHour: startHour,
      defaultDurationMinutes: durationMinutes,
    );
    state = state.copyWith(templates: [...state.templates, tpl]);
    _saveToDisk();
  }

  void deleteTemplate(String templateId) {
    state = state.copyWith(
      templates: state.templates.where((t) => t.id != templateId).toList(),
    );
    _saveToDisk();
  }

  void saveScheduledShare(ScheduledShare share) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final exists = state.scheduledShares.any((s) => s.id == share.id);
    final updated = share.copyWith(updatedAtMs: nowMs);
    final next = exists
        ? state.scheduledShares.map((s) => s.id == share.id ? updated : s).toList()
        : [updated, ...state.scheduledShares];
    state = state.copyWith(scheduledShares: next);
    _saveToDisk();

    final diffSec = share.triggerAt.difference(DateTime.now()).inSeconds;
    if (diffSec > 0) {
      NativePlatformBridge.scheduleLocalNotification(
        id: 'share_${share.id}',
        title: '[예약 공유 시간] ${share.label}',
        body: '${share.customMessage} (${share.recipients.length}명에게 공유 대기 중)',
        delaySeconds: diffSec.toDouble(),
      );
    }
  }

  bool undoLatest([String? recordId]) {
    if (state.undoHistory.isEmpty) return false;
    final idx = recordId == null
        ? 0
        : state.undoHistory.indexWhere((u) => u.id == recordId);
    if (idx == -1) return false;

    final record = state.undoHistory[idx];
    final List<CalendarEvent> restoredEvents;
    final List<TodoItem> restoredTodos;
    try {
      final decoded = jsonDecode(record.snapshotJson) as Map<String, dynamic>;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      restoredEvents = ((decoded['events'] as List?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map((e) => CalendarEvent.fromJson(e).copyWith(updatedAtMs: nowMs))
          .toList();
      restoredTodos = ((decoded['todos'] as List?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map((t) => TodoItem.fromJson(t).copyWith(updatedAtMs: nowMs))
          .toList();
    } catch (_) {
      return false;
    }

    final remaining = [...state.undoHistory]..removeAt(idx);
    state = state.copyWith(
      events: restoredEvents,
      todos: restoredTodos,
      undoHistory: remaining,
      clearUndoBanner: true,
    );
    _saveToDisk();
    ReminderScheduler.resyncAllReminders(
      events: restoredEvents,
      todos: restoredTodos,
    );
    return true;
  }

  /// 추천 일정을 실제 달력 일정(또는 정식 RRULE 반복 일정)으로 확정 등록
  void acceptSuggestion(SuggestedCalendarItem item, {bool registerAsRecurring = false}) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final fallbackCalId = state.calendars.isNotEmpty
        ? state.calendars.first.id
        : 'cal_google_primary';
    final validCalId = state.calendars.any((c) => c.id == item.calendarId && !c.isAutoDeduplicated)
        ? item.calendarId
        : fallbackCalId;
    final fallbackCatId = state.categories.isNotEmpty
        ? state.categories.first.id
        : 'cat_personal';
    final validCatId = state.categories.any((c) => c.id == item.categoryId)
        ? item.categoryId
        : fallbackCatId;

    final newEvent = CalendarEvent(
      id: _uuid.v4(),
      calendarId: validCalId,
      categoryId: validCatId,
      title: item.title,
      isAllDay: item.isAllDay,
      startAt: item.suggestedStart,
      endAt: item.suggestedEnd,
      rrule: registerAsRecurring ? item.suggestedRrule : null,
      locationName: item.locationName,
      description: item.description,
      reminderMinutes: item.reminderMinutes,
      updatedAtMs: nowMs,
    );
    saveEvent(newEvent);
  }

  /// 특정 날짜의 추천 1회만 건너뛰기
  void skipSuggestionOnce(SuggestedCalendarItem item) {
    state = state.copyWith(
      skippedSuggestionInstances: {...state.skippedSuggestionInstances, item.instanceKey},
    );
    _saveToDisk();
  }

  /// 해당 반복/추천 패턴을 영구적으로 더 이상 추천하지 않도록 차단
  void dismissSuggestionPattern(SuggestedCalendarItem item) {
    state = state.copyWith(
      dismissedSuggestionKeys: {...state.dismissedSuggestionKeys, item.patternKey},
    );
    _saveToDisk();
  }

  void setEnableSmartSuggestions(bool value) {
    state = state.copyWith(enableSmartSuggestions: value);
    _saveToDisk();
  }

  void resetDismissedSuggestions() {
    state = state.copyWith(
      dismissedSuggestionKeys: const {},
      skippedSuggestionInstances: const {},
    );
    _saveToDisk();
  }

  void clearUndoBanner() {
    state = state.copyWith(clearUndoBanner: true);
  }

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
    _saveToDisk();
  }

  void setLanguageMode(AppLanguageMode mode) {
    state = state.copyWith(languageMode: mode);
    _saveToDisk();
  }

  void setFontScale(double scale) {
    state = state.copyWith(fontScale: scale.clamp(0.85, 1.35));
    _saveToDisk();
  }

  void setShowLunarDates(bool value) {
    state = state.copyWith(showLunarDates: value);
    _saveToDisk();
  }

  void setProStatus(bool value) {
    state = state.copyWith(isPro: true);
    _saveToDisk();
  }

  void consumeAiUsage() {
    // ShareCal은 모든 기능을 100% 무료·무제한으로 제공합니다.
  }

  /// 선택형 개인 무료 Gemini API 키를 OS Keychain/Keystore에 안전하게 저장 (평문 JSON/클라우드 미저장)
  Future<void> setGeminiApiKey(String? rawKey) async {
    final cleaned = rawKey?.trim() ?? '';
    if (cleaned.isEmpty) {
      await NativePlatformBridge.deleteSecureValue(_AppStateBase._secureGeminiKey);
      if (!mounted) return;
      state = state.copyWith(clearGeminiApiKey: true);
    } else {
      await NativePlatformBridge.saveSecureValue(_AppStateBase._secureGeminiKey, cleaned);
      if (!mounted) return;
      state = state.copyWith(geminiApiKey: cleaned);
    }
  }

  /// 더보기에서 초기 설정 마법사를 다시 열기
  void reopenOnboardingWizard() {
    state = state.copyWith(onboardingDone: false);
  }
}

final appStateProvider = StateNotifierProvider<AppStateNotifier, AppState>(
  (ref) => AppStateNotifier(),
);
