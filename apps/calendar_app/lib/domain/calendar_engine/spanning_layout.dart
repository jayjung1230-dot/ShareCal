import '../models/calendar_models.dart';

/// 월간 달력의 1주(7일) 행에서 며칠간 연속 일정을 겹치지 않게 배치하는 레인 모델
class SpanningBarPlacement {
  final CalendarEvent event;
  final int startCol; // 0..6 (일..토)
  final int endCol;   // 0..6 (일..토)
  final int lane;     // 0부터 시작하는 수직 레인 인덱스
  final bool continuesFromPrevWeek;
  final bool continuesToNextWeek;

  const SpanningBarPlacement({
    required this.event,
    required this.startCol,
    required this.endCol,
    required this.lane,
    required this.continuesFromPrevWeek,
    required this.continuesToNextWeek,
  });
}

class CalendarLayoutEngine {
  /// Interval Packing 알고리즘: 긴 일정부터 위쪽 레인에 겹침 없이 배치
  static List<SpanningBarPlacement> computeWeekSpanningBars({
    required DateTime weekStart,
    required List<CalendarEvent> events,
  }) {
    final weekStartDay = DateTime(weekStart.year, weekStart.month, weekStart.day);
    final weekEndDay = weekStartDay.add(const Duration(days: 6));

    final multiDayInWeek = events.where((e) {
      if (e.isDeleted || !e.isMultiDay) return false;
      return !e.endDateOnly.isBefore(weekStartDay) &&
          !e.startDateOnly.isAfter(weekEndDay);
    }).toList();

    // 1) 기간이 긴 일정 우선, 2) 시작일이 빠른 일정 우선
    multiDayInWeek.sort((a, b) {
      final lenCmp = b.spanDays.compareTo(a.spanDays);
      if (lenCmp != 0) return lenCmp;
      return a.startDateOnly.compareTo(b.startDateOnly);
    });

    final List<List<bool>> laneOccupancy = [];
    final List<SpanningBarPlacement> placements = [];

    for (final ev in multiDayInWeek) {
      final continuesPrev = ev.startDateOnly.isBefore(weekStartDay);
      final continuesNext = ev.endDateOnly.isAfter(weekEndDay);
      final startCol = continuesPrev
          ? 0
          : ev.startDateOnly.difference(weekStartDay).inDays.clamp(0, 6);
      final endCol = continuesNext
          ? 6
          : ev.endDateOnly.difference(weekStartDay).inDays.clamp(0, 6);

      int assignedLane = -1;
      for (int lane = 0; lane < laneOccupancy.length; lane++) {
        bool free = true;
        for (int c = startCol; c <= endCol; c++) {
          if (laneOccupancy[lane][c]) {
            free = false;
            break;
          }
        }
        if (free) {
          assignedLane = lane;
          break;
        }
      }

      if (assignedLane == -1) {
        assignedLane = laneOccupancy.length;
        laneOccupancy.add(List<bool>.filled(7, false));
      }

      for (int c = startCol; c <= endCol; c++) {
        laneOccupancy[assignedLane][c] = true;
      }

      placements.add(
        SpanningBarPlacement(
          event: ev,
          startCol: startCol,
          endCol: endCol,
          lane: assignedLane,
          continuesFromPrevWeek: continuesPrev,
          continuesToNextWeek: continuesNext,
        ),
      );
    }

    return placements;
  }

  /// 일정 겹침(충돌) 자동 감지: 모든 표시 중인 달력에서 시간이 겹치는 일정 반환
  static List<CalendarEvent> findConflicts({
    required DateTime startAt,
    required DateTime endAt,
    required bool isAllDay,
    required List<CalendarEvent> existingEvents,
    String? excludeEventId,
  }) {
    if (isAllDay) return const [];
    return existingEvents.where((ev) {
      if (ev.isDeleted || ev.isCancelled || ev.isAllDay || ev.id == excludeEventId) return false;
      return startAt.isBefore(ev.endAt) && endAt.isAfter(ev.startAt);
    }).toList();
  }

  /// 대한민국 주요 공휴일 및 대체공휴일 조회 (2026~2027)
  static String? getKoreanHoliday(DateTime date) {
    final key =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    const holidays = {
      '2026-01-01': '신정',
      '2026-02-16': '설날 연휴',
      '2026-02-17': '설날',
      '2026-02-18': '설날 연휴',
      '2026-03-01': '삼일절',
      '2026-03-02': '대체공휴일',
      '2026-05-05': '어린이날',
      '2026-05-24': '부처님오신날',
      '2026-05-25': '대체공휴일',
      '2026-06-06': '현충일',
      '2026-08-15': '광복절',
      '2026-08-17': '대체공휴일',
      '2026-09-24': '추석 연휴',
      '2026-09-25': '추석',
      '2026-09-26': '추석 연휴',
      '2026-10-03': '개천절',
      '2026-10-05': '대체공휴일',
      '2026-10-09': '한글날',
      '2026-12-25': '성탄절',
      '2027-01-01': '신정',
      '2027-02-06': '설날 연휴',
      '2027-02-07': '설날',
      '2027-02-08': '설날 연휴',
      '2027-02-09': '대체공휴일',
      '2027-03-01': '삼일절',
      '2027-05-05': '어린이날',
      '2027-12-25': '성탄절',
    };
    return holidays[key];
  }

