import 'package:material_ui/material_ui.dart';

/// 프로젝트 성격 분류 (학습/시험 + 운동/독서/업무 루틴 모두 지원)
enum TrackerCategory {
  study,
  fitness,
  reading,
  workHabit,
}

extension TrackerCategoryLabel on TrackerCategory {
  String get labelKo {
    switch (this) {
      case TrackerCategory.study:
        return '학습 · 시험';
      case TrackerCategory.fitness:
        return '운동 · 건강';
      case TrackerCategory.reading:
        return '독서 · 취미';
      case TrackerCategory.workHabit:
        return '업무 · 루틴';
    }
  }

  String get labelEn {
    switch (this) {
      case TrackerCategory.study:
        return 'Study · Exam';
      case TrackerCategory.fitness:
        return 'Fitness · Health';
      case TrackerCategory.reading:
        return 'Reading · Hobby';
      case TrackerCategory.workHabit:
        return 'Work · Routine';
    }
  }

  String get itemNounKo {
    switch (this) {
      case TrackerCategory.study:
        return '과목 / 학습 항목';
      case TrackerCategory.fitness:
        return '운동 / 건강 루틴';
      case TrackerCategory.reading:
        return '독서 / 취미 항목';
      case TrackerCategory.workHabit:
        return '업무 / 루틴 항목';
    }
  }

  IconData get icon {
    switch (this) {
      case TrackerCategory.study:
        return Icons.menu_book_rounded;
      case TrackerCategory.fitness:
        return Icons.fitness_center_rounded;
      case TrackerCategory.reading:
        return Icons.auto_stories_rounded;
      case TrackerCategory.workHabit:
        return Icons.track_changes_rounded;
    }
  }
}

/// 3단계 달성 체크 상태 (미완료 -> 완료 -> 부분 달성)
enum TrackerCheckStatus {
  none,
  done,
  partial,
}

extension TrackerCheckStatusExt on TrackerCheckStatus {
  TrackerCheckStatus get next {
    switch (this) {
      case TrackerCheckStatus.none:
        return TrackerCheckStatus.done;
      case TrackerCheckStatus.done:
        return TrackerCheckStatus.partial;
      case TrackerCheckStatus.partial:
        return TrackerCheckStatus.none;
    }
  }

  double get score {
    switch (this) {
      case TrackerCheckStatus.none:
        return 0.0;
      case TrackerCheckStatus.done:
        return 1.0;
      case TrackerCheckStatus.partial:
        return 0.5;
    }
  }

  String get labelKo {
    switch (this) {
      case TrackerCheckStatus.none:
        return '미완료';
      case TrackerCheckStatus.done:
        return '완료';
      case TrackerCheckStatus.partial:
        return '부분 달성';
    }
  }

  String get labelEn {
    switch (this) {
      case TrackerCheckStatus.none:
        return 'Not Done';
      case TrackerCheckStatus.done:
        return 'Done';
      case TrackerCheckStatus.partial:
        return 'Partial';
    }
  }
}

/// 날짜별 체크 + 간단 메모 + 포모도로 누적 집중 시간(분)
class TrackerDayRecord {
  final TrackerCheckStatus status;
  final String? note;
  final int focusMinutes;

  const TrackerDayRecord({
    this.status = TrackerCheckStatus.none,
    this.note,
    this.focusMinutes = 0,
  });

  TrackerDayRecord copyWith({
    TrackerCheckStatus? status,
    String? note,
    bool clearNote = false,
    int? focusMinutes,
  }) {
    return TrackerDayRecord(
      status: status ?? this.status,
      note: clearNote ? null : (note ?? this.note),
      focusMinutes: focusMinutes ?? this.focusMinutes,
    );
  }

  Map<String, dynamic> toJson() => {
        'status': status.name,
        if (note != null && note!.isNotEmpty) 'note': note,
        if (focusMinutes > 0) 'focusMinutes': focusMinutes,
      };

  factory TrackerDayRecord.fromJson(Map<String, dynamic> json) => TrackerDayRecord(
        status: TrackerCheckStatus.values.firstWhere(
          (e) => e.name == json['status'],
          orElse: () => TrackerCheckStatus.none,
        ),
        note: json['note'] as String?,
        focusMinutes: (json['focusMinutes'] as num?)?.toInt() ?? 0,
      );
}

/// 세로축에 배치되는 개별 과목/행동/루틴 항목
class TrackerTaskItem {
  final String id;
  final String title;
  final DateTime startDate; // 날짜 기준 시작일 (시간 무관)
  final DateTime endDate; // 날짜 기준 종료일
  /// 반복 요일 (1=월 .. 7=일). 비어 있으면 매일(1..7)로 간주
  final Set<int> repeatWeekdays;
  final int colorValue;
  /// key: 'yyyy-MM-dd'
  final Map<String, TrackerDayRecord> records;

  const TrackerTaskItem({
    required this.id,
    required this.title,
    required this.startDate,
    required this.endDate,
    this.repeatWeekdays = const {1, 2, 3, 4, 5, 6, 7},
    required this.colorValue,
    this.records = const {},
  });

