import '../models/calendar_models.dart';
import '../models/timetable_models.dart';

/// 주간 요약 카드 대상 범위 (전체 가족 / 사용자 본인 / 특정 프로필)
enum WeeklySummaryScope {
  allFamily,
  selfOnly,
  profile,
}

/// 주간 가족/팀 요약 1장 카드 생성 옵션 (순수 도메인)
class WeeklySummaryOptions {
  final DateTime referenceDate;
  final WeeklySummaryScope scope;
  final String? profileId; // scope == profile 일 때 대상 프로필 ID
  final bool includeTimetable;
  final bool includeTodoAndSupplies;
  final bool hideExpenseAmounts;

  const WeeklySummaryOptions({
    required this.referenceDate,
    this.scope = WeeklySummaryScope.allFamily,
    this.profileId,
    this.includeTimetable = true,
    this.includeTodoAndSupplies = true,
    this.hideExpenseAmounts = true,
  });

  /// 하위 호환: profileId가 지정된 경우 자동으로 profile 스코프로 해석
  WeeklySummaryScope get effectiveScope {
    if (scope == WeeklySummaryScope.selfOnly) return WeeklySummaryScope.selfOnly;
    if (profileId != null && profileId!.isNotEmpty) return WeeklySummaryScope.profile;
    return scope;
  }
}

class WeeklySummaryLine {
  final String timeLabel;
  final String title;
  final String kind; // 'event' | 'todo' | 'timetable'
  final bool isMustKeep;
  final bool isDday;
  final int colorValue;
  final int startMinutes; // -1 = 종일/할 일(최상단), 0~1439 = 시간순 정렬용
  final int endMinutes;
  final String? ownerLabel; // 프로필명(첫째·둘째) 또는 카테고리명(가족·개인)
  final int ownerColorValue;

  const WeeklySummaryLine({
    required this.timeLabel,
    required this.title,
    required this.kind,
    this.isMustKeep = false,
    this.isDday = false,
    this.colorValue = 0xFF2F6F55,
    this.startMinutes = -1,
    this.endMinutes = -1,
    this.ownerLabel,
    this.ownerColorValue = 0xFF2F6F55,
  });
}

class WeeklySummaryDayData {
  final DateTime date;
  final List<WeeklySummaryLine> lines;

  const WeeklySummaryDayData({
    required this.date,
    required this.lines,
  });
}

class WeeklySummaryData {
  final DateTime weekStart; // 월요일
  final DateTime weekEnd; // 일요일
  final List<WeeklySummaryDayData> days;
  final int totalEvents;
  final int totalTodos;
  final int mustKeepCount;
  final String? featuredDdayTitle;
  final String? featuredDdayLabel;
  final List<String> suppliesHighlights;

  const WeeklySummaryData({
    required this.weekStart,
    required this.weekEnd,
    required this.days,
    required this.totalEvents,
    required this.totalTodos,
    required this.mustKeepCount,
    this.featuredDdayTitle,
    this.featuredDdayLabel,
    this.suppliesHighlights = const [],
  });

  /// 카톡/문자 텍스트 공유용 깔끔한 1주 요약 문자열
  String toPlainTextSummary({String headerTitle = '이번 주 일정 브리핑'}) {
    const wdNames = ['월', '화', '수', '목', '금', '토', '일'];
    final buf = StringBuffer();
    buf.writeln(
      '📅 $headerTitle (${weekStart.month}/${weekStart.day}~${weekEnd.month}/${weekEnd.day})',
    );
    if (featuredDdayTitle != null && featuredDdayLabel != null) {
      buf.writeln('🚩 $featuredDdayTitle ($featuredDdayLabel)');
    }
    buf.writeln('');
    for (final day in days) {
      if (day.lines.isEmpty) continue;
      final wd = wdNames[day.date.weekday - 1];
      buf.writeln('• ${day.date.month}/${day.date.day}($wd)');
      for (final line in day.lines) {
        final star = line.isMustKeep ? '★ ' : '';
        final owner = (line.ownerLabel != null && line.ownerLabel!.isNotEmpty)
            ? '[${line.ownerLabel}] '
            : '';
        buf.writeln('  - [${line.timeLabel}] $owner$star${line.title}');
      }
    }
    if (suppliesHighlights.isNotEmpty) {
      buf.writeln('');
      buf.writeln('🎒 준비물·체크: ${suppliesHighlights.take(4).join(' / ')}');
    }
    buf.write('\n— ShareCal 주간 공유 카드');
    return buf.toString();
  }
}

