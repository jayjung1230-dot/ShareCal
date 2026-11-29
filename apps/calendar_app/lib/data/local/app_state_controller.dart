import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/calendar_engine/reminder_scheduler.dart';
import '../../domain/calendar_engine/smart_suggestion_engine.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/models/calendar_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';
import '../google_cloud/google_calendar_api_client.dart';
import '../google_cloud/google_lww_client.dart';
import '../google_cloud/google_oauth_service.dart';

/// 테스트 배포 빌드 플래그 (--dart-define=TEST_UNLOCKED=true): 무광고 + Pro/AI 전체 기능 활성화
const bool kTestUnlockedBuild = bool.fromEnvironment(
  'TEST_UNLOCKED',
  defaultValue: false,
);

enum CalendarViewMode { month, week, day }

class PendingMoveItem {
  final String id;
  final String title;
  final bool isTodo;

  const PendingMoveItem({
    required this.id,
    required this.title,
    required this.isTodo,
  });
}

class CopiedCalendarItem {
  final CalendarEvent? event;
  final TodoItem? todo;

  const CopiedCalendarItem.event(CalendarEvent this.event) : todo = null;
  const CopiedCalendarItem.todo(TodoItem this.todo) : event = null;

  bool get isTodo => todo != null;
  String get title => event?.title ?? todo?.title ?? '';
}

class AppState {
  final bool onboardingDone;
  final bool isGoogleLinked;
  final String? googleEmail;
  final GoogleOAuthTokens? googleOAuthTokens;
  final String? geminiApiKey;
  final bool isPro;
  final int aiMonthlyUsed;
  final int aiAdBonus;
  final ThemeMode themeMode;
  final AppLanguageMode languageMode;
  final double fontScale;
  final bool showLunarDates;
  final bool enableSmartSuggestions;
  final Set<String> dismissedSuggestionKeys;
  final Set<String> skippedSuggestionInstances;
  final String morningBriefingTime;
  final CalendarViewMode viewMode;
  final DateTime focusedMonth;
  final DateTime selectedDate;
  final String? activeCategoryFilterId;
  final bool showOnlyMustKeep;
  final PendingMoveItem? pendingMoveItem;
  final CopiedCalendarItem? copiedItem;
  final List<AppCalendar> calendars;
  final List<CalendarCategory> categories;
  final List<CalendarEvent> events;
  final List<TodoItem> todos;
  final List<EventTemplate> templates;
  final List<ScheduledShare> scheduledShares;
  final List<UndoRecord> undoHistory;
  final String? lastUndoBannerMessage;
  final String lastSyncStatus;

  const AppState({
    required this.onboardingDone,
    required this.isGoogleLinked,
    this.googleEmail,
    this.googleOAuthTokens,
    this.geminiApiKey,
    required this.isPro,
    required this.aiMonthlyUsed,
    required this.aiAdBonus,
    required this.themeMode,
    this.languageMode = AppLanguageMode.system,
    required this.fontScale,
    this.showLunarDates = true,
    this.enableSmartSuggestions = true,
    this.dismissedSuggestionKeys = const {},
    this.skippedSuggestionInstances = const {},
    required this.morningBriefingTime,
    this.viewMode = CalendarViewMode.month,
    required this.focusedMonth,
    required this.selectedDate,
    this.activeCategoryFilterId,
    this.showOnlyMustKeep = false,
    this.pendingMoveItem,
    this.copiedItem,
    required this.calendars,
    required this.categories,
    required this.events,
    required this.todos,
    required this.templates,
    required this.scheduledShares,
    required this.undoHistory,
    this.lastUndoBannerMessage,
    this.lastSyncStatus = '기기 로컬 및 기본 달력 연동 대기 중',
  });

  String? get googleAccessToken => googleOAuthTokens?.accessToken;

  int get aiRemainingFree => (15 + aiAdBonus - aiMonthlyUsed).clamp(0, 999);