  Color get color => Color(colorValue);

  DateTime get startDateOnly => DateTime(startDate.year, startDate.month, startDate.day);
  DateTime get endDateOnly => DateTime(endDate.year, endDate.month, endDate.day);

  /// 특정 날짜가 이 항목의 기간(startDate~endDate) 및 반복 요일에 해당하는지 판별
  bool isScheduledOn(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    if (d.isBefore(startDateOnly) || d.isAfter(endDateOnly)) return false;
    final days = repeatWeekdays.isEmpty ? const {1, 2, 3, 4, 5, 6, 7} : repeatWeekdays;
    return days.contains(d.weekday);
  }

  TrackerDayRecord recordOn(DateTime date) {
    return records[formatTrackerDateKey(date)] ?? const TrackerDayRecord();
  }

  /// 기준일(referenceDate, 기본 오늘)까지 도래한 예정 일수 대비 달성률(0.0 ~ 1.0)
  double progressRate({DateTime? referenceDate}) {
    final ref = referenceDate ?? DateTime.now();
    final refOnly = DateTime(ref.year, ref.month, ref.day);
    final limit = endDateOnly.isBefore(refOnly) ? endDateOnly : refOnly;
    if (limit.isBefore(startDateOnly)) return 0.0;

    int scheduled = 0;
    double earned = 0.0;
    for (var d = startDateOnly; !d.isAfter(limit); d = DateTime(d.year, d.month, d.day + 1)) {
      if (!isScheduledOn(d)) continue;
      scheduled++;
      earned += recordOn(d).status.score;
    }
    if (scheduled == 0) return 0.0;
    return (earned / scheduled).clamp(0.0, 1.0);
  }

  /// 기준일(오늘) 기준 연속 달성 일수 (예정일 중 완료/부분달성 연속 카운트)
  int currentStreak({DateTime? referenceDate}) {
    final ref = referenceDate ?? DateTime.now();
    final refOnly = DateTime(ref.year, ref.month, ref.day);
    final cursorStart = endDateOnly.isBefore(refOnly) ? endDateOnly : refOnly;
    if (cursorStart.isBefore(startDateOnly)) return 0;

    int streak = 0;
    for (var d = cursorStart; !d.isBefore(startDateOnly); d = DateTime(d.year, d.month, d.day - 1)) {
      if (!isScheduledOn(d)) continue;
      final st = recordOn(d).status;
      if (st == TrackerCheckStatus.done || st == TrackerCheckStatus.partial) {
        streak++;
      } else {
        // 오늘 날짜가 아직 미체크여도 어제까지 이어진 연속 달성은 유지해 줌
        if (d == refOnly && streak == 0) {
          continue;
        }
        break;
      }
    }
    return streak;
  }

  /// 요약 라벨 예: "12/1~12/20 · 평일"
  String get scheduleSummaryKo {
    final s = '${startDateOnly.month}/${startDateOnly.day}';
    final e = '${endDateOnly.month}/${endDateOnly.day}';
    return '$s~$e · ${formatWeekdaysShortKo(repeatWeekdays)}';
  }

  TrackerTaskItem copyWith({
    String? title,
    DateTime? startDate,
    DateTime? endDate,
    Set<int>? repeatWeekdays,
    int? colorValue,
    Map<String, TrackerDayRecord>? records,
  }) {
    return TrackerTaskItem(
      id: id,
      title: title ?? this.title,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      repeatWeekdays: repeatWeekdays ?? this.repeatWeekdays,
      colorValue: colorValue ?? this.colorValue,
      records: records ?? this.records,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'startDate': startDateOnly.toIso8601String(),
        'endDate': endDateOnly.toIso8601String(),
        'repeatWeekdays': repeatWeekdays.toList()..sort(),
        'colorValue': colorValue,
        'records': records.map((k, v) => MapEntry(k, v.toJson())),
      };

  factory TrackerTaskItem.fromJson(Map<String, dynamic> json) {
    final rawRecords = (json['records'] as Map?) ?? const {};
    final parsedRecords = <String, TrackerDayRecord>{};
    for (final entry in rawRecords.entries) {
      if (entry.value is Map<String, dynamic>) {
        parsedRecords[entry.key.toString()] =
            TrackerDayRecord.fromJson(entry.value as Map<String, dynamic>);
      }
    }
    return TrackerTaskItem(
      id: json['id'] as String,
      title: json['title'] as String? ?? '',
      startDate: DateTime.tryParse(json['startDate'] as String? ?? '') ?? DateTime.now(),
      endDate: DateTime.tryParse(json['endDate'] as String? ?? '') ?? DateTime.now(),
      repeatWeekdays: ((json['repeatWeekdays'] as List?) ?? const [1, 2, 3, 4, 5, 6, 7])
          .map((e) => (e as num).toInt())
          .toSet(),
      colorValue: json['colorValue'] as int? ?? 0xFF2F6F55,
      records: parsedRecords,
    );
  }
}

/// 프로젝트 단위 (예: 2학기 기말고사 대비, 겨울방학 운동 루틴, 자격증 30일 챌린지)
class TrackerProject {
  final String id;
  final String? profileId; // 연결된 프로필(자녀/본인) ID, null이면 공용/개인
  final String title;
  final TrackerCategory category;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime? targetDate; // D-Day 목표일
  final List<TrackerTaskItem> items;
  final bool isArchived;
  final int updatedAtMs;

