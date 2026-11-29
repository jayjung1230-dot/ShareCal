import 'package:intl/intl.dart';
import '../models/calendar_models.dart';
import 'spanning_layout.dart';

enum SuggestionKind {
  recurringPattern,
  todoTimeBlock,
  contextPrep,
}

class SuggestedCalendarItem {
  final String patternKey;
  final String instanceKey;
  final SuggestionKind kind;
  final String title;
  final String reasonBadge;
  final DateTime suggestedStart;
  final DateTime suggestedEnd;
  final bool isAllDay;
  final String categoryId;
  final String calendarId;
  final String? locationName;
  final String? description;
  final String? suggestedRrule;
  final List<int> reminderMinutes;
  final String? sourceTodoId;

  const SuggestedCalendarItem({
    required this.patternKey,
    required this.instanceKey,
    required this.kind,
    required this.title,
    required this.reasonBadge,
    required this.suggestedStart,
    required this.suggestedEnd,
    this.isAllDay = false,
    required this.categoryId,
    required this.calendarId,
    this.locationName,
    this.description,
    this.suggestedRrule,
    this.reminderMinutes = const [30],
    this.sourceTodoId,
  });

  DateTime get dateOnly =>
      DateTime(suggestedStart.year, suggestedStart.month, suggestedStart.day);
}

class AutocompleteTemplateSuggestion {
  final String title;
  final String categoryId;
  final String calendarId;
  final bool isAllDay;
  final int startHour;
  final int startMinute;
  final int durationMinutes;
  final String? locationName;
  final List<int> reminderMinutes;
  final String? suggestedRrule;
  final int count;

  const AutocompleteTemplateSuggestion({
    required this.title,
    required this.categoryId,
    required this.calendarId,
    required this.isAllDay,
    required this.startHour,
    required this.startMinute,
    required this.durationMinutes,
    this.locationName,
    required this.reminderMinutes,
    this.suggestedRrule,
    required this.count,
  });
}

/// 100% 온디바이스 무서버 스마트 반복·추천 일정 엔진 (5대 과거 패턴 자동 중단 Decay 기준 포함)
class SmartSuggestionEngine {
  static const List<String> _terminalKeywords = [
    '마지막',
    '종강',
    '종료',
    '퇴사',
    '완료',
    '취소',
    '해지',
    '폐지',
    'final',
    'last',
  ];

  static const List<String> _prepTriggerKeywords = [
    '출장',
    '여행',
    '발표',
    '면접',
    '시험',
    '수술',
    '입원',
    '결혼식',
  ];

