import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/l10n/app_l10n.dart';
import '../../domain/models/calendar_models.dart';
import '../../domain/models/project_tracker_models.dart';
import '../../domain/models/shopping_models.dart';
import '../../domain/models/shift_models.dart';
import '../../domain/models/timetable_models.dart';
import '../../domain/models/visit_counter_models.dart';
import '../../domain/models/weather_models.dart';
import '../google_cloud/google_oauth_service.dart';
import 'app_state.dart';

/// AppState 로컬 JSON 직렬화/역직렬화 전담 영속화 모듈
class AppStatePersistence {
  /// 기존 저장된 데이터에 남아 있는 구버전 AI 보라·인디고 색상을 웜 세이지 어스 톤으로 자동 치환
  static int _migrateLegacyPurple(int colorValue) {
    switch (colorValue) {
      case 0xFF4F46E5:
      case 0xFF4338CA:
        return 0xFF2F6F55; // Deep Sage
      case 0xFF6366F1:
        return 0xFF3B6B8C; // Slate Steel Blue
      case 0xFF8B5CF6:
      case 0xFF7C3AED:
      case 0xFF6D28D9:
      case 0xFFA855F7:
      case 0xFF9333EA:
        return 0xFF7D6B5D; // Mocha Bronze
      case 0xFFEC4899:
        return 0xFFD4653F; // Warm Terracotta
      default:
        return colorValue;
    }
  }