  /// 반복 일정(RRULE 및 음력 반복)까지 현재 조회 월 전후로 전개한 표시용 일정 목록
  List<CalendarEvent> get visibleEvents {
    final visibleCalIds =
        calendars.where((c) => c.isVisible && !c.isAutoDeduplicated).map((c) => c.id).toSet();
    final filtered = events.where((e) {
      if (e.isDeleted) return false;
      if (!visibleCalIds.contains(e.calendarId)) return false;
      if (showOnlyMustKeep && !e.isMustKeep) return false;
      if (activeCategoryFilterId != null && e.categoryId != activeCategoryFilterId) {
        return false;
      }
      return true;
    }).toList();

    final rangeStart = DateTime(focusedMonth.year, focusedMonth.month - 1, 1);
    final rangeEnd = DateTime(focusedMonth.year, focusedMonth.month + 2, 0);
    return CalendarLayoutEngine.expandRecurringEventsForRange(
      events: filtered,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
    );
  }

  List<TodoItem> get visibleTodos {
    final visibleCalIds =
        calendars.where((c) => c.isVisible && !c.isAutoDeduplicated).map((c) => c.id).toSet();
    return todos.where((t) {
      if (t.isDeleted) return false;
      if (!visibleCalIds.contains(t.calendarId)) return false;
      if (showOnlyMustKeep && !t.isMustKeep) return false;
      if (activeCategoryFilterId != null && t.categoryId != activeCategoryFilterId) {
        return false;
      }
      return true;
    }).toList();
  }

  /// 100% 온디바이스 반복·추천 일정 목록 (설정 OFF 시 빈 리스트 반환)
  List<SuggestedCalendarItem> get visibleSuggestions {
    if (!enableSmartSuggestions) return const [];
    final visibleCalIds =
        calendars.where((c) => c.isVisible && !c.isAutoDeduplicated).map((c) => c.id).toSet();
    final visibleRawEvents = events.where((e) => !e.isDeleted && visibleCalIds.contains(e.calendarId)).toList();
    final rangeStart = DateTime(focusedMonth.year, focusedMonth.month - 1, 1);
    final rangeEnd = DateTime(focusedMonth.year, focusedMonth.month + 2, 0);
    return SmartSuggestionEngine.generateSuggestions(
      rawEvents: visibleRawEvents,
      expandedVisibleEvents: visibleEvents,
      visibleTodos: visibleTodos,
      dismissedPatternKeys: dismissedSuggestionKeys,
      skippedInstanceKeys: skippedSuggestionInstances,
      referenceNow: DateTime.now(),
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
      fallbackCalendarId: calendars.first.id,
      fallbackCategoryId: categories.first.id,
      activeCategoryFilterId: activeCategoryFilterId,
    );
  }

  AppState copyWith({
    bool? onboardingDone,
    bool? isGoogleLinked,
    String? googleEmail,
    GoogleOAuthTokens? googleOAuthTokens,
    bool clearGoogleAccount = false,
    String? geminiApiKey,
    bool? isPro,
    int? aiMonthlyUsed,
    int? aiAdBonus,
    ThemeMode? themeMode,
    AppLanguageMode? languageMode,
    double? fontScale,
    bool? showLunarDates,
    bool? enableSmartSuggestions,
    Set<String>? dismissedSuggestionKeys,
    Set<String>? skippedSuggestionInstances,
    String? morningBriefingTime,
    CalendarViewMode? viewMode,
    DateTime? focusedMonth,
    DateTime? selectedDate,
    String? activeCategoryFilterId,
    bool clearCategoryFilter = false,
    bool? showOnlyMustKeep,
    PendingMoveItem? pendingMoveItem,
    bool clearPendingMove = false,
    CopiedCalendarItem? copiedItem,
    bool clearCopiedItem = false,
    List<AppCalendar>? calendars,
    List<CalendarCategory>? categories,
    List<CalendarEvent>? events,
    List<TodoItem>? todos,
    List<EventTemplate>? templates,
    List<ScheduledShare>? scheduledShares,
    List<UndoRecord>? undoHistory,
    String? lastUndoBannerMessage,
    bool clearUndoBanner = false,
    String? lastSyncStatus,
  }) {
    return AppState(
      onboardingDone: onboardingDone ?? this.onboardingDone,
      isGoogleLinked: clearGoogleAccount ? false : (isGoogleLinked ?? this.isGoogleLinked),
      googleEmail: clearGoogleAccount ? null : (googleEmail ?? this.googleEmail),
      googleOAuthTokens: clearGoogleAccount ? null : (googleOAuthTokens ?? this.googleOAuthTokens),
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      isPro: isPro ?? this.isPro,
      aiMonthlyUsed: aiMonthlyUsed ?? this.aiMonthlyUsed,
      aiAdBonus: aiAdBonus ?? this.aiAdBonus,
      themeMode: themeMode ?? this.themeMode,
      languageMode: languageMode ?? this.languageMode,
      fontScale: fontScale ?? this.fontScale,
      showLunarDates: showLunarDates ?? this.showLunarDates,
      enableSmartSuggestions: enableSmartSuggestions ?? this.enableSmartSuggestions,
      dismissedSuggestionKeys: dismissedSuggestionKeys ?? this.dismissedSuggestionKeys,
      skippedSuggestionInstances: skippedSuggestionInstances ?? this.skippedSuggestionInstances,
      morningBriefingTime: morningBriefingTime ?? this.morningBriefingTime,
      viewMode: viewMode ?? this.viewMode,
      focusedMonth: focusedMonth ?? this.focusedMonth,
      selectedDate: selectedDate ?? this.selectedDate,
      activeCategoryFilterId: clearCategoryFilter
          ? null
          : (activeCategoryFilterId ?? this.activeCategoryFilterId),
      showOnlyMustKeep: showOnlyMustKeep ?? this.showOnlyMustKeep,
      pendingMoveItem: clearPendingMove ? null : (pendingMoveItem ?? this.pendingMoveItem),
      copiedItem: clearCopiedItem ? null : (copiedItem ?? this.copiedItem),
      calendars: calendars ?? this.calendars,
      categories: categories ?? this.categories,
      events: events ?? this.events,
      todos: todos ?? this.todos,
      templates: templates ?? this.templates,
      scheduledShares: scheduledShares ?? this.scheduledShares,
      undoHistory: undoHistory ?? this.undoHistory,
      lastUndoBannerMessage: clearUndoBanner
          ? null
          : (lastUndoBannerMessage ?? this.lastUndoBannerMessage),
      lastSyncStatus: lastSyncStatus ?? this.lastSyncStatus,
    );
  }
}

