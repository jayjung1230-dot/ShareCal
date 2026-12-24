// 🩺 교대·유연 근무표 도메인 모델 & 근로기준법 제56조 기준 주간/연장/심야/휴일 수당 계산 엔진 (순수 Dart)

/// 1회 클릭으로 날짜에 찍는 근무 도장 프리셋 (D / E / N / OFF 등 사용자 커스텀 가능)
class ShiftTypePreset {
  final String id;
  final String code; // 예: D, E, N, OFF
  final String label; // 예: 주간, 오후, 심야, 휴무
  final int startMinutes; // 0~1439 (예: 07:00 = 420)
  final int endMinutes; // 0~1439 (startMinutes 이하이면 익일 종료로 계산)
  final int defaultBreakMinutes; // 0, 30, 60, 90, 120
  final int colorValue;
  final bool isOff;
  final int updatedAtMs;

  const ShiftTypePreset({
    required this.id,
    required this.code,
    required this.label,
    required this.startMinutes,
    required this.endMinutes,
    this.defaultBreakMinutes = 60,
    required this.colorValue,
    this.isOff = false,
    required this.updatedAtMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'label': label,
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
        'defaultBreakMinutes': defaultBreakMinutes,
        'colorValue': colorValue,
        'isOff': isOff,
        'updatedAtMs': updatedAtMs,
      };

  factory ShiftTypePreset.fromJson(Map<String, dynamic> json) => ShiftTypePreset(
        id: json['id']?.toString() ?? '',
        code: json['code']?.toString() ?? 'D',
        label: json['label']?.toString() ?? '주간',
        startMinutes: (json['startMinutes'] as num?)?.toInt() ?? 540,
        endMinutes: (json['endMinutes'] as num?)?.toInt() ?? 1080,
        defaultBreakMinutes: (json['defaultBreakMinutes'] as num?)?.toInt() ?? 60,
        colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF3B6B8C,
        isOff: json['isOff'] as bool? ?? false,
        updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      );
}

const List<ShiftTypePreset> kDefaultShiftPresets = [
  ShiftTypePreset(
    id: 'shift_d',
    code: 'D',
    label: '주간',
    startMinutes: 7 * 60,
    endMinutes: 15 * 60 + 30,
    defaultBreakMinutes: 30,
    colorValue: 0xFF3B6B8C,
    updatedAtMs: 1,
  ),
  ShiftTypePreset(
    id: 'shift_e',
    code: 'E',
    label: '오후',
    startMinutes: 14 * 60 + 30,
    endMinutes: 23 * 60,
    defaultBreakMinutes: 30,
    colorValue: 0xFFC28B2C,
    updatedAtMs: 1,
  ),
  ShiftTypePreset(
    id: 'shift_n',
    code: 'N',
    label: '심야',
    startMinutes: 22 * 60 + 30,
    endMinutes: 7 * 60 + 30,
    defaultBreakMinutes: 60,
    colorValue: 0xFF3B6B8C,
    updatedAtMs: 1,
  ),
  ShiftTypePreset(
    id: 'shift_day96',
    code: '근무',
    label: '09~18',
    startMinutes: 9 * 60,
    endMinutes: 18 * 60,
    defaultBreakMinutes: 60,
    colorValue: 0xFF3E8064,
    updatedAtMs: 1,
  ),
  ShiftTypePreset(
    id: 'shift_off',
    code: 'OFF',
    label: '휴무',
    startMinutes: 0,
    endMinutes: 0,
    defaultBreakMinutes: 0,
    colorValue: 0xFF94A3B8,
    isOff: true,
    updatedAtMs: 1,
  ),
];

/// 날짜별 근무 배정 레코드 (휴게·식사시간을 매 입력마다 1탭 선택 가능)
class ShiftAssignment {
  final String dateKey; // YYYY-MM-DD (LWW ID 겸용)
  final String presetId;
  final String code;
  final String label;
  final int startMinutes;
  final int endMinutes;
  final int breakMinutes; // 0, 30, 60, 90(점심+저녁), 120
  final int colorValue;
  final bool isOff;
  final String? memo;
  final bool isDeleted;
  final int updatedAtMs;