  static Future<AppState?> load({
    required String storageKey,
    required AppState fallbackState,
    GoogleOAuthTokens? savedTokens,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null) {
        if (savedTokens != null) {
          return fallbackState.copyWith(
            isGoogleLinked: true,
            googleEmail: savedTokens.email,
            googleOAuthTokens: savedTokens,
          );
        }
        return null;
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final loadedCalendars = ((map['calendars'] as List?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map(AppCalendar.fromJson)
          .toList();
      final loadedCategories = ((map['categories'] as List?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map(CalendarCategory.fromJson)
          .map((c) => CalendarCategory(
                id: c.id,
                name: c.name,
                colorValue: _migrateLegacyPurple(c.colorValue),
                googleColorId: c.googleColorId,
                updatedAtMs: c.updatedAtMs,
                isDeleted: c.isDeleted,
              ))
          .toList();
      final loadedTemplates = ((map['templates'] as List?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map(EventTemplate.fromJson)
          .toList();
      return fallbackState.copyWith(
        onboardingDone: map['onboardingDone'] as bool? ?? fallbackState.onboardingDone,
        isGoogleLinked: map['isGoogleLinked'] as bool? ?? fallbackState.isGoogleLinked,
        googleEmail: savedTokens?.email ?? map['googleEmail'] as String?,
        googleOAuthTokens: savedTokens,
        isPro: kTestUnlockedBuild || (map['isPro'] as bool? ?? fallbackState.isPro),
        aiMonthlyUsed: map['aiMonthlyUsed'] as int? ?? fallbackState.aiMonthlyUsed,
        aiAdBonus: map['aiAdBonus'] as int? ?? fallbackState.aiAdBonus,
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
        enableMorningBriefing: map['enableMorningBriefing'] as bool? ?? false,
        morningBriefingTime: map['morningBriefingTime'] as String? ?? '08:00',
        calendars: loadedCalendars.isEmpty ? fallbackState.calendars : loadedCalendars,
        categories: loadedCategories.isEmpty ? fallbackState.categories : loadedCategories,
        events: ((map['events'] as List?) ?? [])
            .whereType<Map<String, dynamic>>()
            .map(CalendarEvent.fromJson)
            .toList(),
        todos: ((map['todos'] as List?) ?? [])
            .whereType<Map<String, dynamic>>()
            .map(TodoItem.fromJson)
            .toList(),
        templates: loadedTemplates.isEmpty ? fallbackState.templates : loadedTemplates,
        scheduledShares: ((map['scheduledShares'] as List?) ?? [])
            .map((e) => ScheduledShare.fromJson(e as Map<String, dynamic>))
            .toList(),
        timetableProfiles: ((map['timetableProfiles'] as List?) ?? [])
            .whereType<Map<String, dynamic>>()
            .map(FamilyProfile.fromJson)
            .toList(),
        timetables: ((map['timetables'] as List?) ?? [])
            .whereType<Map<String, dynamic>>()
            .map(SchoolTimetable.fromJson)
            .toList(),
        enableTimetableTab: map['enableTimetableTab'] as bool? ?? false,
        showTimetableOnCalendar: map['showTimetableOnCalendar'] as bool? ?? false,
        trackerProjects: ((map['trackerProjects'] as List?) ?? [])
            .whereType<Map<String, dynamic>>()
            .map(TrackerProject.fromJson)
            .toList(),
        enableTrackerTab: map['enableTrackerTab'] as bool? ?? false,
        enableShoppingList: map['enableShoppingList'] as bool? ?? false,
        shoppingGroups: ((map['shoppingGroups'] as List?) ?? []).isEmpty
            ? kDefaultShoppingGroups
            : (map['shoppingGroups'] as List)
                .whereType<Map<String, dynamic>>()
                .map(ShoppingGroup.fromJson)
                .toList(),
        shoppingItems: ((map['shoppingItems'] as List?) ?? [])
            .whereType<Map<String, dynamic>>()
            .map(ShoppingItem.fromJson)
            .toList(),
        shoppingFavorites: map.containsKey('shoppingFavorites')
            ? ((map['shoppingFavorites'] as List?) ?? const []).whereType<String>().toList()
            : kDefaultGroceryFavorites,
        enableVisitCounter: map['enableVisitCounter'] as bool? ?? false,
        visitCounters: map.containsKey('visitCounters')
            ? ((map['visitCounters'] as List?) ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(VisitPlaceCounter.fromJson)
                .toList()
            : kDefaultVisitCounters,
        enableShiftTab: map['enableShiftTab'] as bool? ?? false,
        shiftPresets: ((map['shiftPresets'] as List?) ?? const []).isEmpty
            ? kDefaultShiftPresets
            : (map['shiftPresets'] as List)
                .whereType<Map<String, dynamic>>()
                .map(ShiftTypePreset.fromJson)
                .map((p) => ShiftTypePreset(
                      id: p.id,
                      code: p.code,
                      label: p.label,
                      startMinutes: p.startMinutes,
                      endMinutes: p.endMinutes,
                      defaultBreakMinutes: p.defaultBreakMinutes,
                      colorValue: _migrateLegacyPurple(p.colorValue),
                      isOff: p.isOff,
                      updatedAtMs: p.updatedAtMs,
                    ))
                .toList(),
        shiftAssignments: ((map['shiftAssignments'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ShiftAssignment.fromJson)
            .map((a) => a.copyWith(colorValue: _migrateLegacyPurple(a.colorValue)))
            .toList(),
        shiftPayConfig: map['shiftPayConfig'] is Map<String, dynamic>
            ? ShiftPayConfig.fromJson(map['shiftPayConfig'] as Map<String, dynamic>)
            : const ShiftPayConfig(),
        enableAnniversaryTab: map['enableAnniversaryTab'] as bool? ?? false,
        enableSharedCalendarsTab: map['enableSharedCalendarsTab'] as bool? ?? true,
        weatherSettings: map['weatherSettings'] is Map<String, dynamic>
            ? WeatherDisplaySettings.fromJson(map['weatherSettings'] as Map<String, dynamic>)
            : const WeatherDisplaySettings(),
        undoHistory: ((map['undoHistory'] as List?) ?? [])
            .map((e) => UndoRecord.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> save({
    required String storageKey,
    required AppState state,
  }) async {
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
        'enableMorningBriefing': state.enableMorningBriefing,
        'morningBriefingTime': state.morningBriefingTime,
        'calendars': state.calendars.map((c) => c.toJson()).toList(),
        'categories': state.categories.map((c) => c.toJson()).toList(),
        // OS 기본 달력(ek_ev_)은 실행 시 실시간 조회하므로 로컬 JSON 중복 직렬화 제외 (디스크 I/O 대폭 절감)
        'events': state.events
            .where((e) => !e.id.startsWith('ek_ev_'))
            .map((e) => e.toJson())
            .toList(),
        'todos': state.todos.map((t) => t.toJson()).toList(),
        'templates': state.templates.map((t) => t.toJson()).toList(),
        'scheduledShares': state.scheduledShares.map((s) => s.toJson()).toList(),
        'timetableProfiles': state.timetableProfiles.map((p) => p.toJson()).toList(),
        'timetables': state.timetables.map((t) => t.toJson()).toList(),
        'enableTimetableTab': state.enableTimetableTab,
        'showTimetableOnCalendar': state.showTimetableOnCalendar,
        'trackerProjects': state.trackerProjects.map((p) => p.toJson()).toList(),
        'enableTrackerTab': state.enableTrackerTab,
        'enableShoppingList': state.enableShoppingList,
        'shoppingGroups': state.shoppingGroups.map((g) => g.toJson()).toList(),
        'shoppingItems': state.shoppingItems.map((i) => i.toJson()).toList(),
        'shoppingFavorites': state.shoppingFavorites,
        'enableVisitCounter': state.enableVisitCounter,
        'visitCounters': state.visitCounters.map((c) => c.toJson()).toList(),
        'enableShiftTab': state.enableShiftTab,
        'shiftPresets': state.shiftPresets.map((p) => p.toJson()).toList(),
        'shiftAssignments': state.shiftAssignments.map((a) => a.toJson()).toList(),
        'shiftPayConfig': state.shiftPayConfig.toJson(),
        'enableAnniversaryTab': state.enableAnniversaryTab,
        'enableSharedCalendarsTab': state.enableSharedCalendarsTab,
        'weatherSettings': state.weatherSettings.toJson(),
        'undoHistory': state.undoHistory.take(30).map((u) => u.toJson()).toList(),
      };
      await prefs.setString(storageKey, jsonEncode(data));
    } catch (_) {}
  }
}