class AppStateNotifier extends StateNotifier<AppState> {
  static const _storageKey = 'smartcal_universal_v2_state';
  static const _secureOAuthKey = 'google_oauth_tokens';
  final _uuid = const Uuid();

  AppStateNotifier() : super(_buildCleanInitialState()) {
    _initialize();
  }

  Future<void> _initialize() async {
    await _loadFromDisk();
    if (!mounted) return;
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
      isPro: kTestUnlockedBuild,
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
    await NativePlatformBridge.deleteSecureValue(_secureOAuthKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
    state = _buildCleanInitialState();
  }

  /// 방식 2: 원탭 Google OAuth 2.0 (PKCE) 로그인 및 OS Keychain 보안 보관
  Future<GoogleSignInOutcome> signInWithGoogleOneTap() async {
    final outcome = await GoogleOAuthService.signInWithOneTap();
    if (outcome.success && outcome.tokens != null) {
      final tokens = outcome.tokens!;
      await NativePlatformBridge.saveSecureValue(_secureOAuthKey, jsonEncode(tokens.toJson()));
      state = state.copyWith(
        onboardingDone: true,
        isGoogleLinked: true,
        googleEmail: tokens.email ?? state.googleEmail,
        googleOAuthTokens: tokens,
      );
      await _saveToDisk();
      await syncDeviceAndGoogleCalendars();
    }
    return outcome;
  }

  /// 방식 1: 기기 기본 달력(EventKit/CalendarContract)에서 감지된 Google 계정을 원탭 선택해 중복 방지 연결
  Future<void> linkDetectedDeviceGoogleAccount(String email) async {
    final cleaned = email.trim();
    if (cleaned.isEmpty) return;
    state = state.copyWith(
      onboardingDone: true,
      isGoogleLinked: true,
      googleEmail: cleaned,
    );
    await _saveToDisk();
    await syncDeviceAndGoogleCalendars(googleEmail: cleaned);
  }

  /// Google 연동 해제 및 OS Keychain 토큰 영구 삭제
  Future<void> disconnectGoogleAccount() async {
    await NativePlatformBridge.deleteSecureValue(_secureOAuthKey);
    state = state.copyWith(
      clearGoogleAccount: true,
      lastSyncStatus: 'Google 연동이 해제되었습니다. 기기 기본 달력(방식 1) 및 로컬 저장은 계속 동작합니다.',
    );
    await _saveToDisk();
    await syncDeviceAndGoogleCalendars();
  }

  /// 실제 기기 기본 달력(EventKit / CalendarContract) 및 Google LWW 클라우드 동기화 실행
  Future<String> syncDeviceAndGoogleCalendars({
    String? googleAccessToken,
    String? googleEmail,
  }) async {
    if (!mounted) return '';
    final email = googleEmail ?? state.googleEmail;
    var activeTokens = state.googleOAuthTokens;
    if (activeTokens != null) {
      final refreshed = await GoogleOAuthService.ensureValidTokens(activeTokens);
      if (!mounted) return '';
      if (refreshed != null && refreshed.accessToken != activeTokens.accessToken) {
        activeTokens = refreshed;
        await NativePlatformBridge.saveSecureValue(_secureOAuthKey, jsonEncode(refreshed.toJson()));
      }
    }
    if (!mounted) return '';
    final token = googleAccessToken ?? activeTokens?.accessToken;

    // 1) 기기 기본 달력(EventKit / CalendarContract) 실제 조회
    // 방식 1(OS 달력)로 Google 캘린더를 직접 읽어오므로, 별도 Google Calendar API 원격 일정이 없는 한
    // 기기 Google 달력을 숨기지 않고 모두 표시하며 기존 사용자의 달력 표시/숨김 토글만 유지
    final prevVisibility = {
      for (final c in state.calendars.where((c) => c.id.startsWith('ek_') && !c.isAutoDeduplicated))
        c.id: c.isVisible,
    };
    final deviceSync = await NativePlatformBridge.fetchDeviceCalendarsAndEvents(
      linkedGoogleEmail: null,
    );
    if (!mounted) return '';

    final syncedCalendars = deviceSync.calendars
        .map(
          (c) => prevVisibility.containsKey(c.id)
              ? c.copyWith(isVisible: prevVisibility[c.id])
              : c,
        )
        .toList();

    List<AppCalendar> nextCalendars = [
      ...state.calendars.where((c) => !c.id.startsWith('ek_')),
      ...syncedCalendars,
    ];

    List<CalendarEvent> nextEvents = [
      ...state.events.where((e) => !e.id.startsWith('ek_ev_')),
      ...deviceSync.events,
    ];

    // 2) Google LWW 클라우드 병합 (appDataFolder 비민감 스코프)
    final googleSync = await GoogleLwwCloudClient.syncWithGoogleCloud(
      accessToken: token,
      localEvents: nextEvents,
      localTodos: state.todos,
      localCategories: state.categories,
      localDismissedSuggestionKeys: state.dismissedSuggestionKeys,
    );
    if (!mounted) return '';

    final statusMsg = deviceSync.granted
        ? (token != null && token.isNotEmpty
            ? '기기 기본 달력(${deviceSync.calendars.length}개) + Google 클라우드 동기화 완료'
            : '기기 기본 달력(${deviceSync.calendars.length}개 · 일정 ${deviceSync.events.length}건) 자동 연동됨')
        : googleSync.statusMessage;

    state = state.copyWith(
      googleEmail: email,
      googleOAuthTokens: activeTokens,
      calendars: nextCalendars,
      events: googleSync.mergedEvents,
      todos: googleSync.mergedTodos,
      categories: googleSync.mergedCategories,
      dismissedSuggestionKeys: googleSync.mergedDismissedSuggestionKeys,
      lastSyncStatus: statusMsg,
    );
    await _saveToDisk();
    await ReminderScheduler.resyncAllReminders(
      events: googleSync.mergedEvents,
      todos: googleSync.mergedTodos,
    );
    return statusMsg;
  }

  Future<void> _loadFromDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final raw = prefs.getString(_storageKey);
      GoogleOAuthTokens? savedTokens;
      final secureRaw = await NativePlatformBridge.readSecureValue(_secureOAuthKey);
      if (!mounted) return;
      if (secureRaw != null && secureRaw.isNotEmpty) {
        try {
          savedTokens = GoogleOAuthTokens.fromJson(jsonDecode(secureRaw) as Map<String, dynamic>);
        } catch (_) {}
      }
      if (raw == null) {
        if (savedTokens != null) {
          state = state.copyWith(
            isGoogleLinked: true,
            googleEmail: savedTokens.email,
            googleOAuthTokens: savedTokens,
          );
        }
        return;
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      state = state.copyWith(
        onboardingDone: map['onboardingDone'] as bool? ?? state.onboardingDone,
        isGoogleLinked: map['isGoogleLinked'] as bool? ?? state.isGoogleLinked,
        googleEmail: savedTokens?.email ?? map['googleEmail'] as String?,
        googleOAuthTokens: savedTokens,
        isPro: kTestUnlockedBuild || (map['isPro'] as bool? ?? state.isPro),
        aiMonthlyUsed: map['aiMonthlyUsed'] as int? ?? state.aiMonthlyUsed,
        aiAdBonus: map['aiAdBonus'] as int? ?? state.aiAdBonus,
        themeMode: ThemeMode.values.firstWhere(
          (e) => e.name == map['themeMode'],
          orElse: () => ThemeMode.system,
        ),
        languageMode: AppLanguageMode.values.firstWhere(
          (e) => e.name == map['languageMode'],
          orElse: () => AppLanguageMode.system,
        ),
        fontScale: (map['fontScale'] as num?)?.toDouble() ?? 1.0,
        showLunarDates: map['showLunarDates'] as bool? ?? true,
        enableSmartSuggestions: map['enableSmartSuggestions'] as bool? ?? true,
        dismissedSuggestionKeys: ((map['dismissedSuggestionKeys'] as List?) ?? []).cast<String>().toSet(),
        skippedSuggestionInstances: ((map['skippedSuggestionInstances'] as List?) ?? []).cast<String>().toSet(),
        morningBriefingTime: map['morningBriefingTime'] as String? ?? '08:00',
        calendars: ((map['calendars'] as List?) ?? [])
            .map((e) => AppCalendar.fromJson(e as Map<String, dynamic>))
            .toList(),
        categories: ((map['categories'] as List?) ?? [])
            .map((e) => CalendarCategory.fromJson(e as Map<String, dynamic>))
            .toList(),
        events: ((map['events'] as List?) ?? [])
            .map((e) => CalendarEvent.fromJson(e as Map<String, dynamic>))
            .toList(),
        todos: ((map['todos'] as List?) ?? [])
            .map((t) => TodoItem.fromJson(t as Map<String, dynamic>))
            .toList(),
        templates: ((map['templates'] as List?) ?? [])
            .map((e) => EventTemplate.fromJson(e as Map<String, dynamic>))
            .toList(),
        scheduledShares: ((map['scheduledShares'] as List?) ?? [])
            .map((e) => ScheduledShare.fromJson(e as Map<String, dynamic>))
            .toList(),
        undoHistory: ((map['undoHistory'] as List?) ?? [])
            .map((e) => UndoRecord.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
    } catch (_) {}
  }

  Future<void> _saveToDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = {
        'onboardingDone': state.onboardingDone,
        'isGoogleLinked': state.isGoogleLinked,
        'googleEmail': state.googleEmail,
        'isPro': state.isPro,
        'aiMonthlyUsed': state.aiMonthlyUsed,
        'aiAdBonus': state.aiAdBonus,
        'themeMode': state.themeMode.name,
        'languageMode': state.languageMode.name,
        'fontScale': state.fontScale,
        'showLunarDates': state.showLunarDates,
        'enableSmartSuggestions': state.enableSmartSuggestions,
        'dismissedSuggestionKeys': state.dismissedSuggestionKeys.toList(),
        'skippedSuggestionInstances': state.skippedSuggestionInstances.toList(),
        'morningBriefingTime': state.morningBriefingTime,
        'calendars': state.calendars.map((c) => c.toJson()).toList(),
        'categories': state.categories.map((c) => c.toJson()).toList(),
        'events': state.events.map((e) => e.toJson()).toList(),
        'todos': state.todos.map((t) => t.toJson()).toList(),
        'templates': state.templates.map((t) => t.toJson()).toList(),
        'scheduledShares': state.scheduledShares.map((s) => s.toJson()).toList(),
        'undoHistory': state.undoHistory.take(30).map((u) => u.toJson()).toList(),
      };
      await prefs.setString(_storageKey, jsonEncode(data));
    } catch (_) {}
  }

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

