import '../models/calendar_models.dart';
import '../models/project_tracker_models.dart';

/// 연간 뷰 + 집중·달성 잔디 히트맵 일별 요약 모델 (순수 도메인)
class YearDaySummary {
  final DateTime date;
  final int eventCount;
  final bool hasDday;
  final bool hasMustKeep;
  final bool isMultiDaySpan;
  final int focusMinutes;
  final int completedTasks;

  const YearDaySummary({
    required this.date,
    this.eventCount = 0,
    this.hasDday = false,
    this.hasMustKeep = false,
    this.isMultiDaySpan = false,
    this.focusMinutes = 0,
    this.completedTasks = 0,
  });

  /// 잔디 히트맵 강도 (0=없음, 1=약함, 2=보통, 3=강함, 4=매우 강함)
  int get activityLevel {
    if (focusMinutes >= 120 || completedTasks >= 4) return 4;
    if (focusMinutes >= 60 || completedTasks >= 3) return 3;
    if (focusMinutes >= 25 || completedTasks >= 2) return 2;
    if (focusMinutes > 0 || completedTasks >= 1) return 1;
    return 0;
  }

  bool get hasActivity => activityLevel > 0;
}

class YearOverviewData {
  final int year;
  final Map<String, YearDaySummary> dayMap; // key: 'yyyy-MM-dd'
  final int totalFocusMinutes;
  final int longestStreakDays;
  final int completedDdayCount;
  final int activeDaysCount;
  final int totalEventsInYear;

  const YearOverviewData({
    required this.year,
    required this.dayMap,
    required this.totalFocusMinutes,
    required this.longestStreakDays,
    required this.completedDdayCount,
    required this.activeDaysCount,
    required this.totalEventsInYear,
  });

  YearDaySummary summaryFor(DateTime date) {
    final key = formatTrackerDateKey(date);
    return dayMap[key] ??
        YearDaySummary(date: DateTime(date.year, date.month, date.day));
  }
}

/// 12개월 연간 한눈에 보기 & 52주 포모도로·프로젝트 달성 잔디 히트맵 집계 엔진 (순수 Dart)
class YearOverviewEngine {
  static YearOverviewData build({
    required int year,
    required List<CalendarEvent> events,
    required List<TrackerProject> projects,
    DateTime? referenceToday,
  }) {
    final yearStart = DateTime(year, 1, 1);
    final yearEnd = DateTime(year, 12, 31);
    final today = referenceToday != null
        ? DateTime(referenceToday.year, referenceToday.month, referenceToday.day)
        : DateTime.now();

    final eventCountMap = <String, int>{};
    final ddaySet = <String>{};
    final mustKeepSet = <String>{};
    final multiDaySet = <String>{};
    int totalEventsInYear = 0;
    int completedDdayCount = 0;

    for (final ev in events) {
      if (ev.isDeleted) continue;
      final s = ev.startDateOnly;
      final e = ev.endDateOnly;
      if (e.isBefore(yearStart) || s.isAfter(yearEnd)) continue;

      totalEventsInYear++;
      if (ev.showDday && !e.isAfter(today)) {
        completedDdayCount++;
      }

      final clampedStart = s.isBefore(yearStart) ? yearStart : s;
      final clampedEnd = e.isAfter(yearEnd) ? yearEnd : e;
      final isSpan = e.isAfter(s);

      for (var d = clampedStart;
          !d.isAfter(clampedEnd);
          d = DateTime(d.year, d.month, d.day + 1)) {
        final k = formatTrackerDateKey(d);
        eventCountMap[k] = (eventCountMap[k] ?? 0) + 1;
        if (ev.showDday) ddaySet.add(k);
        if (ev.isMustKeep) mustKeepSet.add(k);
        if (isSpan) multiDaySet.add(k);
      }
    }

    final focusMap = <String, int>{};
    final completedTaskMap = <String, int>{};
    int totalFocusMinutes = 0;

    for (final proj in projects) {
      final goal = proj.targetDate;
      if (goal != null &&
          goal.year == year &&
          !goal.isAfter(today) &&
          proj.overallProgress(referenceDate: today) >= 0.7) {
        completedDdayCount++;
      }
      for (final item in proj.items) {
        for (final entry in item.records.entries) {
          final parsedDate = DateTime.tryParse(entry.key);
          if (parsedDate == null || parsedDate.year != year) continue;
          final k = formatTrackerDateKey(parsedDate);
          final rec = entry.value;
          if (rec.focusMinutes > 0) {
            focusMap[k] = (focusMap[k] ?? 0) + rec.focusMinutes;
            totalFocusMinutes += rec.focusMinutes;
          }
          if (rec.status == TrackerCheckStatus.done ||
              rec.status == TrackerCheckStatus.partial) {
            completedTaskMap[k] = (completedTaskMap[k] ?? 0) + 1;
          }
        }
      }
    }

    final dayMap = <String, YearDaySummary>{};
    int longestStreak = 0;
    int currentStreak = 0;
    int activeDays = 0;

    for (var d = yearStart;
        !d.isAfter(yearEnd);
        d = DateTime(d.year, d.month, d.day + 1)) {
      final k = formatTrackerDateKey(d);
      final summary = YearDaySummary(
        date: d,
        eventCount: eventCountMap[k] ?? 0,
        hasDday: ddaySet.contains(k),
        hasMustKeep: mustKeepSet.contains(k),
        isMultiDaySpan: multiDaySet.contains(k),
        focusMinutes: focusMap[k] ?? 0,
        completedTasks: completedTaskMap[k] ?? 0,
      );
      if (summary.eventCount > 0 || summary.hasActivity) {
        dayMap[k] = summary;
      }
      if (summary.hasActivity) {
        activeDays++;
        currentStreak++;
        if (currentStreak > longestStreak) longestStreak = currentStreak;
      } else {
        currentStreak = 0;
      }
    }

    return YearOverviewData(
      year: year,
      dayMap: dayMap,
      totalFocusMinutes: totalFocusMinutes,
      longestStreakDays: longestStreak,
      completedDdayCount: completedDdayCount,
      activeDaysCount: activeDays,
      totalEventsInYear: totalEventsInYear,
    );
  }
}
