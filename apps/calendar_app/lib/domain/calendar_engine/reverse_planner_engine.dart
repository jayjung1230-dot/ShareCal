import '../models/calendar_models.dart';
import '../models/project_tracker_models.dart';
import '../models/timetable_models.dart';

/// D-Day 역산 플래너 입력 모델 (순수 도메인)
class ReversePlanInput {
  final String title;
  final DateTime targetDate;
  final DateTime startDate;
  final TrackerCategory category;
  final String? profileId;
  final String unitPrefix;
  final int totalUnits;
  final List<String> customItems;
  final int bufferDays;
  final Set<int> excludedWeekdays; // 1=월 .. 7=일
  final bool respectBusySchedule;
  final int colorValue;

  const ReversePlanInput({
    required this.title,
    required this.targetDate,
    required this.startDate,
    this.category = TrackerCategory.study,
    this.profileId,
    this.unitPrefix = '학습',
    this.totalUnits = 10,
    this.customItems = const [],
    this.bufferDays = 1,
    this.excludedWeekdays = const {},
    this.respectBusySchedule = true,
    this.colorValue = 0xFF2F6F55,
  });

  List<String> get resolvedItemTitles {
    final cleanedCustom = customItems
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (cleanedCustom.isNotEmpty) return cleanedCustom;
    final prefix = unitPrefix.trim().isEmpty ? '단계' : unitPrefix.trim();
    final safeCount = totalUnits.clamp(1, 60);
    return List.generate(safeCount, (i) => '$prefix ${i + 1}');
  }
}

/// 날짜별 역산 배정 결과
class ReversePlanDaySlot {
  final DateTime date;
  final int busyScore;
  final List<String> assignedTitles;

  const ReversePlanDaySlot({
    required this.date,
    required this.busyScore,
    required this.assignedTitles,
  });

  String get busyLevelKo {
    if (busyScore <= 2) return '여유';
    if (busyScore <= 5) return '보통';
    return '바쁨';
  }
}

/// 역산 플래너 미리보기 초안
class ReversePlanDraft {
  final ReversePlanInput input;
  final DateTime effectiveStartDate;
  final DateTime effectiveEndDate;
  final List<ReversePlanDaySlot> days;
  final int totalItemCount;
  final bool usedFallbackIgnoreRestDays;
  final bool isSameDaySprint;
  final String? overloadWarning;

  const ReversePlanDraft({
    required this.input,
    required this.effectiveStartDate,
    required this.effectiveEndDate,
    required this.days,
    required this.totalItemCount,
    this.usedFallbackIgnoreRestDays = false,
    this.isSameDaySprint = false,
    this.overloadWarning,
  });

  /// 초안을 실제 TrackerProject + TrackerTaskItem 리스트로 변환
  TrackerProject toTrackerProject({
    required String id,
    required int updatedAtMs,
  }) {
    final palette = [
      input.colorValue,
      0xFF3B6B8C,
      0xFF3E8064,
      0xFF7D6B5D,
      0xFFC28B2C,
    ];
    final items = <TrackerTaskItem>[];
    int seq = 0;
    for (final slot in days) {
      if (slot.assignedTitles.isEmpty) continue;
      final d = DateTime(slot.date.year, slot.date.month, slot.date.day);
      for (final taskTitle in slot.assignedTitles) {
        items.add(
          TrackerTaskItem(
            id: '${id}_item_${seq + 1}',
            title: taskTitle,
            startDate: d,
            endDate: d,
            repeatWeekdays: {d.weekday},
            colorValue: palette[seq % palette.length],
          ),
        );
        seq++;
      }
    }

    final targetOnly = DateTime(
      input.targetDate.year,
      input.targetDate.month,
      input.targetDate.day,
    );
    final projectEnd = targetOnly.isBefore(effectiveStartDate)
        ? effectiveStartDate
        : targetOnly;

    return TrackerProject(
      id: id,
      profileId: input.profileId,
      title: input.title.trim().isEmpty ? 'D-Day 역산 플랜' : input.title.trim(),
      category: input.category,
      startDate: effectiveStartDate,
      endDate: projectEnd,
      targetDate: targetOnly,
      items: items,
      updatedAtMs: updatedAtMs,
    );
  }
}