  const ShiftAssignment({
    required this.dateKey,
    required this.presetId,
    required this.code,
    required this.label,
    required this.startMinutes,
    required this.endMinutes,
    this.breakMinutes = 60,
    required this.colorValue,
    this.isOff = false,
    this.memo,
    this.isDeleted = false,
    required this.updatedAtMs,
  });

  /// 총 체류 시간(분) — 종료 시각 <= 시작 시각이면 익일 근무로 자동 계산
  int get grossMinutes {
    if (isOff) return 0;
    final end = endMinutes <= startMinutes ? endMinutes + 1440 : endMinutes;
    return (end - startMinutes).clamp(0, 1440);
  }

  /// 휴게/식사시간을 제외한 실근무 시간(분)
  int get netWorkMinutes {
    if (isOff) return 0;
    return (grossMinutes - breakMinutes).clamp(0, 1440);
  }

  ShiftAssignment copyWith({
    String? presetId,
    String? code,
    String? label,
    int? startMinutes,
    int? endMinutes,
    int? breakMinutes,
    int? colorValue,
    bool? isOff,
    String? memo,
    bool clearMemo = false,
    bool? isDeleted,
    int? updatedAtMs,
  }) {
    return ShiftAssignment(
      dateKey: dateKey,
      presetId: presetId ?? this.presetId,
      code: code ?? this.code,
      label: label ?? this.label,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      breakMinutes: breakMinutes ?? this.breakMinutes,
      colorValue: colorValue ?? this.colorValue,
      isOff: isOff ?? this.isOff,
      memo: clearMemo ? null : (memo ?? this.memo),
      isDeleted: isDeleted ?? this.isDeleted,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'dateKey': dateKey,
        'presetId': presetId,
        'code': code,
        'label': label,
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
        'breakMinutes': breakMinutes,
        'colorValue': colorValue,
        'isOff': isOff,
        'memo': memo,
        'isDeleted': isDeleted,
        'updatedAtMs': updatedAtMs,
      };

  factory ShiftAssignment.fromJson(Map<String, dynamic> json) => ShiftAssignment(
        dateKey: json['dateKey']?.toString() ?? '',
        presetId: json['presetId']?.toString() ?? '',
        code: json['code']?.toString() ?? 'D',
        label: json['label']?.toString() ?? '주간',
        startMinutes: (json['startMinutes'] as num?)?.toInt() ?? 540,
        endMinutes: (json['endMinutes'] as num?)?.toInt() ?? 1080,
        breakMinutes: (json['breakMinutes'] as num?)?.toInt() ?? 60,
        colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF3B6B8C,
        isOff: json['isOff'] as bool? ?? false,
        memo: json['memo']?.toString(),
        isDeleted: json['isDeleted'] as bool? ?? false,
        updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      );
}

/// 급여 산정 방식: 월급제(풀타임) vs 시급제(파트타임 · 시간제)
enum ShiftPayType {
  monthly,
  hourly;

  static ShiftPayType parse(String? raw) =>
      raw == ShiftPayType.hourly.name ? ShiftPayType.hourly : ShiftPayType.monthly;
}

/// 선택형 예상 급여·수당 계산용 설정 (미입력 시 근무시간만 집계)
class ShiftPayConfig {
  final ShiftPayType payType;
  final int monthlySalaryWon; // 월급제: 월급(통상임금, 0이면 미계산)
  final int monthlyStandardHours; // 월급제: 월 기준 소정근로시간 (기본 209시간)
  final int hourlyWageInputWon; // 시급제: 시간당 급여(원, 0이면 미계산)
  final bool includeWeeklyHolidayPay; // 시급제: 주 15시간 이상 주휴수당 자동 계산
  final bool isOverFiveEmployees; // 5인 이상 사업장 여부 (연장·심야·휴일 가산 적용)

  const ShiftPayConfig({
    this.payType = ShiftPayType.monthly,
    this.monthlySalaryWon = 0,
    this.monthlyStandardHours = 209,
    this.hourlyWageInputWon = 0,
    this.includeWeeklyHolidayPay = true,
    this.isOverFiveEmployees = true,
  });

