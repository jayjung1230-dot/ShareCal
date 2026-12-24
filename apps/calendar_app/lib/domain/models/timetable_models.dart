import 'package:material_ui/material_ui.dart';
import 'profile_models.dart';

export 'profile_models.dart';

/// 하위 호환성 유지용 별칭 (공용 도메인 모델은 FamilyProfile)
typedef TimetableProfile = FamilyProfile;

enum TimetableTermType {
  regular,
  seasonal,
  vacation,
}

extension TimetableTermTypeLabel on TimetableTermType {
  String get labelKo {
    switch (this) {
      case TimetableTermType.regular:
        return '정규 학기';
      case TimetableTermType.seasonal:
        return '계절학기';
      case TimetableTermType.vacation:
        return '방학 특강';
    }
  }

  String get labelEn {
    switch (this) {
      case TimetableTermType.regular:
        return 'Regular';
      case TimetableTermType.seasonal:
        return 'Seasonal';
      case TimetableTermType.vacation:
        return 'Vacation';
    }
  }
}

enum TimetableEntryKind {
  regularClass,
  afterSchool,
  academy,
  club,
}

extension TimetableEntryKindLabel on TimetableEntryKind {
  String get labelKo {
    switch (this) {
      case TimetableEntryKind.regularClass:
        return '정규 수업';
      case TimetableEntryKind.afterSchool:
        return '방과후';
      case TimetableEntryKind.academy:
        return '학원·과외';
      case TimetableEntryKind.club:
        return '동아리·활동';
    }
  }

  String get labelEn {
    switch (this) {
      case TimetableEntryKind.regularClass:
        return 'Class';
      case TimetableEntryKind.afterSchool:
        return 'After-School';
      case TimetableEntryKind.academy:
        return 'Academy';
      case TimetableEntryKind.club:
        return 'Club';
    }
  }

  bool get isExtraActivity => this != TimetableEntryKind.regularClass;
}

/// 개별 수업 / 방과후 / 학원 블록
class TimetableEntry {
  final String id;
  final int weekday; // 1=월, 2=화, 3=수, 4=목, 5=금, 6=토, 7=일
  final int startMinutes; // 00:00 기준 분 (예: 09:00 = 540)
  final int endMinutes;
  final int? periodNumber; // 정규 교시 번호 (1~9), 방과후/자유시간은 null 가능
  final String subject;
  final String? teacher;
  final String? room;
  final String? suppliesNote; // 준비물 / 과제 메모
  final TimetableEntryKind kind;
  final int colorValue;

  const TimetableEntry({
    required this.id,
    required this.weekday,
    required this.startMinutes,
    required this.endMinutes,
    this.periodNumber,
    required this.subject,
    this.teacher,
    this.room,
    this.suppliesNote,
    this.kind = TimetableEntryKind.regularClass,
    required this.colorValue,
  });

  Color get color => Color(colorValue);

  TimetableEntry copyWith({
    int? weekday,
    int? startMinutes,
    int? endMinutes,
    int? periodNumber,
    bool clearPeriodNumber = false,
    String? subject,
    String? teacher,
    String? room,
    String? suppliesNote,
    TimetableEntryKind? kind,
    int? colorValue,
  }) {
    return TimetableEntry(
      id: id,
      weekday: weekday ?? this.weekday,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      periodNumber: clearPeriodNumber ? null : (periodNumber ?? this.periodNumber),
      subject: subject ?? this.subject,
      teacher: teacher ?? this.teacher,
      room: room ?? this.room,
      suppliesNote: suppliesNote ?? this.suppliesNote,
      kind: kind ?? this.kind,
      colorValue: colorValue ?? this.colorValue,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'weekday': weekday,
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
        'periodNumber': periodNumber,
        'subject': subject,
        'teacher': teacher,
        'room': room,
        'suppliesNote': suppliesNote,
        'kind': kind.name,
        'colorValue': colorValue,
      };

  factory TimetableEntry.fromJson(Map<String, dynamic> json) => TimetableEntry(
        id: json['id'] as String,
        weekday: json['weekday'] as int? ?? 1,
        startMinutes: json['startMinutes'] as int? ?? 540,
        endMinutes: json['endMinutes'] as int? ?? 580,
        periodNumber: json['periodNumber'] as int?,
        subject: json['subject'] as String? ?? '',
        teacher: json['teacher'] as String?,
        room: json['room'] as String?,
        suppliesNote: json['suppliesNote'] as String?,
        kind: TimetableEntryKind.values.firstWhere(
          (e) => e.name == json['kind'],
          orElse: () => TimetableEntryKind.regularClass,
        ),
        colorValue: json['colorValue'] as int? ?? 0xFF2F6F55,
      );
}

/// 교시별 계산된 시작/종료 시각 슬롯
class PeriodTimeSlot {
  final int periodNumber;
  final int startMinutes;
  final int endMinutes;
  const PeriodTimeSlot({
    required this.periodNumber,
    required this.startMinutes,
    required this.endMinutes,
  });