/// D-Day 역산 자동 배분 엔진 (100% 순수 Dart · 온디바이스)
class ReversePlannerEngine {
  static ReversePlanDraft generateDraft({
    required ReversePlanInput input,
    List<CalendarEvent> existingEvents = const [],
    List<SchoolTimetable> activeTimetables = const [],
  }) {
    final startOnly = DateTime(
      input.startDate.year,
      input.startDate.month,
      input.startDate.day,
    );
    final targetOnly = DateTime(
      input.targetDate.year,
      input.targetDate.month,
      input.targetDate.day,
    );

    final titles = input.resolvedItemTitles;
    final totalItems = titles.length;

    // 1) 마감일이 오늘 이전이거나 오늘인 경우 -> 당일 집중 플랜
    if (!targetOnly.isAfter(startOnly)) {
      final score = _computeBusyScore(
        day: startOnly,
        existingEvents: existingEvents,
        activeTimetables: activeTimetables,
        profileId: input.profileId,
      );
      return ReversePlanDraft(
        input: input,
        effectiveStartDate: startOnly,
        effectiveEndDate: startOnly,
        days: [
          ReversePlanDaySlot(
            date: startOnly,
            busyScore: score,
            assignedTitles: titles,
          ),
        ],
        totalItemCount: totalItems,
        isSameDaySprint: true,
        overloadWarning: totalItems >= 4
            ? '목표일이 오늘이거나 이미 지나 당일 집중 플랜($totalItems개)으로 배정되었습니다.'
            : null,
      );
    }

    // 2) 버퍼일 적용 (단, 종료일이 시작일보다 앞설 수 없음)
    final safeBuffer = input.bufferDays.clamp(0, 7);
    var endOnly = DateTime(
      targetOnly.year,
      targetOnly.month,
      targetOnly.day - safeBuffer,
    );
    if (endOnly.isBefore(startOnly)) {
      endOnly = startOnly;
    }

    // 3) 가용 날짜 수집 (휴식 요일 제외)
    final allDates = <DateTime>[];
    final filteredDates = <DateTime>[];
    for (var d = startOnly;
        !d.isAfter(endOnly);
        d = DateTime(d.year, d.month, d.day + 1)) {
      allDates.add(d);
      if (!input.excludedWeekdays.contains(d.weekday)) {
        filteredDates.add(d);
      }
    }

    final usedFallback = filteredDates.isEmpty;
    final candidateDates = usedFallback ? allDates : filteredDates;

    // 4) 날짜별 바쁨 점수 계산
    final scores = <int>[
      for (final d in candidateDates)
        _computeBusyScore(
          day: d,
          existingEvents: existingEvents,
          activeTimetables: activeTimetables,
          profileId: input.profileId,
        ),
    ];

    // 5) 분량 배분 (totalItems 개를 candidateDates 에 배분)
    final counts = List<int>.filled(candidateDates.length, 0);
    if (totalItems < candidateDates.length) {
      // 가용일보다 항목이 적으면: 덜 바쁜 날 우선으로 totalItems개 날짜 선정 후 시간순 배치
      final rankedIndices = List<int>.generate(candidateDates.length, (i) => i);
      if (input.respectBusySchedule) {
        rankedIndices.sort((a, b) {
          final cmp = scores[a].compareTo(scores[b]);
          if (cmp != 0) return cmp;
          return a.compareTo(b);
        });
      } else {
        // 균등 간격 선정
        final step = candidateDates.length / totalItems;
        final picked = <int>{};
        for (int i = 0; i < totalItems; i++) {
          picked.add((i * step).floor().clamp(0, candidateDates.length - 1));
        }
        for (final idx in picked) {
          counts[idx] = 1;
        }
      }
      if (input.respectBusySchedule) {
        for (int i = 0; i < totalItems; i++) {
          counts[rankedIndices[i]] = 1;
        }
      }
    } else {
      // 항목이 가용일 이상이면: 가중치 비율 배분 + 최저 바쁨일 우선 보정
      final weights = <double>[
        for (final s in scores)
          input.respectBusySchedule ? (1.0 / (1.0 + s * 0.35)) : 1.0,
      ];
      final weightSum = weights.fold<double>(0.0, (a, b) => a + b);
      int assigned = 0;
      final remainders = <double>[];
      for (int i = 0; i < candidateDates.length; i++) {
        final exact = totalItems * (weights[i] / weightSum);
        final floored = exact.floor();
        counts[i] = floored;
        assigned += floored;
        remainders.add(exact - floored);
      }
      int left = totalItems - assigned;
      final order = List<int>.generate(candidateDates.length, (i) => i)
        ..sort((a, b) {
          final remCmp = remainders[b].compareTo(remainders[a]);
          if (remCmp != 0) return remCmp;
          final scoreCmp = scores[a].compareTo(scores[b]);
          if (scoreCmp != 0) return scoreCmp;
          return a.compareTo(b);
        });
      for (int k = 0; k < left; k++) {
        counts[order[k % order.length]] += 1;
      }
    }

    // 6) 시간순으로 타이틀 채우기
    final slots = <ReversePlanDaySlot>[];
    int cursor = 0;
    int maxPerDay = 0;
    for (int i = 0; i < candidateDates.length; i++) {
      final c = counts[i];
      if (c > maxPerDay) maxPerDay = c;
      final slice = titles.sublist(cursor, cursor + c);
      cursor += c;
      slots.add(
        ReversePlanDaySlot(
          date: candidateDates[i],
          busyScore: scores[i],
          assignedTitles: slice,
        ),
      );
    }

    final avg = totalItems / candidateDates.length;
    String? warning;
    if (usedFallback) {
      warning = '선택한 휴식 요일을 제외하면 가용일이 없어 전체 기간으로 자동 배정했습니다.';
    } else if (maxPerDay >= 4 || avg >= 3.0) {
      warning =
          '하루 최대 $maxPerDay개(평균 ${avg.toStringAsFixed(1)}개)로 다소 빡빡합니다. 버퍼일이나 총 분량을 조정해 보세요.';
    }

    return ReversePlanDraft(
      input: input,
      effectiveStartDate: startOnly,
      effectiveEndDate: endOnly,
      days: slots,
      totalItemCount: totalItems,
      usedFallbackIgnoreRestDays: usedFallback,
      overloadWarning: warning,
    );
  }

  static int _computeBusyScore({
    required DateTime day,
    required List<CalendarEvent> existingEvents,
    required List<SchoolTimetable> activeTimetables,
    String? profileId,
  }) {
    int score = 0;
    for (final ev in existingEvents) {
      if (ev.isDeleted) continue;
      if (!ev.startDateOnly.isAfter(day) && !ev.endDateOnly.isBefore(day)) {
        if (ev.isAllDay) {
          score += 1;
        } else {
          final durMin = ev.endAt.difference(ev.startAt).inMinutes;
          score += durMin >= 120 ? 3 : 2;
        }
      }
    }

    final relevantTimetables = profileId == null
        ? activeTimetables
        : activeTimetables.where((t) => t.profileId == profileId).toList();
    for (final tt in relevantTimetables) {
      for (final entry in tt.entries) {
        if (entry.weekday == day.weekday) {
          score += 1;
        }
      }
    }
    return score;
  }
}