  bool get isConfigured => payType == ShiftPayType.hourly
      ? hourlyWageInputWon > 0
      : monthlySalaryWon > 0;

  double get hourlyWageWon {
    if (payType == ShiftPayType.hourly) {
      return hourlyWageInputWon > 0 ? hourlyWageInputWon.toDouble() : 0;
    }
    if (monthlySalaryWon <= 0 || monthlyStandardHours <= 0) return 0;
    return monthlySalaryWon / monthlyStandardHours;
  }

  Map<String, dynamic> toJson() => {
        'payType': payType.name,
        'monthlySalaryWon': monthlySalaryWon,
        'monthlyStandardHours': monthlyStandardHours,
        'hourlyWageInputWon': hourlyWageInputWon,
        'includeWeeklyHolidayPay': includeWeeklyHolidayPay,
        'isOverFiveEmployees': isOverFiveEmployees,
      };

  factory ShiftPayConfig.fromJson(Map<String, dynamic> json) => ShiftPayConfig(
        payType: ShiftPayType.parse(json['payType']?.toString()),
        monthlySalaryWon: (json['monthlySalaryWon'] as num?)?.toInt() ?? 0,
        monthlyStandardHours: (json['monthlyStandardHours'] as num?)?.toInt() ?? 209,
        hourlyWageInputWon: (json['hourlyWageInputWon'] as num?)?.toInt() ?? 0,
        includeWeeklyHolidayPay: json['includeWeeklyHolidayPay'] as bool? ?? true,
        isOverFiveEmployees: json['isOverFiveEmployees'] as bool? ?? true,
      );
}

class ShiftMonthlySummary {
  final int year;
  final int month;
  final ShiftPayType payType;
  final int workDays;
  final int offDays;
  final int totalNetMinutes;
  final int regularDayMinutes; // 주간 실근무 (06~22시)
  final int overtimeMinutes; // 연장근로 (1일 8h 초과분)
  final int nightMinutes; // 심야·야간근로 (22:00~06:00)
  final int holidayMinutes; // 휴일근로 (공휴일/일요일)
  final int basePayWon; // 시급제: 총 실근무×시급, 월급제: 입력 월급
  final int weeklyHolidayPayWon; // 시급제 주휴수당 (주 15h 이상 주별 산출)
  final int weeklyHolidayEligibleWeeks; // 주휴수당 발생 주 수
  final int estimatedExtraPayWon; // 예상 추가 가산 수당 (참고용)
  final int estimatedTotalPayWon; // 이번 달 예상 총 급여
  final int hourlyWageWon;