  String get rangeLabel => '${formatMinutesOfDay(startMinutes)}~${formatMinutesOfDay(endMinutes)}';
}

/// 프로필별 학기/계절학기 시간표 아카이브 단위 (과거 시간표 영구 보관)
class SchoolTimetable {
  final String id;
  final String profileId;
  final String title; // 예: 2026년 2학기, 2026년 여름 계절학기
  final TimetableTermType termType;
  final SchoolLevel schoolLevel;
  final int firstPeriodStartMinutes;
  final int periodCount;
  final int lunchAfterPeriod;
  final int lunchMinutes;
  final DateTime? startDate;
  final DateTime? endDate;
  final List<TimetableEntry> entries;
  final bool isActive;
  final int updatedAtMs;

  const SchoolTimetable({
    required this.id,
    required this.profileId,
    required this.title,
    this.termType = TimetableTermType.regular,
    required this.schoolLevel,
    required this.firstPeriodStartMinutes,
    required this.periodCount,
    required this.lunchAfterPeriod,
    required this.lunchMinutes,
    this.startDate,
    this.endDate,
    this.entries = const [],
    this.isActive = true,
    required this.updatedAtMs,
  });

  /// 현재 시간표의 1교시~N교시 자동 계산 시정표
  List<PeriodTimeSlot> computePeriodSlots() {
    final slots = <PeriodTimeSlot>[];
    var cursor = firstPeriodStartMinutes;
    final dur = schoolLevel.periodMinutes;
    final brk = schoolLevel.breakMinutes;
    for (int p = 1; p <= periodCount; p++) {
      final start = cursor;
      final end = start + dur;
      slots.add(PeriodTimeSlot(periodNumber: p, startMinutes: start, endMinutes: end));
      if (lunchAfterPeriod > 0 && p == lunchAfterPeriod && lunchMinutes > 0) {
        cursor = end + lunchMinutes;
      } else {
        cursor = end + brk;
      }
    }
    return slots;
  }

