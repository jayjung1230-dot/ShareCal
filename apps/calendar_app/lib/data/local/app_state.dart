import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../domain/calendar_engine/smart_suggestion_engine.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/models/calendar_models.dart';
import '../../domain/models/project_tracker_models.dart';
import '../../domain/models/shopping_models.dart';
import '../../domain/models/shift_models.dart';
import '../../domain/models/timetable_models.dart';
import '../../domain/models/visit_counter_models.dart';
import '../../domain/models/weather_models.dart';
import '../google_cloud/google_oauth_service.dart';

enum CalendarViewMode { month, week, day, year }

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
  final bool enableMorningBriefing;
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
  final List<TimetableProfile> timetableProfiles;
  final List<SchoolTimetable> timetables;
  final bool enableTimetableTab;
  final bool showTimetableOnCalendar;
  final List<TrackerProject> trackerProjects;
  final bool enableTrackerTab;
  final bool enableShoppingList;
  final List<ShoppingGroup> shoppingGroups;
  final List<ShoppingItem> shoppingItems;
  final List<String> shoppingFavorites;
  final bool enableVisitCounter;
  final List<VisitPlaceCounter> visitCounters;
  final bool enableShiftTab;
  final List<ShiftTypePreset> shiftPresets;
  final List<ShiftAssignment> shiftAssignments;
  final ShiftPayConfig shiftPayConfig;
  final bool enableAnniversaryTab;
  final bool enableSharedCalendarsTab;
  final WeatherDisplaySettings weatherSettings;
  final Map<String, DailyWeatherForecast> weatherByDate;
  final String weatherLocationLabel;
  final String? weatherStatusNote;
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
    this.enableMorningBriefing = false,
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
    this.timetableProfiles = const [],
    this.timetables = const [],
    this.enableTimetableTab = false,
    this.showTimetableOnCalendar = false,
    this.trackerProjects = const [],
    this.enableTrackerTab = false,
    this.enableShoppingList = false,
    this.shoppingGroups = kDefaultShoppingGroups,
    this.shoppingItems = const [],
    this.shoppingFavorites = kDefaultGroceryFavorites,
    this.enableVisitCounter = false,
    this.visitCounters = kDefaultVisitCounters,
    this.enableShiftTab = false,
    this.shiftPresets = kDefaultShiftPresets,
    this.shiftAssignments = const [],
    this.shiftPayConfig = const ShiftPayConfig(),
    this.enableAnniversaryTab = false,
    this.enableSharedCalendarsTab = true,
    this.weatherSettings = const WeatherDisplaySettings(),
    this.weatherByDate = const {},
    this.weatherLocationLabel = '서울',
    this.weatherStatusNote,
    required this.undoHistory,
    this.lastUndoBannerMessage,
    this.lastSyncStatus = '기기 로컬 및 기본 달력 연동 대기 중',
  });

  DailyWeatherForecast? weatherForDate(DateTime date) {
    if (!weatherSettings.enabled || weatherByDate.isEmpty) return null;
    return weatherByDate[MetNorwayParser.formatDateKey(date)];
  }

  String? get googleAccessToken => googleOAuthTokens?.accessToken;

  /// 프로필별 현재 활성 시간표 목록 (다자녀 한눈에 보기 및 달력 겹쳐보기 기준)
  List<SchoolTimetable> get activeTimetables {
    final result = <SchoolTimetable>[];
    for (final profile in timetableProfiles) {
      final list = timetables.where((t) => t.profileId == profile.id).toList();
      if (list.isEmpty) continue;
      final active = list.where((t) => t.isActive).firstOrNull;
      if (active != null) {
        result.add(active);
      } else {
        list.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
        result.add(list.first);
      }
    }
    return result;
  }

  int get aiRemainingFree => (15 + aiAdBonus - aiMonthlyUsed).clamp(0, 999);

  // 불변 AppState 인스턴스 단위 파생 컬렉션 메모이제이션 (GC 안전 · 프레임당 중복 재계산 제거)
  static final Expando<List<CalendarEvent>> _visibleEventsCache = Expando<List<CalendarEvent>>();
  static final Expando<List<TodoItem>> _visibleTodosCache = Expando<List<TodoItem>>();
  static final Expando<List<SuggestedCalendarItem>> _visibleSuggestionsCache =
      Expando<List<SuggestedCalendarItem>>();

  /// 반복 일정(RRULE 및 음력 반복)까지 현재 조회 월 전후로 전개한 표시용 일정 목록
  List<CalendarEvent> get visibleEvents {
    final cached = _visibleEventsCache[this];
    if (cached != null) return cached;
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
    final expanded = CalendarLayoutEngine.expandRecurringEventsForRange(
      events: filtered,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
    );
    final deduplicated = deduplicateVisibleEventsByLww(expanded);
    _visibleEventsCache[this] = deduplicated;
    return deduplicated;
  }

  /// 서로 다른 달력 소스(컴퓨터 EventKit ek_ev_ vs Google API / ShareCal 로컬) 간 동일 일정이 겹칠 때
  /// 최종 수정시간(updatedAtMs · Last-Write-Wins)이 더 최신인 1건만 남기는 안전망 중복 정리
  static List<CalendarEvent> deduplicateVisibleEventsByLww(List<CalendarEvent> events) {
    if (events.length <= 1) return events;
    final winners = <String, CalendarEvent>{};
    final result = <CalendarEvent>[];
    final indexByKey = <String, int>{};

    for (final ev in events) {
      final normTitle = ev.title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      final timeSig = ev.isAllDay
          ? 'allday|${ev.startAt.year}-${ev.startAt.month}-${ev.startAt.day}|${ev.endAt.year}-${ev.endAt.month}-${ev.endAt.day}'
          : 'timed|${ev.startAt.year}-${ev.startAt.month}-${ev.startAt.day}T${ev.startAt.hour}:${ev.startAt.minute}|${ev.endAt.year}-${ev.endAt.month}-${ev.endAt.day}T${ev.endAt.hour}:${ev.endAt.minute}';
      final key = '$normTitle|$timeSig';

      final existing = winners[key];
      if (existing == null) {
        winners[key] = ev;
        indexByKey[key] = result.length;
        result.add(ev);
        continue;
      }

      // 동일 달력 내부에 사용자가 의도적으로 만든 두 일정은 유지하고, 서로 다른 달력/소스 간 중복만 LWW 병합
      final isCrossSourceDuplicate = existing.calendarId != ev.calendarId ||
          (existing.id.startsWith('ek_ev_') != ev.id.startsWith('ek_ev_'));
      if (!isCrossSourceDuplicate) {
        result.add(ev);
        continue;
      }

      final replaceExisting = _shouldPreferEventByLww(candidate: ev, current: existing);
      if (replaceExisting) {
        winners[key] = ev;
        result[indexByKey[key]!] = ev;
      }
    }
    return result;
  }

  static bool _shouldPreferEventByLww({
    required CalendarEvent candidate,
    required CalendarEvent current,
  }) {
    final diffMs = candidate.updatedAtMs - current.updatedAtMs;
    if (diffMs.abs() > 1000) {
      return diffMs > 0;
    }
    // 수정시간이 사실상 같으면(1초 이내) ShareCal/Google API 메타데이터(스티커·필수강조 등)가 보존되는 비-EventKit 항목 우선
    final currentIsEk = current.id.startsWith('ek_ev_');
    final candidateIsEk = candidate.id.startsWith('ek_ev_');
    if (currentIsEk != candidateIsEk) {
      return !candidateIsEk;
    }
    return candidate.updatedAtMs > current.updatedAtMs;
  }

  List<TodoItem> get visibleTodos {
    final cached = _visibleTodosCache[this];
    if (cached != null) return cached;
    final visibleCalIds =
        calendars.where((c) => c.isVisible && !c.isAutoDeduplicated).map((c) => c.id).toSet();
    final result = todos.where((t) {
      if (t.isDeleted) return false;
      final isGoogleTask = t.googleTaskId != null && t.googleTaskId!.isNotEmpty;
      if (!isGoogleTask && !visibleCalIds.contains(t.calendarId)) return false;
      if (showOnlyMustKeep && !t.isMustKeep) return false;
      if (activeCategoryFilterId != null && t.categoryId != activeCategoryFilterId) {
        return false;
      }
      return true;
    }).toList();
    _visibleTodosCache[this] = result;
    return result;
  }

  /// 달력·브리핑·홈 위젯·스마트 추천용 마감 할 일 (날짜 없는 자유 메모 제외)
  List<TodoItem> get calendarVisibleTodos =>
      visibleTodos.where((t) => !t.isFreeMemo).toList();

  List<ShoppingGroup> get visibleShoppingGroups =>
      shoppingGroups.where((g) => !g.isDeleted).toList();

  List<ShoppingItem> get visibleShoppingItems =>
      shoppingItems.where((i) => !i.isDeleted).toList();

  List<VisitPlaceCounter> get visibleVisitCounters =>
      visitCounters.where((c) => !c.isDeleted).toList();

  List<ShiftAssignment> get visibleShiftAssignments =>
      shiftAssignments.where((a) => !a.isDeleted).toList();

  /// 100% 온디바이스 반복·추천 일정 목록 (설정 OFF 시 빈 리스트 반환 · 인스턴스 단위 캐싱)
  List<SuggestedCalendarItem> get visibleSuggestions {
    final cached = _visibleSuggestionsCache[this];
    if (cached != null) return cached;
    if (!enableSmartSuggestions || calendars.isEmpty || categories.isEmpty) {
      _visibleSuggestionsCache[this] = const [];
      return const [];
    }
    final visibleCalIds =
        calendars.where((c) => c.isVisible && !c.isAutoDeduplicated).map((c) => c.id).toSet();
    final visibleRawEvents = events.where((e) => !e.isDeleted && visibleCalIds.contains(e.calendarId)).toList();
    final rangeStart = DateTime(focusedMonth.year, focusedMonth.month - 1, 1);
    final rangeEnd = DateTime(focusedMonth.year, focusedMonth.month + 2, 0);
    final generated = SmartSuggestionEngine.generateSuggestions(
      rawEvents: visibleRawEvents,
      expandedVisibleEvents: visibleEvents,
      visibleTodos: calendarVisibleTodos,
      dismissedPatternKeys: dismissedSuggestionKeys,
      skippedInstanceKeys: skippedSuggestionInstances,
      referenceNow: DateTime.now(),
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
      fallbackCalendarId: calendars.isNotEmpty ? calendars.first.id : 'cal_google_primary',
      fallbackCategoryId: categories.isNotEmpty ? categories.first.id : 'cat_personal',
      activeCategoryFilterId: activeCategoryFilterId,
    );
    _visibleSuggestionsCache[this] = generated;
    return generated;
  }

  AppState copyWith({
    bool? onboardingDone,
    bool? isGoogleLinked,
    String? googleEmail,
    GoogleOAuthTokens? googleOAuthTokens,
    bool clearGoogleAccount = false,
    String? geminiApiKey,
    bool clearGeminiApiKey = false,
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
    bool? enableMorningBriefing,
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
    List<TimetableProfile>? timetableProfiles,
    List<SchoolTimetable>? timetables,
    bool? enableTimetableTab,
    bool? showTimetableOnCalendar,
    List<TrackerProject>? trackerProjects,
    bool? enableTrackerTab,
    bool? enableShoppingList,
    List<ShoppingGroup>? shoppingGroups,
    List<ShoppingItem>? shoppingItems,
    List<String>? shoppingFavorites,
    bool? enableVisitCounter,
    List<VisitPlaceCounter>? visitCounters,
    bool? enableShiftTab,
    List<ShiftTypePreset>? shiftPresets,
    List<ShiftAssignment>? shiftAssignments,
    ShiftPayConfig? shiftPayConfig,
    bool? enableAnniversaryTab,
    bool? enableSharedCalendarsTab,
    WeatherDisplaySettings? weatherSettings,
    Map<String, DailyWeatherForecast>? weatherByDate,
    String? weatherLocationLabel,
    String? weatherStatusNote,
    bool clearWeatherStatusNote = false,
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
      geminiApiKey: clearGeminiApiKey ? null : (geminiApiKey ?? this.geminiApiKey),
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
      enableMorningBriefing: enableMorningBriefing ?? this.enableMorningBriefing,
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
      timetableProfiles: timetableProfiles ?? this.timetableProfiles,
      timetables: timetables ?? this.timetables,
      enableTimetableTab: enableTimetableTab ?? this.enableTimetableTab,
      showTimetableOnCalendar: showTimetableOnCalendar ?? this.showTimetableOnCalendar,
      trackerProjects: trackerProjects ?? this.trackerProjects,
      enableTrackerTab: enableTrackerTab ?? this.enableTrackerTab,
      enableShoppingList: enableShoppingList ?? this.enableShoppingList,
      shoppingGroups: shoppingGroups ?? this.shoppingGroups,
      shoppingItems: shoppingItems ?? this.shoppingItems,
      shoppingFavorites: shoppingFavorites ?? this.shoppingFavorites,
      enableVisitCounter: enableVisitCounter ?? this.enableVisitCounter,
      visitCounters: visitCounters ?? this.visitCounters,
      enableShiftTab: enableShiftTab ?? this.enableShiftTab,
      shiftPresets: shiftPresets ?? this.shiftPresets,
      shiftAssignments: shiftAssignments ?? this.shiftAssignments,
      shiftPayConfig: shiftPayConfig ?? this.shiftPayConfig,
      enableAnniversaryTab: enableAnniversaryTab ?? this.enableAnniversaryTab,
      enableSharedCalendarsTab: enableSharedCalendarsTab ?? this.enableSharedCalendarsTab,
      weatherSettings: weatherSettings ?? this.weatherSettings,
      weatherByDate: weatherByDate ?? this.weatherByDate,
      weatherLocationLabel: weatherLocationLabel ?? this.weatherLocationLabel,
      weatherStatusNote: clearWeatherStatusNote
          ? null
          : (weatherStatusNote ?? this.weatherStatusNote),
      undoHistory: undoHistory ?? this.undoHistory,
      lastUndoBannerMessage: clearUndoBanner
          ? null
          : (lastUndoBannerMessage ?? this.lastUndoBannerMessage),
      lastSyncStatus: lastSyncStatus ?? this.lastSyncStatus,
    );
  }
}
