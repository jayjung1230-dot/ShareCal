import 'project_tracker_models.dart';

/// 자주 가는 공간 1탭 방문 카운터 도메인 모델 (순수 Dart · 다회 기록 · 추정 소비)
class VisitPlaceCounter {
  final String id;
  final String name;
  final String emoji;
  final int colorValue;
  final int estimatedUnitWon; // 0이면 횟수 전용, >0이면 1회 평균 예상 금액
  /// key: 'yyyy-MM-dd', value: 해당 날 방문 횟수 (1, 2, 3...)
  final Map<String, int> dailyCounts;
  final int updatedAtMs;
  final bool isDeleted;

  const VisitPlaceCounter({
    required this.id,
    required this.name,
    required this.emoji,
    required this.colorValue,
    this.estimatedUnitWon = 0,
    this.dailyCounts = const {},
    required this.updatedAtMs,
    this.isDeleted = false,
  });

  int countOn(DateTime date) => dailyCounts[formatTrackerDateKey(date)] ?? 0;

  VisitPlaceCounter copyWith({
    String? name,
    String? emoji,
    int? colorValue,
    int? estimatedUnitWon,
    Map<String, int>? dailyCounts,
    int? updatedAtMs,
    bool? isDeleted,
  }) {
    return VisitPlaceCounter(
      id: id,
      name: name ?? this.name,
      emoji: emoji ?? this.emoji,
      colorValue: colorValue ?? this.colorValue,
      estimatedUnitWon: estimatedUnitWon ?? this.estimatedUnitWon,
      dailyCounts: dailyCounts ?? this.dailyCounts,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'colorValue': colorValue,
        'estimatedUnitWon': estimatedUnitWon,
        'dailyCounts': dailyCounts,
        'updatedAtMs': updatedAtMs,
        'isDeleted': isDeleted,
      };

  factory VisitPlaceCounter.fromJson(Map<String, dynamic> json) {
    final raw = (json['dailyCounts'] as Map?) ?? const {};
    final parsed = <String, int>{};
    for (final entry in raw.entries) {
      final v = (entry.value as num?)?.toInt() ?? 0;
      if (v > 0) parsed[entry.key.toString()] = v;
    }
    return VisitPlaceCounter(
      id: json['id'] as String,
      name: json['name'] as String? ?? '공간',
      emoji: json['emoji'] as String? ?? '📍',
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF3B6B8C,
      estimatedUnitWon: (json['estimatedUnitWon'] as num?)?.toInt() ?? 0,
      dailyCounts: parsed,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      isDeleted: json['isDeleted'] as bool? ?? false,
    );
  }
}

const List<VisitPlaceCounter> kDefaultVisitCounters = [
  VisitPlaceCounter(
    id: 'vc_coffee',
    name: '커피숍',
    emoji: '☕',
    colorValue: 0xFF7D6B5D,
    estimatedUnitWon: 5000,
    updatedAtMs: 1,
  ),
  VisitPlaceCounter(
    id: 'vc_dining',
    name: '외식',
    emoji: '🍽',
    colorValue: 0xFFC28B2C,
    estimatedUnitWon: 15000,
    updatedAtMs: 1,
  ),
  VisitPlaceCounter(
    id: 'vc_cvs',
    name: '편의점',
    emoji: '🏪',
    colorValue: 0xFF3B6B8C,
    estimatedUnitWon: 6000,
    updatedAtMs: 1,
  ),
  VisitPlaceCounter(
    id: 'vc_gym',
    name: '운동',
    emoji: '🏋️',
    colorValue: 0xFF3E8064,
    estimatedUnitWon: 0,
    updatedAtMs: 1,
  ),
];

enum VisitStatsPeriod { week, month, year }

class VisitBucketPoint {
  final String label;
  final int count;
  const VisitBucketPoint({required this.label, required this.count});
}

class VisitPlaceStat {
  final VisitPlaceCounter place;
  final int count;
  final int prevCount;
  final int estimatedWon;

  const VisitPlaceStat({
    required this.place,
    required this.count,
    required this.prevCount,
    required this.estimatedWon,
  });

  int get diffFromPrev => count - prevCount;
}

class VisitPeriodReport {
  final VisitStatsPeriod period;
  final String periodLabel;
  final int totalVisits;
  final int totalEstimatedWon;
  final List<VisitPlaceStat> placeStats;
  final List<VisitBucketPoint> trendBuckets;