/// 이번 주(월~일) 가족/팀 요약 카드 데이터 생성 엔진 (순수 Dart)
class WeeklySummaryCardEngine {
  static WeeklySummaryData build({
    required WeeklySummaryOptions options,
    required List<CalendarEvent> events,
    required List<TodoItem> todos,
    List<SchoolTimetable> activeTimetables = const [],
    List<CalendarCategory> categories = const [],
    List<FamilyProfile> profiles = const [],
  }) {
    final ref = DateTime(
      options.referenceDate.year,
      options.referenceDate.month,
      options.referenceDate.day,
    );
    final monday = DateTime(ref.year, ref.month, ref.day - (ref.weekday - 1));
    final sunday = DateTime(monday.year, monday.month, monday.day + 6);
    final catColorMap = {for (final c in categories) c.id: c.colorValue};
    final catNameMap = {for (final c in categories) c.id: c.name};
    final profileMap = {for (final p in profiles) p.id: p};

    final effectiveScope = options.effectiveScope;
    final selectedProfile = options.profileId != null ? profileMap[options.profileId] : null;
    final otherProfileNames = profiles
        .where((p) => p.name.trim().isNotEmpty)
        .map((p) => p.name.trim().toLowerCase())
        .toList();

    bool matchesProfileText(String? title, String? extra, String profileName) {
      final needle = profileName.trim().toLowerCase();
      if (needle.isEmpty) return false;
      final hay = '${title ?? ''} ${extra ?? ''}'.toLowerCase();
      return hay.contains(needle);
    }

    bool matchesEventScope(CalendarEvent ev) {
      switch (effectiveScope) {
        case WeeklySummaryScope.allFamily:
          return true;
        case WeeklySummaryScope.selfOnly:
          // 프로필에 등록된 가족 인원 이름이 명시된 일정은 본인 전용 뷰에서 제외
          final hay = '${ev.title} ${ev.description ?? ''}'.toLowerCase();
          for (final name in otherProfileNames) {
            if (hay.contains(name)) return false;
          }
          return true;
        case WeeklySummaryScope.profile:
          if (selectedProfile == null) return false;
          return matchesProfileText(ev.title, ev.description, selectedProfile.name);
      }
    }

    bool matchesTodoScope(TodoItem td) {
      switch (effectiveScope) {
        case WeeklySummaryScope.allFamily:
          return true;
        case WeeklySummaryScope.selfOnly:
          final hay = '${td.title} ${td.memo ?? ''}'.toLowerCase();
          for (final name in otherProfileNames) {
            if (hay.contains(name)) return false;
          }
          return true;
        case WeeklySummaryScope.profile:
          if (selectedProfile == null) return false;
          return matchesProfileText(td.title, td.memo, selectedProfile.name);
      }
    }

    final relevantTimetables = !options.includeTimetable
        ? const <SchoolTimetable>[]
        : (effectiveScope == WeeklySummaryScope.selfOnly
            ? const <SchoolTimetable>[]
            : (effectiveScope == WeeklySummaryScope.profile
                ? activeTimetables
                    .where((t) => t.profileId == options.profileId)
                    .toList()
                : activeTimetables));

    final scopedEvents = events
        .where((ev) => !ev.isDeleted && !ev.isCancelled && matchesEventScope(ev))
        .toList();
    final scopedTodos = todos
        .where((t) => !t.isDeleted && !t.isCompleted && !t.isFreeMemo && matchesTodoScope(t))
        .toList();

    final seenEventIds = <String>{};
    final seenMustKeepIds = <String>{};
    int totalTodos = 0;
    final suppliesSet = <String>{};
    CalendarEvent? nearestDday;
    int nearestDdayDiff = 9999;

    for (final ev in scopedEvents) {
      if (ev.showDday) {
        final diff = ev.startDateOnly.difference(ref).inDays;
        if (diff >= 0 && diff < nearestDdayDiff) {
          nearestDdayDiff = diff;
          nearestDday = ev;
        }
      }
    }

    final days = <WeeklySummaryDayData>[];
    for (int i = 0; i < 7; i++) {
      final day = DateTime(monday.year, monday.month, monday.day + i);
      final lines = <WeeklySummaryLine>[];

      // 1) 일정 (선택 스코프에 일치하고 취소되지 않은 일정만 포함)
      final dayEvents = scopedEvents
          .where((e) =>
              !e.startDateOnly.isAfter(day) &&
              !e.endDateOnly.isBefore(day))
          .toList();

      for (final ev in dayEvents) {
        seenEventIds.add(ev.id);
        if (ev.isMustKeep) seenMustKeepIds.add('ev_${ev.id}');
        final timeLabel = ev.isAllDay
            ? '종일'
            : '${ev.startAt.hour.toString().padLeft(2, '0')}:${ev.startAt.minute.toString().padLeft(2, '0')}';
        final sMin = ev.isAllDay ? -1 : (ev.startAt.hour * 60 + ev.startAt.minute);
        final rawEnd = ev.isAllDay ? -1 : (ev.endAt.hour * 60 + ev.endAt.minute);
        final eMin = ev.isAllDay ? -1 : (rawEnd <= sMin ? sMin + 60 : rawEnd);
        final catColor = catColorMap[ev.categoryId] ?? 0xFF2F6F55;
        lines.add(
          WeeklySummaryLine(
            timeLabel: timeLabel,
            title: ev.title,
            kind: 'event',
            isMustKeep: ev.isMustKeep,
            isDday: ev.showDday,
            colorValue: catColor,
            startMinutes: sMin,
            endMinutes: eMin,
            ownerLabel: catNameMap[ev.categoryId] ?? '일정',
            ownerColorValue: catColor,
          ),
        );
      }

      // 2) 시간표 (프로필 이름 + 준비물 포함)
      for (final tt in relevantTimetables) {
        final prof = profileMap[tt.profileId];
        final entries = tt.entries
            .where((e) => e.weekday == day.weekday)
            .toList()
          ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
        for (final entry in entries) {
          if (options.includeTodoAndSupplies &&
              (entry.suppliesNote ?? '').trim().isNotEmpty) {
            suppliesSet.add('${entry.subject}: ${entry.suppliesNote!.trim()}');
          }
          // 학원/방과후 등 방과 후 항목(14:00 이후) 또는 준비물 있는 수업만 요약 카드에 포함해 과밀 방지
          if (entry.startMinutes >= 14 * 60 ||
              (entry.suppliesNote ?? '').trim().isNotEmpty) {
            lines.add(
              WeeklySummaryLine(
                timeLabel: _formatMinutes(entry.startMinutes),
                title: entry.subject,
                kind: 'timetable',
                colorValue: entry.colorValue,
                startMinutes: entry.startMinutes,
                endMinutes: entry.endMinutes,
                ownerLabel: prof?.name ?? tt.title,
                ownerColorValue: prof?.colorValue ?? entry.colorValue,
              ),
            );
          }
        }
      }

      // 3) 마감 할 일 (선택 스코프 일치 항목만 포함)
      if (options.includeTodoAndSupplies) {
        final dayTodos = scopedTodos
            .where((t) => t.dueDateOnly == day)
            .toList();
        for (final td in dayTodos) {
          totalTodos++;
          if (td.isMustKeep) seenMustKeepIds.add('td_${td.id}');
          final amountSuffix =
              (!options.hideExpenseAmounts && td.amountWon != null && td.amountWon! > 0)
                  ? ' (${_formatWon(td.amountWon!)})'
                  : '';
          lines.add(
            WeeklySummaryLine(
              timeLabel: td.dueTime ?? '할 일',
              title: '${td.title}$amountSuffix',
              kind: 'todo',
              isMustKeep: td.isMustKeep,
              colorValue: 0xFFC28B2C,
              startMinutes: -2, // 할 일은 가장 상단 우선
              endMinutes: -2,
              ownerLabel: '할 일',
              ownerColorValue: 0xFFC28B2C,
            ),
          );
        }
      }

      // 4) 요일 내 엄격 시간순 정렬 (할 일 -> 종일 -> 00:00~23:59)
      lines.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

      days.add(WeeklySummaryDayData(date: day, lines: lines));
    }

    String? ddayLabel;
    if (nearestDday != null) {
      ddayLabel = nearestDdayDiff == 0 ? 'D-Day' : 'D-$nearestDdayDiff';
    }

    return WeeklySummaryData(
      weekStart: monday,
      weekEnd: sunday,
      days: days,
      totalEvents: seenEventIds.length,
      totalTodos: totalTodos,
      mustKeepCount: seenMustKeepIds.length,
      featuredDdayTitle: nearestDday?.title,
      featuredDdayLabel: ddayLabel,
      suppliesHighlights: suppliesSet.toList(),
    );
  }

  static String _formatMinutes(int totalMin) {
    final h = (totalMin ~/ 60).clamp(0, 23).toString().padLeft(2, '0');
    final m = (totalMin % 60).clamp(0, 59).toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String _formatWon(int won) {
    final s = won.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return '${buf.toString()}원';
  }
}