  static String _fmtDay(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 회차 번호·괄호 메모·여백을 정리하여 동일 패턴 제목을 정규화 (한글 경계 호환 정규식)
  static String normalizeTitle(String raw) {
    var s = raw.trim().toLowerCase();
    s = s.replaceAll(RegExp(r'[\(\[\{]\s*\d+\s*(?:회차|회|차|주차|기)\s*[\)\]\}]'), ' ');
    s = s.replaceAll(RegExp(r'(?:^|\s)\d+\s*(?:회차|회|차|주차|기)(?=\s|$|[,\.\)\]\!])'), ' ');
    s = s.replaceAll(RegExp(r'#\d+'), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return s;
  }

  static bool _hasTerminalSignal(CalendarEvent ev) {
    final combined = '${ev.title} ${ev.description ?? ''}'.toLowerCase();
    return _terminalKeywords.any((kw) => combined.contains(kw));
  }

  /// 지정된 조회 구간([rangeStart] ~ [rangeEnd])에 표시할 점선 고스트 추천 일정 생성
  static List<SuggestedCalendarItem> generateSuggestions({
    required List<CalendarEvent> rawEvents,
    required List<CalendarEvent> expandedVisibleEvents,
    required List<TodoItem> visibleTodos,
    required Set<String> dismissedPatternKeys,
    required Set<String> skippedInstanceKeys,
    required DateTime referenceNow,
    required DateTime rangeStart,
    required DateTime rangeEnd,
    required String fallbackCalendarId,
    required String fallbackCategoryId,
    String? activeCategoryFilterId,
  }) {
    final todayOnly = DateTime(referenceNow.year, referenceNow.month, referenceNow.day);
    final startBound = rangeStart.isBefore(todayOnly)
        ? todayOnly
        : DateTime(rangeStart.year, rangeStart.month, rangeStart.day);
    final endBound = DateTime(rangeEnd.year, rangeEnd.month, rangeEnd.day);
    if (endBound.isBefore(startBound)) return const [];

    final results = <SuggestedCalendarItem>[];

    // 이미 정식 RRULE 반복이나 음력 반복이 걸려 있는 정규화 제목 집합 (Filter 4: 기등록 반복 제외)
    final activeRecurringTitles = <String>{};
    for (final ev in rawEvents) {
      if (ev.isDeleted) continue;
      final norm = normalizeTitle(ev.title);
      if (norm.isEmpty) continue;
      if ((ev.rrule != null && ev.rrule!.trim().isNotEmpty) || ev.isLunar) {
        activeRecurringTitles.add(norm);
      }
    }

    // -------------------------------------------------------------------------
    // 파이프라인 A: 온디바이스 반복 패턴 자동 감지 + 5대 Decay 중단 필터
    // -------------------------------------------------------------------------
    final rolling6MonthsCutoff = todayOnly.subtract(const Duration(days: 180));
    final rolling3YearsCutoff = todayOnly.subtract(const Duration(days: 1095));

    final grouped = <String, List<CalendarEvent>>{};
    for (final ev in rawEvents) {
      if (ev.isDeleted) continue;
      if ((ev.rrule != null && ev.rrule!.trim().isNotEmpty) || ev.isLunar) continue;
      if (ev.startDateOnly.isBefore(rolling3YearsCutoff)) continue; // Filter 1 (최대 3년 윈도우)
      final norm = normalizeTitle(ev.title);
      if (norm.length < 2) continue;
      if (activeRecurringTitles.contains(norm)) continue; // Filter 4
      grouped.putIfAbsent(norm, () => []).add(ev);
    }

    for (final entry in grouped.entries) {
      final norm = entry.key;
      final patternKey = 'rec:$norm';
      if (dismissedPatternKeys.contains(patternKey)) continue; // Filter 3: 영구 차단

      final sortedAll = [...entry.value]..sort((a, b) => a.startAt.compareTo(b.startAt));
      final latestOverall = sortedAll.last;

      // Filter 5: 마지막 일정에 종료 키워드가 있으면 추천 중단
      if (_hasTerminalSignal(latestOverall)) continue;

      // 먼저 최근 6개월 내 주간/격주/월간/생활주기 검사 (Filter 1: 180일 윈도우)
      final recent6m = sortedAll.where((e) => !e.startDateOnly.isBefore(rolling6MonthsCutoff)).toList();
      final distinctRecent = _deduplicateByDay(recent6m);

      _DetectedCycle? cycle;
      if (distinctRecent.length >= 2) {
        cycle = _detectShortOrMediumCycle(distinctRecent);
      }
      // 6개월 내 단기 패턴이 없으면 최근 3년 내 연간(생일/기념일) 패턴 검사
      if (cycle == null) {
        final distinctAnnual = _deduplicateByDay(sortedAll);
        if (distinctAnnual.length >= 2) {
          cycle = _detectAnnualCycle(distinctAnnual);
        }
      }
      if (cycle == null) continue;

      final lastEvent = cycle.anchorEvent;
      final lastDate = lastEvent.startDateOnly;
      final daysSinceLast = todayOnly.difference(lastDate).inDays;

      // Filter 2 (Recency Decay): 평균 주기의 2.2배 이상 공백이면 이미 끝난 과거 일정으로 판정해 중단!
      final maxAllowedSilenceDays = (cycle.averageIntervalDays * 2.2).ceil();
      if (daysSinceLast > maxAllowedSilenceDays) continue;

      if (activeCategoryFilterId != null && lastEvent.categoryId != activeCategoryFilterId) {
        continue;
      }

      // 다음 예정일들을 [startBound, endBound] 범위 내에서 계산
      final duration = lastEvent.endAt.difference(lastEvent.startAt);
      DateTime candidateDay = cycle.nextDateFrom(lastDate);
      int safety = 0;
      while (candidateDay.isBefore(startBound) && safety < 24) {
        candidateDay = cycle.nextDateFrom(candidateDay);
        safety++;
      }

      int emittedForPattern = 0;
      while (!candidateDay.isAfter(endBound) && emittedForPattern < 4 && safety < 36) {
        safety++;
        final instanceKey = '$patternKey@${_fmtDay(candidateDay)}';
        final alreadyScheduledNear = _existsSameTitleNear(
          expandedVisibleEvents,
          normTitle: norm,
          targetDay: candidateDay,
          toleranceDays: 2,
        );

        if (!skippedInstanceKeys.contains(instanceKey) && !alreadyScheduledNear) {
          final startAt = lastEvent.isAllDay
              ? candidateDay
              : DateTime(
                  candidateDay.year,
                  candidateDay.month,
                  candidateDay.day,
                  lastEvent.startAt.hour,
                  lastEvent.startAt.minute,
                );
          final endAt = lastEvent.isAllDay
              ? candidateDay.add(Duration(days: (lastEvent.spanDays - 1).clamp(0, 14)))
              : startAt.add(duration.inMinutes > 0 ? duration : const Duration(hours: 1));

          results.add(
            SuggestedCalendarItem(
              patternKey: patternKey,
              instanceKey: instanceKey,
              kind: SuggestionKind.recurringPattern,
              title: lastEvent.title,
              reasonBadge: cycle.reasonBadge,
              suggestedStart: startAt,
              suggestedEnd: endAt,
              isAllDay: lastEvent.isAllDay,
              categoryId: lastEvent.categoryId,
              calendarId: lastEvent.calendarId,
              locationName: lastEvent.locationName,
              description: lastEvent.description,
              suggestedRrule: cycle.suggestedRrule,
              reminderMinutes: lastEvent.reminderMinutes,
            ),
          );
          emittedForPattern++;
        }
        candidateDay = cycle.nextDateFrom(candidateDay);
      }
    }

    // -------------------------------------------------------------------------
    // 파이프라인 B: 미완료 할 일(To-Do) 빈 시간대 자동 배치 추천 (향후 14일 이내)
    // -------------------------------------------------------------------------
    final todoHorizon = todayOnly.add(const Duration(days: 14));
    for (final td in visibleTodos) {
      if (td.isDeleted || td.isCompleted) continue;
      if (activeCategoryFilterId != null && td.categoryId != activeCategoryFilterId) continue;

      final targetDay = td.dueDateOnly.isBefore(todayOnly) ? todayOnly : td.dueDateOnly;
      if (targetDay.isBefore(startBound) || targetDay.isAfter(endBound) || targetDay.isAfter(todoHorizon)) {
        continue;
      }

      final patternKey = 'todo:${td.id}';
      final instanceKey = '$patternKey@${_fmtDay(targetDay)}';
      if (dismissedPatternKeys.contains(patternKey) || skippedInstanceKeys.contains(instanceKey)) {
        continue;
      }

      final normTodo = normalizeTitle(td.title);
      if (_existsSameTitleNear(expandedVisibleEvents, normTitle: normTodo, targetDay: targetDay, toleranceDays: 0)) {
        continue;
      }

      final slotStart = _findFreeOneHourSlot(
        day: targetDay,
        referenceNow: referenceNow,
        existingEvents: expandedVisibleEvents,
      );
      if (slotStart == null) continue;

      results.add(
        SuggestedCalendarItem(
          patternKey: patternKey,
          instanceKey: instanceKey,
          kind: SuggestionKind.todoTimeBlock,
          title: td.title,
          reasonBadge: '마감 할 일 빈 시간 추천',
          suggestedStart: slotStart,
          suggestedEnd: slotStart.add(const Duration(hours: 1)),
          isAllDay: false,
          categoryId: td.categoryId,
          calendarId: td.calendarId,
          description: td.memo,
          reminderMinutes: const [30],
          sourceTodoId: td.id,
        ),
      );
    }

    // -------------------------------------------------------------------------
    // 파이프라인 C: 중요 일정 D-2 사전 점검 & 징검다리 연휴 추천
    // -------------------------------------------------------------------------
    for (final ev in expandedVisibleEvents) {
      if (ev.isDeleted) continue;
      final lower = ev.title.toLowerCase();
      if (!_prepTriggerKeywords.any((kw) => lower.contains(kw))) continue;
      if (lower.contains('사전 준비') || lower.contains('점검')) continue;

      final prepDay = ev.startDateOnly.subtract(const Duration(days: 2));
      if (prepDay.isBefore(startBound) || prepDay.isAfter(endBound)) continue;
      if (prepDay.isAfter(todayOnly.add(const Duration(days: 21)))) continue;

      final patternKey = 'ctx:prep:${normalizeTitle(ev.title)}';
      final instanceKey = '$patternKey@${_fmtDay(prepDay)}';
      if (dismissedPatternKeys.contains(patternKey) || skippedInstanceKeys.contains(instanceKey)) {
        continue;
      }
      if (activeCategoryFilterId != null && ev.categoryId != activeCategoryFilterId) continue;

      final prepTitle = '${ev.title} 사전 준비 점검';
      if (_existsSameTitleNear(
        expandedVisibleEvents,
        normTitle: normalizeTitle(prepTitle),
        targetDay: prepDay,
        toleranceDays: 1,
      )) {
        continue;
      }

      final slot = _findFreeOneHourSlot(
            day: prepDay,
            referenceNow: referenceNow,
            existingEvents: expandedVisibleEvents,
            preferredHours: const [20, 19, 10],
          ) ??
          DateTime(prepDay.year, prepDay.month, prepDay.day, 20, 0);

      results.add(
        SuggestedCalendarItem(
          patternKey: patternKey,
          instanceKey: instanceKey,
          kind: SuggestionKind.contextPrep,
          title: prepTitle,
          reasonBadge: '주요 일정 D-2 준비 추천',
          suggestedStart: slot,
          suggestedEnd: slot.add(const Duration(minutes: 45)),
          isAllDay: false,
          categoryId: ev.categoryId,
          calendarId: ev.calendarId,
          reminderMinutes: const [30],
        ),
      );
    }

    // 징검다리 연휴 추천 (조회 범위 최대 45일 제한)
    final bridgeLimit = endBound.isAfter(todayOnly.add(const Duration(days: 60)))
        ? todayOnly.add(const Duration(days: 60))
        : endBound;
    for (DateTime d = startBound; !d.isAfter(bridgeLimit); d = d.add(const Duration(days: 1))) {
      if (_isOffDay(d)) continue;
      final prevOff = _isOffDay(d.subtract(const Duration(days: 1)));
      final nextOff = _isOffDay(d.add(const Duration(days: 1)));
      // 최소 한쪽은 공휴일이어야 진짜 징검다리 연휴
      final adjacentHoliday = CalendarLayoutEngine.getKoreanHoliday(d.subtract(const Duration(days: 1))) != null ||
          CalendarLayoutEngine.getKoreanHoliday(d.add(const Duration(days: 1))) != null;
      if (!prevOff || !nextOff || !adjacentHoliday) continue;

      final patternKey = 'ctx:bridge_holiday';
      final instanceKey = '$patternKey@${_fmtDay(d)}';
      if (dismissedPatternKeys.contains(patternKey) || skippedInstanceKeys.contains(instanceKey)) {
        continue;
      }
      final hasAllDayAlready = expandedVisibleEvents.any(
        (e) => !e.isDeleted && e.isAllDay && !d.isBefore(e.startDateOnly) && !d.isAfter(e.endDateOnly),
      );
      if (hasAllDayAlready) continue;

      results.add(
        SuggestedCalendarItem(
          patternKey: patternKey,
          instanceKey: instanceKey,
          kind: SuggestionKind.contextPrep,
          title: '징검다리 연휴 연차 · 휴식 계획',
          reasonBadge: '징검다리 연휴 추천',
          suggestedStart: d,
          suggestedEnd: d,
          isAllDay: true,
          categoryId: fallbackCategoryId,
          calendarId: fallbackCalendarId,
          reminderMinutes: const [1440],
        ),
      );
    }

    results.sort((a, b) => a.suggestedStart.compareTo(b.suggestedStart));
    return results;
  }

  /// 일정 입력창에서 제목을 입력할 때 과거 이력 기반 스마트 자동완성 후보 반환
  static List<AutocompleteTemplateSuggestion> suggestAutocomplete({
    required String query,
    required List<CalendarEvent> rawEvents,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];

    final cutoff = DateTime.now().subtract(const Duration(days: 365));
    final byNorm = <String, List<CalendarEvent>>{};
    for (final ev in rawEvents) {
      if (ev.isDeleted || ev.startAt.isBefore(cutoff)) continue;
      final norm = normalizeTitle(ev.title);
      if (norm.isEmpty || !norm.contains(q) || norm == q && rawEvents.length == 1) {
        if (!norm.contains(q)) continue;
      }
      byNorm.putIfAbsent(norm, () => []).add(ev);
    }

    final suggestions = <AutocompleteTemplateSuggestion>[];
    for (final entry in byNorm.entries) {
      final list = [...entry.value]..sort((a, b) => a.startAt.compareTo(b.startAt));
      final latest = list.last;
      final dur = latest.endAt.difference(latest.startAt).inMinutes.clamp(15, 1440);
      final distinct = _deduplicateByDay(list);
      final detected = distinct.length >= 2 ? _detectShortOrMediumCycle(distinct) : null;

      suggestions.add(
        AutocompleteTemplateSuggestion(
          title: latest.title,
          categoryId: latest.categoryId,
          calendarId: latest.calendarId,
          isAllDay: latest.isAllDay,
          startHour: latest.startAt.hour,
          startMinute: latest.startAt.minute,
          durationMinutes: dur,
          locationName: latest.locationName,
          reminderMinutes: latest.reminderMinutes,
          suggestedRrule: latest.rrule ?? detected?.suggestedRrule,
          count: list.length,
        ),
      );
    }

    suggestions.sort((a, b) => b.count.compareTo(a.count));
    return suggestions.take(4).toList();
  }

  static List<CalendarEvent> _deduplicateByDay(List<CalendarEvent> sorted) {
    final map = <String, CalendarEvent>{};
    for (final ev in sorted) {
      map[_fmtDay(ev.startDateOnly)] = ev;
    }
    return map.values.toList()..sort((a, b) => a.startDateOnly.compareTo(b.startDateOnly));
  }

  static _DetectedCycle? _detectShortOrMediumCycle(List<CalendarEvent> distinct) {
    if (distinct.length < 2) return null;
    final gaps = <int>[];
    for (int i = 1; i < distinct.length; i++) {
      final g = distinct[i].startDateOnly.difference(distinct[i - 1].startDateOnly).inDays;
      if (g >= 3) gaps.add(g);
    }
    if (gaps.isEmpty) return null;

    final last = distinct.last;
    final weekdayName = DateFormat('E', 'ko_KR').format(last.startDateOnly);

    // 1) 매주 같은 요일 (6~8일 간격)
    if (gaps.every((g) => g >= 6 && g <= 8)) {
      return _DetectedCycle(
        anchorEvent: last,
        averageIntervalDays: 7,
        reasonBadge: '매주 $weekdayName요일 반복 패턴 (${distinct.length}회)',
        suggestedRrule: 'FREQ=WEEKLY',
        nextDateFrom: (d) => d.add(const Duration(days: 7)),
      );
    }

    // 2) 격주 같은 요일 (13~15일 간격)
    if (gaps.every((g) => g >= 13 && g <= 15)) {
      return _DetectedCycle(
        anchorEvent: last,
        averageIntervalDays: 14,
        reasonBadge: '격주 $weekdayName요일 패턴 (${distinct.length}회)',
        suggestedRrule: 'FREQ=WEEKLY;INTERVAL=2',
        nextDateFrom: (d) => d.add(const Duration(days: 14)),
      );
    }

    // 3) 매월 같은 날짜 (27~32일 간격 & 일자 오차 <= 1일)
    final sameDom = distinct.every((e) => (e.startDateOnly.day - last.startDateOnly.day).abs() <= 1);
    if (sameDom && gaps.every((g) => g >= 27 && g <= 32)) {
      final targetDom = last.startDateOnly.day;
      return _DetectedCycle(
        anchorEvent: last,
        averageIntervalDays: 30.4,
        reasonBadge: '매월 $targetDom일 패턴 (${distinct.length}회)',
        suggestedRrule: 'FREQ=MONTHLY',
        nextDateFrom: (d) {
          final nextMonthLastDay = DateTime(d.year, d.month + 2, 0).day;
          return DateTime(d.year, d.month + 1, targetDom.clamp(1, nextMonthLastDay));
        },
      );
    }

    // 4) 생활 주기 (21~65일 간격, 최대 편차 8일 이내 — 예: 미용실, 병원 정기 방문)
    final minG = gaps.reduce((a, b) => a < b ? a : b);
    final maxG = gaps.reduce((a, b) => a > b ? a : b);
    if (minG >= 21 && maxG <= 65 && (maxG - minG) <= 8) {
      final avg = (gaps.reduce((a, b) => a + b) / gaps.length).round();
      return _DetectedCycle(
        anchorEvent: last,
        averageIntervalDays: avg.toDouble(),
        reasonBadge: '약 $avg일 주기 패턴 (${distinct.length}회)',
        suggestedRrule: null,
        nextDateFrom: (d) => d.add(Duration(days: avg)),
      );
    }

    return null;
  }

  static _DetectedCycle? _detectAnnualCycle(List<CalendarEvent> distinct) {
    if (distinct.length < 2) return null;
    final last = distinct.last;
    final sameMonthDay = distinct.every(
      (e) => e.startDateOnly.month == last.startDateOnly.month && e.startDateOnly.day == last.startDateOnly.day,
    );
    if (!sameMonthDay) return null;

    final gaps = <int>[];
    for (int i = 1; i < distinct.length; i++) {
      gaps.add(distinct[i].startDateOnly.difference(distinct[i - 1].startDateOnly).inDays);
    }
    if (gaps.isEmpty || !gaps.every((g) => g >= 360 && g <= 370)) return null;

    return _DetectedCycle(
      anchorEvent: last,
      averageIntervalDays: 365.25,
      reasonBadge: '매년 ${last.startDateOnly.month}월 ${last.startDateOnly.day}일 패턴',
      suggestedRrule: 'FREQ=YEARLY',
      nextDateFrom: (d) => DateTime(d.year + 1, last.startDateOnly.month, last.startDateOnly.day),
    );
  }

  static bool _existsSameTitleNear(
    List<CalendarEvent> events, {
    required String normTitle,
    required DateTime targetDay,
    required int toleranceDays,
  }) {
    for (final ev in events) {
      if (ev.isDeleted) continue;
      if (normalizeTitle(ev.title) != normTitle) continue;
      final diff = ev.startDateOnly.difference(targetDay).inDays.abs();
      if (diff <= toleranceDays) return true;
    }
    return false;
  }

  static DateTime? _findFreeOneHourSlot({
    required DateTime day,
    required DateTime referenceNow,
    required List<CalendarEvent> existingEvents,
    List<int> preferredHours = const [10, 14, 16, 19],
  }) {
    final isToday = day.year == referenceNow.year &&
        day.month == referenceNow.month &&
        day.day == referenceNow.day;

    for (final h in preferredHours) {
      if (isToday && h <= referenceNow.hour) continue;
      final start = DateTime(day.year, day.month, day.day, h, 0);
      final end = start.add(const Duration(hours: 1));
      final conflicts = CalendarLayoutEngine.findConflicts(
        startAt: start,
        endAt: end,
        isAllDay: false,
        existingEvents: existingEvents,
      );
      if (conflicts.isEmpty) return start;
    }
    return null;
  }

  static bool _isOffDay(DateTime d) {
    if (d.weekday == DateTime.saturday || d.weekday == DateTime.sunday) return true;
    return CalendarLayoutEngine.getKoreanHoliday(d) != null;
  }
}

class _DetectedCycle {
  final CalendarEvent anchorEvent;
  final double averageIntervalDays;
  final String reasonBadge;
  final String? suggestedRrule;
  final DateTime Function(DateTime) nextDateFrom;

  const _DetectedCycle({
    required this.anchorEvent,
    required this.averageIntervalDays,
    required this.reasonBadge,
    required this.suggestedRrule,
    required this.nextDateFrom,
  });
}