  const VisitPeriodReport({
    required this.period,
    required this.periodLabel,
    required this.totalVisits,
    required this.totalEstimatedWon,
    required this.placeStats,
    required this.trendBuckets,
  });
}

/// 주간(월~일) · 월간(1~5주) · 연간(1~12월) 방문 통계 및 그래프 데이터 집계 엔진 (순수 Dart)
class VisitCounterStatsEngine {
  static VisitPeriodReport compute({
    required List<VisitPlaceCounter> counters,
    required VisitStatsPeriod period,
    required DateTime referenceDate,
  }) {
    final active = counters.where((c) => !c.isDeleted).toList();
    final ref = DateTime(referenceDate.year, referenceDate.month, referenceDate.day);

    late DateTime start;
    late DateTime end;
    late DateTime prevStart;
    late DateTime prevEnd;
    late String periodLabel;
    late List<String> bucketLabels;

    switch (period) {
      case VisitStatsPeriod.week:
        start = DateTime(ref.year, ref.month, ref.day - (ref.weekday - 1));
        end = DateTime(start.year, start.month, start.day + 6);
        prevStart = DateTime(start.year, start.month, start.day - 7);
        prevEnd = DateTime(start.year, start.month, start.day - 1);
        periodLabel = '이번 주 (${start.month}/${start.day}~${end.month}/${end.day})';
        bucketLabels = const ['월', '화', '수', '목', '금', '토', '일'];
        break;
      case VisitStatsPeriod.month:
        start = DateTime(ref.year, ref.month, 1);
        end = DateTime(ref.year, ref.month + 1, 0);
        prevStart = DateTime(ref.year, ref.month - 1, 1);
        prevEnd = DateTime(ref.year, ref.month, 0);
        periodLabel = '${ref.year}년 ${ref.month}월';
        bucketLabels = const ['1주', '2주', '3주', '4주', '5주'];
        break;
      case VisitStatsPeriod.year:
        start = DateTime(ref.year, 1, 1);
        end = DateTime(ref.year, 12, 31);
        prevStart = DateTime(ref.year - 1, 1, 1);
        prevEnd = DateTime(ref.year - 1, 12, 31);
        periodLabel = '${ref.year}년 연간';
        bucketLabels = List.generate(12, (i) => '${i + 1}월');
        break;
    }

    final bucketTotals = List<int>.filled(bucketLabels.length, 0);
    final placeStats = <VisitPlaceStat>[];
    int totalVisits = 0;
    int totalEstimatedWon = 0;

    for (final place in active) {
      int curCount = 0;
      int prevCount = 0;
      for (final entry in place.dailyCounts.entries) {
        final d = DateTime.tryParse(entry.key);
        if (d == null || entry.value <= 0) continue;
        final dOnly = DateTime(d.year, d.month, d.day);
        if (!dOnly.isBefore(start) && !dOnly.isAfter(end)) {
          curCount += entry.value;
          int idx = 0;
          if (period == VisitStatsPeriod.week) {
            idx = (dOnly.weekday - 1).clamp(0, 6);
          } else if (period == VisitStatsPeriod.month) {
            idx = ((dOnly.day - 1) ~/ 7).clamp(0, 4);
          } else {
            idx = (dOnly.month - 1).clamp(0, 11);
          }
          bucketTotals[idx] += entry.value;
        } else if (!dOnly.isBefore(prevStart) && !dOnly.isAfter(prevEnd)) {
          prevCount += entry.value;
        }
      }
      final est = curCount * place.estimatedUnitWon;
      totalVisits += curCount;
      totalEstimatedWon += est;
      placeStats.add(
        VisitPlaceStat(
          place: place,
          count: curCount,
          prevCount: prevCount,
          estimatedWon: est,
        ),
      );
    }

    placeStats.sort((a, b) => b.count.compareTo(a.count));

    return VisitPeriodReport(
      period: period,
      periodLabel: periodLabel,
      totalVisits: totalVisits,
      totalEstimatedWon: totalEstimatedWon,
      placeStats: placeStats,
      trendBuckets: List.generate(
        bucketLabels.length,
        (i) => VisitBucketPoint(label: bucketLabels[i], count: bucketTotals[i]),
      ),
    );
  }

  /// 카톡·문자·메모 공유용 깔끔한 텍스트 요약 생성 (추정 금액 포함 여부 선택)
  static String buildPlainTextShareSummary({
    required VisitPeriodReport report,
    required bool includeEstimatedWon,
    required String Function(int won) formatWon,
  }) {
    final buf = StringBuffer();
    buf.writeln('[방문 기록 · ${report.periodLabel}]');
    if (includeEstimatedWon && report.totalEstimatedWon > 0) {
      buf.writeln(
        '총 ${report.totalVisits}회 방문 · 추정 약 ${formatWon(report.totalEstimatedWon)}',
      );
    } else {
      buf.writeln('총 ${report.totalVisits}회 방문');
    }
    final visited = report.placeStats.where((s) => s.count > 0).toList();
    if (visited.isEmpty) {
      buf.writeln('• 기록된 방문 내역이 없습니다.');
    } else {
      for (final s in visited) {
        final wonPart = (includeEstimatedWon && s.estimatedWon > 0)
            ? ' (약 ${formatWon(s.estimatedWon)})'
            : '';
        buf.writeln('• ${s.place.emoji} ${s.place.name} ${s.count}회$wonPart');
      }
    }
    buf.write('— ShareCal');
    return buf.toString();
  }
}