  /// D-Day 텍스트 계산
  static String formatDday(DateTime targetDate, DateTime today) {
    final t = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final n = DateTime(today.year, today.month, today.day);
    final diff = t.difference(n).inDays;
    if (diff == 0) return 'D-Day';
    if (diff > 0) return 'D-$diff';
    return 'D+${diff.abs()}';
  }

  /// 양력 날짜에 대한 음력 날짜 표기 계산 (음력 반복 일정 및 보름/초하루 표시용)
  static String formatLunarDate(DateTime solarDate) {
    // 2026년 동지/설날 기준 평균 삭망월(29.53059일) 근사 변환
    final anchorSolar = DateTime(2026, 2, 17); // 2026년 음력 1월 1일 (설날)
    final diffDays = solarDate.difference(anchorSolar).inDays;
    const synodicMonth = 29.530588;
    int totalMonths = (diffDays / synodicMonth).floor();
    int lunarDay = (diffDays - (totalMonths * synodicMonth)).round() + 1;
    if (lunarDay <= 0) {
      totalMonths -= 1;
      lunarDay += 29;
    } else if (lunarDay > 30) {
      totalMonths += 1;
      lunarDay -= 29;
    }
    final lunarMonth = ((totalMonths % 12) + 12) % 12 + 1;
    return '음 $lunarMonth.$lunarDay';
  }

  /// Google 표준 RRULE(DAILY / WEEKLY / MONTHLY / YEARLY, INTERVAL, COUNT, UNTIL) 및 음력 매년 반복 일정을 조회 구간에 맞게 전개
  static List<CalendarEvent> expandRecurringEventsForRange({
    required List<CalendarEvent> events,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    final expanded = <CalendarEvent>[];
    for (final ev in events) {
      if (ev.isDeleted) continue;
      if (!ev.endAt.isBefore(rangeStart) && !ev.startAt.isAfter(rangeEnd)) {
        expanded.add(ev);
      }

      final rule = ev.rrule?.toUpperCase() ?? (ev.isLunar ? 'FREQ=YEARLY' : '');
      if (rule.isEmpty) continue;

      final intervalMatch = RegExp(r'INTERVAL=(\d+)').firstMatch(rule);
      final interval = (intervalMatch != null ? int.tryParse(intervalMatch.group(1)!) : null)?.clamp(1, 52) ?? 1;

      final countMatch = RegExp(r'COUNT=(\d+)').firstMatch(rule);
      final maxCount = countMatch != null ? int.tryParse(countMatch.group(1)!) : null;

      DateTime? untilDate;
      final untilMatch = RegExp(r'UNTIL=(\d{4})(\d{2})(\d{2})').firstMatch(rule);
      if (untilMatch != null) {
        untilDate = DateTime(
          int.parse(untilMatch.group(1)!),
          int.parse(untilMatch.group(2)!),
          int.parse(untilMatch.group(3)!),
          23,
          59,
          59,
        );
      }

      final duration = ev.endAt.difference(ev.startAt);
      DateTime cursor = ev.startAt;
      final maxIterations = maxCount != null ? (maxCount - 1).clamp(0, 120) : 60;

      for (int i = 1; i <= maxIterations; i++) {
        final step = i * interval;
        if (rule.contains('FREQ=DAILY')) {
          cursor = ev.startAt.add(Duration(days: step));
        } else if (rule.contains('FREQ=WEEKLY')) {
          cursor = ev.startAt.add(Duration(days: step * 7));
        } else if (rule.contains('FREQ=MONTHLY')) {
          final targetYear = ev.startAt.year + ((ev.startAt.month - 1 + step) ~/ 12);
          final targetMonth = ((ev.startAt.month - 1 + step) % 12) + 1;
          final lastDayOfTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
          final clampedDay = ev.startAt.day.clamp(1, lastDayOfTargetMonth);
          cursor = DateTime(targetYear, targetMonth, clampedDay, ev.startAt.hour, ev.startAt.minute);
        } else if (rule.contains('FREQ=YEARLY')) {
          cursor = ev.isLunar
              ? ev.startAt.add(Duration(days: (step * 354.367).round()))
              : DateTime(ev.startAt.year + step, ev.startAt.month, ev.startAt.day, ev.startAt.hour, ev.startAt.minute);
        } else {
          break;
        }

        if (untilDate != null && cursor.isAfter(untilDate)) break;
        if (cursor.isAfter(rangeEnd)) break;
        final nextEnd = cursor.add(duration);
        if (nextEnd.isBefore(rangeStart)) continue;

        expanded.add(
          ev.copyWith(
            startAt: cursor,
            endAt: nextEnd,
            lunarLabel: ev.isLunar ? formatLunarDate(cursor) : ev.lunarLabel,
          ),
        );
      }
    }
    return expanded;
  }
}