  const ShiftMonthlySummary({
    required this.year,
    required this.month,
    this.payType = ShiftPayType.monthly,
    required this.workDays,
    required this.offDays,
    required this.totalNetMinutes,
    required this.regularDayMinutes,
    required this.overtimeMinutes,
    required this.nightMinutes,
    required this.holidayMinutes,
    this.basePayWon = 0,
    this.weeklyHolidayPayWon = 0,
    this.weeklyHolidayEligibleWeeks = 0,
    required this.estimatedExtraPayWon,
    this.estimatedTotalPayWon = 0,
    required this.hourlyWageWon,
  });
}

/// 근로기준법 제56조 기준 월별 근무시간(주간·연장·심야·휴일) & 예상 가산수당 계산 엔진
class ShiftLaborEngine {
  static String formatDateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime? parseDateKey(String key) {
    final p = key.split('-');
    if (p.length != 3) return null;
    final y = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    final d = int.tryParse(p[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  static String formatMinutesHm(int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (m == 0) return '$h시간';
    return '$h시간 $m분';
  }

  /// 두 구간 [a1, a2)와 [b1, b2)의 겹치는 분 계산
  static int _overlap(int a1, int a2, int b1, int b2) {
    final s = a1 > b1 ? a1 : b1;
    final e = a2 < b2 ? a2 : b2;
    return e > s ? e - s : 0;
  }

  /// 단일 근무 배정의 심야(22:00~06:00) 실근무 분 계산 (휴게시간은 주간 우선 차감 후 초과분만 심야 차감)
  static int computeNightMinutes(ShiftAssignment a) {
    if (a.isOff) return 0;
    final start = a.startMinutes;
    final end = a.endMinutes <= a.startMinutes ? a.endMinutes + 1440 : a.endMinutes;
    // 심야 구간: [0, 360) (당일 00~06시), [1320, 1800) (당일 22시~익일 06시), [2760, 2880)
    final rawNight = _overlap(start, end, 0, 360) +
        _overlap(start, end, 1320, 1800) +
        _overlap(start, end, 2760, 2880);
    final rawDay = (end - start) - rawNight;
    // 휴게시간은 비심야 구간에서 우선 공제, 남는 휴게만 심야에서 공제
    final breakInNight = (a.breakMinutes - rawDay).clamp(0, rawNight);
    return (rawNight - breakInNight).clamp(0, a.netWorkMinutes);
  }

  static ShiftMonthlySummary computeMonthlySummary({
    required int year,
    required int month,
    required List<ShiftAssignment> assignments,
    required ShiftPayConfig payConfig,
    bool Function(DateTime date)? isHolidayChecker,
  }) {
    final prefix =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-';

    int workDays = 0;
    int offDays = 0;
    int totalNet = 0;
    int overtime = 0;
    int night = 0;
    int holiday = 0;
    int holidayOver8h = 0;
    // 주휴수당 산출용: 월 경계(예: 11/30~12/6)까지 정확히 합산하기 위해 전체 assignments의 ISO 주(월~일)별 실근무 집계
    final allWeeklyNetMinutes = <String, int>{};

    for (final a in assignments) {
      if (a.isDeleted || a.isOff || a.netWorkMinutes <= 0) continue;
      final date = parseDateKey(a.dateKey);
      if (date != null) {
        final monday = DateTime(date.year, date.month, date.day - (date.weekday - 1));
        final weekKey = formatDateKey(monday);
        allWeeklyNetMinutes[weekKey] = (allWeeklyNetMinutes[weekKey] ?? 0) + a.netWorkMinutes;
      }
    }

    for (final a in assignments) {
      if (a.isDeleted || !a.dateKey.startsWith(prefix)) continue;
      if (a.isOff || a.netWorkMinutes <= 0) {
        offDays++;
        continue;
      }
      workDays++;
      final net = a.netWorkMinutes;
      totalNet += net;

      final nightMin = computeNightMinutes(a);
      night += nightMin;

      final date = parseDateKey(a.dateKey);
      final isHol = date != null &&
          (date.weekday == DateTime.sunday || (isHolidayChecker?.call(date) ?? false));
      if (isHol) {
        holiday += net;
        if (net > 480) {
          holidayOver8h += (net - 480);
        }
      } else if (net > 480) {
        overtime += (net - 480);
      }
    }

    // 주간(06~22시) 실근무 = 총 실근무 - 심야(22~06시) → 주간 + 심야 == 총 실근무 항상 일치
    final regularDay = (totalNet - night).clamp(0, totalNet);
    final hourly = payConfig.hourlyWageWon;

    int basePay = 0;
    int weeklyHolidayPay = 0;
    int weeklyHolidayWeeks = 0;
    int extraPay = 0;
    int totalPay = 0;

    if (hourly > 0) {
      if (payConfig.payType == ShiftPayType.hourly) {
        // 시급제(파트타임):
        // 1) 기본급 = 총 실근무시간 × 시급 (모든 근무시간의 1.0x 포함)
        basePay = ((totalNet / 60.0) * hourly).round();
        // 2) 주휴수당 (근로기준법 제55조): 해당 주의 일요일이 (year, month)에 속하고 주 15시간 이상인 주마다 비례 산출
        if (payConfig.includeWeeklyHolidayPay) {
          for (final entry in allWeeklyNetMinutes.entries) {
            final monday = parseDateKey(entry.key);
            if (monday == null) continue;
            final sunday = DateTime(monday.year, monday.month, monday.day + 6);
            if (sunday.year != year || sunday.month != month) continue;
            final wMin = entry.value;
            if (wMin >= 15 * 60) {
              weeklyHolidayWeeks++;
              final cappedHours = (wMin / 60.0).clamp(0.0, 40.0);
              weeklyHolidayPay += ((cappedHours / 40.0) * 8.0 * hourly).round();
            }
          }
        }
        // 3) 5인 이상 사업장 가산수당: 기본급(1.0x)이 이미 반영되어 있으므로 순수 가산분(+0.5x / +1.0x)만 합산
        if (payConfig.isOverFiveEmployees) {
          extraPay = ((overtime / 60.0) * hourly * 0.5 +
                  (night / 60.0) * hourly * 0.5 +
                  ((holiday - holidayOver8h) / 60.0) * hourly * 0.5 +
                  (holidayOver8h / 60.0) * hourly * 1.0)
              .round();
        }
        totalPay = basePay + weeklyHolidayPay + extraPay;
      } else {
        // 월급제(풀타임):
        basePay = payConfig.monthlySalaryWon;
        if (payConfig.isOverFiveEmployees) {
          extraPay = ((overtime / 60.0) * hourly * 1.5 +
                  (night / 60.0) * hourly * 0.5 +
                  ((holiday - holidayOver8h) / 60.0) * hourly * 1.5 +
                  (holidayOver8h / 60.0) * hourly * 2.0)
              .round();
        }
        totalPay = basePay + extraPay;
      }
    }

    return ShiftMonthlySummary(
      year: year,
      month: month,
      payType: payConfig.payType,
      workDays: workDays,
      offDays: offDays,
      totalNetMinutes: totalNet,
      regularDayMinutes: regularDay,
      overtimeMinutes: overtime,
      nightMinutes: night,
      holidayMinutes: holiday,
      basePayWon: basePay,
      weeklyHolidayPayWon: weeklyHolidayPay,
      weeklyHolidayEligibleWeeks: weeklyHolidayWeeks,
      estimatedExtraPayWon: extraPay,
      estimatedTotalPayWon: totalPay,
      hourlyWageWon: hourly.round(),
    );
  }

  /// 카톡/문자 공유용 월별 근무표 텍스트 요약 (프라이버시 보호: 급여·수당 금액은 절대 포함하지 않음)
  static String buildPlainTextShareSummary({
    required int year,
    required int month,
    required List<ShiftAssignment> assignments,
    required ShiftMonthlySummary summary,
    bool includeHoursSummary = true,
  }) {
    const wdNames = ['월', '화', '수', '목', '금', '토', '일'];
    final prefix =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-';
    final monthItems = assignments
        .where((a) => !a.isDeleted && a.dateKey.startsWith(prefix))
        .toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));

    String hm(int m) {
      final c = m.clamp(0, 1439);
      return '${(c ~/ 60).toString().padLeft(2, '0')}:${(c % 60).toString().padLeft(2, '0')}';
    }

    final buf = StringBuffer();
    buf.writeln('🩺 $year년 $month월 근무표 (근무 ${summary.workDays}일 · OFF ${summary.offDays}일)');
    if (monthItems.isEmpty) {
      buf.writeln('• 등록된 근무가 없습니다.');
    } else {
      for (final a in monthItems) {
        final d = parseDateKey(a.dateKey);
        final wd = d != null ? wdNames[d.weekday - 1] : '';
        final dayLabel = d != null ? '${d.month}/${d.day}($wd)' : a.dateKey;
        if (a.isOff) {
          buf.writeln('• $dayLabel  [${a.code}] ${a.label}');
        } else {
          buf.writeln('• $dayLabel  [${a.code}] ${a.label} (${hm(a.startMinutes)}~${hm(a.endMinutes)})');
        }
      }
    }
    if (includeHoursSummary && summary.workDays > 0) {
      buf.writeln('');
      buf.writeln(
        '📊 총 실근무 ${formatMinutesHm(summary.totalNetMinutes)}'
        ' · 주간 ${formatMinutesHm(summary.regularDayMinutes)}'
        '${summary.nightMinutes > 0 ? ' · 심야 ${formatMinutesHm(summary.nightMinutes)}' : ''}',
      );
    }
    buf.write('\n— ShareCal 근무표 공유 카드');
    return buf.toString();
  }
}