  SchoolTimetable copyWith({
    String? title,
    TimetableTermType? termType,
    SchoolLevel? schoolLevel,
    int? firstPeriodStartMinutes,
    int? periodCount,
    int? lunchAfterPeriod,
    int? lunchMinutes,
    DateTime? startDate,
    DateTime? endDate,
    List<TimetableEntry>? entries,
    bool? isActive,
    int? updatedAtMs,
  }) {
    return SchoolTimetable(
      id: id,
      profileId: profileId,
      title: title ?? this.title,
      termType: termType ?? this.termType,
      schoolLevel: schoolLevel ?? this.schoolLevel,
      firstPeriodStartMinutes: firstPeriodStartMinutes ?? this.firstPeriodStartMinutes,
      periodCount: periodCount ?? this.periodCount,
      lunchAfterPeriod: lunchAfterPeriod ?? this.lunchAfterPeriod,
      lunchMinutes: lunchMinutes ?? this.lunchMinutes,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      entries: entries ?? this.entries,
      isActive: isActive ?? this.isActive,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'profileId': profileId,
        'title': title,
        'termType': termType.name,
        'schoolLevel': schoolLevel.name,
        'firstPeriodStartMinutes': firstPeriodStartMinutes,
        'periodCount': periodCount,
        'lunchAfterPeriod': lunchAfterPeriod,
        'lunchMinutes': lunchMinutes,
        'startDate': startDate?.toIso8601String(),
        'endDate': endDate?.toIso8601String(),
        'entries': entries.map((e) => e.toJson()).toList(),
        'isActive': isActive,
        'updatedAtMs': updatedAtMs,
      };

  factory SchoolTimetable.fromJson(Map<String, dynamic> json) {
    final level = SchoolLevel.values.firstWhere(
      (e) => e.name == json['schoolLevel'],
      orElse: () => SchoolLevel.elementary,
    );
    return SchoolTimetable(
      id: json['id'] as String,
      profileId: json['profileId'] as String,
      title: json['title'] as String,
      termType: TimetableTermType.values.firstWhere(
        (e) => e.name == json['termType'],
        orElse: () => TimetableTermType.regular,
      ),
      schoolLevel: level,
      firstPeriodStartMinutes: json['firstPeriodStartMinutes'] as int? ?? level.defaultStartMinutes,
      periodCount: json['periodCount'] as int? ?? level.defaultPeriodCount,
      lunchAfterPeriod: json['lunchAfterPeriod'] as int? ?? level.defaultLunchAfterPeriod,
      lunchMinutes: json['lunchMinutes'] as int? ?? level.defaultLunchMinutes,
      startDate: json['startDate'] != null ? DateTime.tryParse(json['startDate'] as String) : null,
      endDate: json['endDate'] != null ? DateTime.tryParse(json['endDate'] as String) : null,
      entries: ((json['entries'] as List?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map(TimetableEntry.fromJson)
          .toList(),
      isActive: json['isActive'] as bool? ?? true,
      updatedAtMs: json['updatedAtMs'] as int? ?? 0,
    );
  }
}

/// 모든 선택된 자녀/가족이 동시에 비어 있는 공통 빈 시간(가족 모임 가능 슬롯)
class CommonFreeSlot {
  final int weekday; // 1..5
  final int startMinutes;
  final int endMinutes;

  const CommonFreeSlot({
    required this.weekday,
    required this.startMinutes,
    required this.endMinutes,
  });

  int get durationMinutes => endMinutes - startMinutes;

  String get durationLabelKo {
    final h = durationMinutes ~/ 60;
    final m = durationMinutes % 60;
    if (h > 0 && m > 0) return '$h시간 $m분';
    if (h > 0) return '$h시간';
    return '$m분';
  }

  String get rangeLabel => '${formatMinutesOfDay(startMinutes)}~${formatMinutesOfDay(endMinutes)}';
}

String formatMinutesOfDay(int minutes) {
  final clamped = minutes.clamp(0, 24 * 60);
  final h = clamped ~/ 60;
  final m = clamped % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

/// 다자녀 시간표 중첩(오버레이) 시 공통 빈 시간 자동 계산 엔진
class TimetableFreeSlotEngine {
  /// 선택된 시간표들에서 월~금 [dayStartMin..dayEndMin] 중 모두가 비어 있는 구간(>= minDurationMin) 계산
  static List<CommonFreeSlot> findCommonFreeSlots({
    required List<SchoolTimetable> timetables,
    int dayStartMin = 9 * 60, // 09:00
    int dayEndMin = 20 * 60, // 20:00
    int minDurationMin = 60,
  }) {
    if (timetables.isEmpty) return const [];
    final results = <CommonFreeSlot>[];

    for (int wd = 1; wd <= 5; wd++) {
      final busy = <(int, int)>[];
      for (final tt in timetables) {
        for (final entry in tt.entries) {
          if (entry.weekday != wd) continue;
          final s = entry.startMinutes.clamp(dayStartMin, dayEndMin);
          final e = entry.endMinutes.clamp(dayStartMin, dayEndMin);
          if (e > s) busy.add((s, e));
        }
      }
      if (busy.isEmpty) {
        if (dayEndMin - dayStartMin >= minDurationMin) {
          results.add(CommonFreeSlot(weekday: wd, startMinutes: dayStartMin, endMinutes: dayEndMin));
        }
        continue;
      }

      busy.sort((a, b) => a.$1.compareTo(b.$1));
      final merged = <(int, int)>[busy.first];
      for (int i = 1; i < busy.length; i++) {
        final prev = merged.last;
        final cur = busy[i];
        if (cur.$1 <= prev.$2) {
          merged[merged.length - 1] = (prev.$1, cur.$2 > prev.$2 ? cur.$2 : prev.$2);
        } else {
          merged.add(cur);
        }
      }

      var cursor = dayStartMin;
      for (final interval in merged) {
        if (interval.$1 - cursor >= minDurationMin) {
          results.add(CommonFreeSlot(weekday: wd, startMinutes: cursor, endMinutes: interval.$1));
        }
        if (interval.$2 > cursor) cursor = interval.$2;
      }
      if (dayEndMin - cursor >= minDurationMin) {
        results.add(CommonFreeSlot(weekday: wd, startMinutes: cursor, endMinutes: dayEndMin));
      }
    }

    return results;
  }

  /// 특정 요일(1=월..7=일)의 가장 가까운 다음 날짜 반환 (오늘 포함)
  static DateTime nextDateForWeekday(int weekday, {DateTime? from}) {
    final base = from ?? DateTime.now();
    final today = DateTime(base.year, base.month, base.day);
    final diff = (weekday - today.weekday + 7) % 7;
    return today.add(Duration(days: diff));
  }
}