    // 기기 기본 달력 선택 시 실제 EventKit/CalendarContract에도 저장
    if (event.calendarId.startsWith('ek_')) {
      NativePlatformBridge.createDeviceEvent(updated);
    }
    ReminderScheduler.syncEventReminders(updated);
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

  void deleteEvent(String eventId) {
    final idx = state.events.indexWhere((e) => e.id == eventId);
    if (idx == -1) return;
    final ev = state.events[idx];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final history = _pushUndo("'${ev.title}' 일정 삭제됨");
    final next = [...state.events];
    next[idx] = ev.copyWith(isDeleted: true, updatedAtMs: nowMs);
    state = state.copyWith(
      events: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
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
    state = state.copyWith(
      todos: next,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    ReminderScheduler.syncTodoReminders(updatedTodo);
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
    if (tpl.isTodo) {
      saveTodo(
        TodoItem(
          id: _uuid.v4(),
          calendarId: state.calendars.first.id,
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
          calendarId: state.calendars.first.id,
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

  void markRecipientSent(String shareId, int recipientIndex) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.scheduledShares.map((s) {
      if (s.id != shareId) return s;
      final recs = [...s.recipients];
      if (recipientIndex >= 0 && recipientIndex < recs.length) {
        recs[recipientIndex] = recs[recipientIndex].copyWith(sent: true);
      }
      return s.copyWith(recipients: recs, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(scheduledShares: next);
    _saveToDisk();
  }

  void deleteScheduledShare(String shareId) {
    final next = state.scheduledShares.where((s) => s.id != shareId).toList();
    state = state.copyWith(scheduledShares: next);
    _saveToDisk();
    NativePlatformBridge.cancelNotificationsByPrefix('share_$shareId');
  }

  /// 새 공동 달력 생성 (Google 공유 캘린더 기반 협업 공간)
  String createSharedCalendar({
    required String name,
    required int colorValue,
    List<SharedCalendarMember> initialMembers = const [],
  }) {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return '';
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final id = 'cal_shared_${const Uuid().v4().substring(0, 8)}';
    final inviteCode = const Uuid().v4().substring(0, 10).toUpperCase();
    final ownerEmail = state.googleEmail ?? 'me@sharecal.local';
    final members = <SharedCalendarMember>[
      SharedCalendarMember(
        email: ownerEmail,
        displayName: state.googleEmail != null ? '나 (${state.googleEmail})' : '나 (관리자)',
        role: SharedCalendarRole.owner,
        invitedAtMs: nowMs,
        isAccepted: true,
      ),
      ...initialMembers.where((m) => m.email.toLowerCase() != ownerEmail.toLowerCase()),
    ];
    final cal = AppCalendar(
      id: id,
      name: cleaned,
      sourceType: CalendarSourceType.googleShared,
      accountEmail: state.googleEmail,
      colorValue: colorValue,
      isVisible: true,
      members: members,
      shareInviteCode: inviteCode,
      updatedAtMs: nowMs,
    );
    state = state.copyWith(calendars: [...state.calendars, cal]);
    _saveToDisk();
    _syncSharedCalendarToGoogleAsync(id);
    return id;
  }

  Future<void> _syncSharedCalendarToGoogleAsync(String calendarId) async {
    final activeTokens = await GoogleOAuthService.ensureValidTokens(state.googleOAuthTokens);
    if (!mounted || activeTokens == null || activeTokens.accessToken.isEmpty) return;
    final cal = state.calendars.where((c) => c.id == calendarId).firstOrNull;
    if (cal == null) return;

    var gCalId = cal.googleCalendarId;
    if (gCalId == null || gCalId.isEmpty) {
      gCalId = await GoogleCalendarApiClient.createSecondaryCalendar(
        accessToken: activeTokens.accessToken,
        summary: cal.name,
      );
      if (!mounted || gCalId == null || gCalId.isEmpty) return;
      state = state.copyWith(
        calendars: state.calendars
            .map((c) => c.id == calendarId ? c.copyWith(googleCalendarId: gCalId) : c)
            .toList(),
      );
      await _saveToDisk();
    }

    for (final m in cal.members) {
      if (m.role == SharedCalendarRole.owner) continue;
      await GoogleCalendarApiClient.upsertAclRule(
        accessToken: activeTokens.accessToken,
        googleCalendarId: gCalId,
        email: m.email,
        role: m.role,
      );
    }
  }

  void inviteSharedMember(
    String calendarId, {
    required String email,
    String? displayName,
    SharedCalendarRole role = SharedCalendarRole.writer,
  }) {
    final cleanedEmail = email.trim();
    if (cleanedEmail.isEmpty) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.calendars.map((c) {
      if (c.id != calendarId) return c;
      final exists = c.members.any((m) => m.email.toLowerCase() == cleanedEmail.toLowerCase());
      if (exists) {
        return c.copyWith(
          members: c.members
              .map((m) => m.email.toLowerCase() == cleanedEmail.toLowerCase()
                  ? m.copyWith(role: role, displayName: displayName?.trim().isNotEmpty == true ? displayName!.trim() : m.displayName)
                  : m)
              .toList(),
          updatedAtMs: nowMs,
        );
      }
      final member = SharedCalendarMember(
        email: cleanedEmail,
        displayName: (displayName?.trim().isNotEmpty == true)
            ? displayName!.trim()
            : cleanedEmail.split('@').first,
        role: role,
        invitedAtMs: nowMs,
        isAccepted: false,
      );
      return c.copyWith(members: [...c.members, member], updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(calendars: next);
    _saveToDisk();
    _syncSharedCalendarToGoogleAsync(calendarId);
  }

  void updateSharedMemberRole(String calendarId, String email, SharedCalendarRole role) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.calendars.map((c) {
      if (c.id != calendarId) return c;
      return c.copyWith(
        members: c.members
            .map((m) => m.email.toLowerCase() == email.toLowerCase() ? m.copyWith(role: role) : m)
            .toList(),
        updatedAtMs: nowMs,
      );
    }).toList();
    state = state.copyWith(calendars: next);
    _saveToDisk();
    _syncSharedCalendarToGoogleAsync(calendarId);
  }

  void removeSharedMember(String calendarId, String email) {
    final cal = state.calendars.where((c) => c.id == calendarId).firstOrNull;
    final gCalId = cal?.googleCalendarId;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.calendars.map((c) {
      if (c.id != calendarId) return c;
      return c.copyWith(
        members: c.members.where((m) => m.email.toLowerCase() != email.toLowerCase()).toList(),
        updatedAtMs: nowMs,
      );
    }).toList();
    state = state.copyWith(calendars: next);
    _saveToDisk();
    if (gCalId != null && gCalId.isNotEmpty) {
      () async {
        final tokens = await GoogleOAuthService.ensureValidTokens(state.googleOAuthTokens);
        if (tokens != null && tokens.accessToken.isNotEmpty) {
          await GoogleCalendarApiClient.removeAclRule(
            accessToken: tokens.accessToken,
            googleCalendarId: gCalId,
            email: email,
          );
        }
      }();
    }
  }

  void deleteSharedCalendar(String calendarId) {
    final next = state.calendars.where((c) => c.id != calendarId).toList();
    state = state.copyWith(calendars: next);
    _saveToDisk();
  }

  bool undoLatest([String? recordId]) {
    if (state.undoHistory.isEmpty) return false;
    final idx = recordId == null
        ? 0
        : state.undoHistory.indexWhere((u) => u.id == recordId);
    if (idx == -1) return false;

    final record = state.undoHistory[idx];
    final decoded = jsonDecode(record.snapshotJson) as Map<String, dynamic>;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final restoredEvents = ((decoded['events'] as List?) ?? [])
        .map((e) => CalendarEvent.fromJson(e as Map<String, dynamic>).copyWith(updatedAtMs: nowMs))
        .toList();
    final restoredTodos = ((decoded['todos'] as List?) ?? [])
        .map((t) => TodoItem.fromJson(t as Map<String, dynamic>).copyWith(updatedAtMs: nowMs))
        .toList();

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
    final validCalId = state.calendars.any((c) => c.id == item.calendarId && !c.isAutoDeduplicated)
        ? item.calendarId
        : state.calendars.first.id;
    final validCatId = state.categories.any((c) => c.id == item.categoryId)
        ? item.categoryId
        : state.categories.first.id;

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
    state = state.copyWith(isPro: value);
    _saveToDisk();
  }

  void consumeAiUsage() {
    if (!state.isPro) {
      state = state.copyWith(aiMonthlyUsed: state.aiMonthlyUsed + 1);
      _saveToDisk();
    }
  }
}

final appStateProvider = StateNotifierProvider<AppStateNotifier, AppState>(
  (ref) => AppStateNotifier(),
);