  const TrackerProject({
    required this.id,
    this.profileId,
    required this.title,
    this.category = TrackerCategory.study,
    required this.startDate,
    required this.endDate,
    this.targetDate,
    this.items = const [],
    this.isArchived = false,
    required this.updatedAtMs,
  });

  DateTime get startDateOnly => DateTime(startDate.year, startDate.month, startDate.day);
  DateTime get endDateOnly => DateTime(endDate.year, endDate.month, endDate.day);

  /// 프로젝트 전체 평균 달성률 (0.0 ~ 1.0)
  double overallProgress({DateTime? referenceDate}) {
    if (items.isEmpty) return 0.0;
    double sum = 0.0;
    for (final item in items) {
      sum += item.progressRate(referenceDate: referenceDate);
    }
    return (sum / items.length).clamp(0.0, 1.0);
  }

  /// 특정 날짜(기본 오늘) 프로젝트 전체 누적 집중 시간(분)
  int totalFocusMinutesOn({DateTime? referenceDate}) {
    final date = referenceDate ?? DateTime.now();
    int total = 0;
    for (final item in items) {
      total += item.recordOn(date).focusMinutes;
    }
    return total;
  }

  /// 목표일(targetDate ?? endDate) 기준 D-Day 라벨
  String dDayLabel({DateTime? referenceDate}) {
    final ref = referenceDate ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final goal = targetDate != null
        ? DateTime(targetDate!.year, targetDate!.month, targetDate!.day)
        : endDateOnly;
    final diff = goal.difference(today).inDays;
    if (diff == 0) return 'D-Day';
    if (diff > 0) return 'D-$diff';
    return 'D+${-diff}';
  }

  TrackerProject copyWith({
    String? profileId,
    bool clearProfileId = false,
    String? title,
    TrackerCategory? category,
    DateTime? startDate,
    DateTime? endDate,
    DateTime? targetDate,
    bool clearTargetDate = false,
    List<TrackerTaskItem>? items,
    bool? isArchived,
    int? updatedAtMs,
  }) {
    return TrackerProject(
      id: id,
      profileId: clearProfileId ? null : (profileId ?? this.profileId),
      title: title ?? this.title,
      category: category ?? this.category,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
      items: items ?? this.items,
      isArchived: isArchived ?? this.isArchived,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'profileId': profileId,
        'title': title,
        'category': category.name,
        'startDate': startDateOnly.toIso8601String(),
        'endDate': endDateOnly.toIso8601String(),
        'targetDate': targetDate?.toIso8601String(),
        'items': items.map((i) => i.toJson()).toList(),
        'isArchived': isArchived,
        'updatedAtMs': updatedAtMs,
      };

  factory TrackerProject.fromJson(Map<String, dynamic> json) => TrackerProject(
        id: json['id'] as String,
        profileId: json['profileId'] as String?,
        title: json['title'] as String? ?? '',
        category: TrackerCategory.values.firstWhere(
          (e) => e.name == json['category'],
          orElse: () => TrackerCategory.study,
        ),
        startDate: DateTime.tryParse(json['startDate'] as String? ?? '') ?? DateTime.now(),
        endDate: DateTime.tryParse(json['endDate'] as String? ?? '') ?? DateTime.now(),
        targetDate: json['targetDate'] != null ? DateTime.tryParse(json['targetDate'] as String) : null,
        items: ((json['items'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TrackerTaskItem.fromJson)
            .toList(),
        isArchived: json['isArchived'] as bool? ?? false,
        updatedAtMs: json['updatedAtMs'] as int? ?? 0,
      );
}

String formatTrackerDateKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String formatWeekdaysShortKo(Set<int> weekdays) {
  final days = weekdays.isEmpty ? const {1, 2, 3, 4, 5, 6, 7} : weekdays;
  if (days.length == 7) return '매일';
  if (days.length == 5 && !days.contains(6) && !days.contains(7)) return '평일';
  if (days.length == 2 && days.contains(6) && days.contains(7)) return '주말';
  const names = ['월', '화', '수', '목', '금', '토', '일'];
  final sorted = days.toList()..sort();
  return sorted.where((w) => w >= 1 && w <= 7).map((w) => names[w - 1]).join('·');
}

/// 포모도로 집중 시간(분)을 한글 표기("1시간 25분", "25분")로 변환하는 공용 도메인 헬퍼
String formatFocusMinutesKo(int minutes) {
  if (minutes <= 0) return '0분';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h > 0 && m > 0) return '$h시간 $m분';
  if (h > 0) return '$h시간';
  return '$m분';
}
