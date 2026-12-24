// 🎂 음력 기념일 · 경조사 히스토리 도메인 모델 & 순수 Dart 통계 엔진 (UI/플랫폼 의존성 0)

enum AnniversaryKind {
  birthday,
  wedding,
  condolence,
  holiday;

  String get emoji {
    switch (this) {
      case AnniversaryKind.birthday:
        return '🎂';
      case AnniversaryKind.wedding:
        return '💐';
      case AnniversaryKind.condolence:
        return '🕯';
      case AnniversaryKind.holiday:
        return '🎁';
    }
  }

  String get labelKo {
    switch (this) {
      case AnniversaryKind.birthday:
        return '생일·기념일';
      case AnniversaryKind.wedding:
        return '결혼·돌';
      case AnniversaryKind.condolence:
        return '조의';
      case AnniversaryKind.holiday:
        return '명절·기타';
    }
  }

  String get labelEn {
    switch (this) {
      case AnniversaryKind.birthday:
        return 'Birthday';
      case AnniversaryKind.wedding:
        return 'Wedding';
      case AnniversaryKind.condolence:
        return 'Condolence';
      case AnniversaryKind.holiday:
        return 'Holiday';
    }
  }

  static AnniversaryKind? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final v in AnniversaryKind.values) {
      if (v.name == raw) return v;
    }
    return null;
  }
}

enum GiftDirection {
  sent,
  received;

  String get labelKo => this == GiftDirection.sent ? '보냄' : '받음';
  String get labelEn => this == GiftDirection.sent ? 'Sent' : 'Received';

  static GiftDirection parse(String? raw) {
    return raw == GiftDirection.received.name
        ? GiftDirection.received
        : GiftDirection.sent;
  }
}

/// 연도별 선물 · 식사/장소 · 축의금 · 부의금 한 줄 기록
class GiftHistoryEntry {
  final String id;
  final int year;
  final GiftDirection direction;
  final int? amountWon;
  final String itemNote;
  final String? placeMealNote; // 예: "성수동 스테이크", "한정식집"
  final String? memo;
  final int updatedAtMs;

  const GiftHistoryEntry({
    required this.id,
    required this.year,
    this.direction = GiftDirection.sent,
    this.amountWon,
    required this.itemNote,
    this.placeMealNote,
    this.memo,
    required this.updatedAtMs,
  });

  GiftHistoryEntry copyWith({
    int? year,
    GiftDirection? direction,
    int? amountWon,
    bool clearAmount = false,
    String? itemNote,
    String? placeMealNote,
    bool clearPlaceMeal = false,
    String? memo,
    bool clearMemo = false,
    int? updatedAtMs,
  }) {
    return GiftHistoryEntry(
      id: id,
      year: year ?? this.year,
      direction: direction ?? this.direction,
      amountWon: clearAmount ? null : (amountWon ?? this.amountWon),
      itemNote: itemNote ?? this.itemNote,
      placeMealNote: clearPlaceMeal ? null : (placeMealNote ?? this.placeMealNote),
      memo: clearMemo ? null : (memo ?? this.memo),
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  /// 한 줄 요약 (예: "2025 · 보냄 · 10만원 · 🍽 성수동 스테이크 · 꽃다발")
  String formatOneLineKo() {
    final parts = <String>['$year', direction.labelKo];
    if (amountWon != null && amountWon! > 0) {
      parts.add(formatGiftWonKo(amountWon!));
    }
    if (placeMealNote != null && placeMealNote!.trim().isNotEmpty) {
      parts.add('🍽 ${placeMealNote!.trim()}');
    }
    if (itemNote.trim().isNotEmpty) {
      parts.add(itemNote.trim());
    }
    return parts.join(' · ');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'year': year,
        'direction': direction.name,
        'amountWon': amountWon,
        'itemNote': itemNote,
        'placeMealNote': placeMealNote,
        'memo': memo,
        'updatedAtMs': updatedAtMs,
      };

  factory GiftHistoryEntry.fromJson(Map<String, dynamic> json) => GiftHistoryEntry(
        id: json['id']?.toString() ?? '',
        year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
        direction: GiftDirection.parse(json['direction']?.toString()),
        amountWon: (json['amountWon'] as num?)?.toInt(),
        itemNote: json['itemNote']?.toString() ?? '',
        placeMealNote: json['placeMealNote']?.toString(),
        memo: json['memo']?.toString(),
        updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      );
}

/// 기념일 시작일 기준 N주년 · N일째 · 다음 100일 단위 계산 헬퍼
class AnniversaryMilestoneCalc {
  static int? yearsElapsed(DateTime? originDate, DateTime referenceDate) {
    if (originDate == null) return null;
    final ref = DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    final orig = DateTime(originDate.year, originDate.month, originDate.day);
    if (ref.isBefore(orig)) return 0;
    var years = ref.year - orig.year;
    if (ref.month < orig.month || (ref.month == orig.month && ref.day < orig.day)) {
      years -= 1;
    }
    return years < 0 ? 0 : years;
  }

  static int? daysSinceOrigin(DateTime? originDate, DateTime referenceDate) {
    if (originDate == null) return null;
    final ref = DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    final orig = DateTime(originDate.year, originDate.month, originDate.day);
    if (ref.isBefore(orig)) return 0;
    return ref.difference(orig).inDays + 1; // 시작일 = 1일째
  }

  static String? formatMilestoneBadgeKo(DateTime? originDate, DateTime referenceDate) {
    if (originDate == null) return null;
    final years = yearsElapsed(originDate, referenceDate);
    final days = daysSinceOrigin(originDate, referenceDate);
    if (years == null || days == null || days <= 0) return null;
    if (years >= 1) return '$years주년 · $days일째';
    return '$days일째';
  }
}

/// 한국어 축약 금액 포맷 (예: 100000 -> "10만원", 55000 -> "5.5만원", 15000 -> "15,000원")
String formatGiftWonKo(int won) {
  if (won >= 10000 && won % 10000 == 0) {
    return '${won ~/ 10000}만원';
  }
  if (won >= 10000 && won % 1000 == 0) {
    final man = won / 10000.0;
    return '${man.toStringAsFixed(1)}만원';
  }
  final s = won.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    final rev = s.length - i;
    buf.write(s[i]);
    if (rev > 1 && rev % 3 == 1) buf.write(',');
  }
  return '${buf.toString()}원';
}

class AnniversaryLedgerTotals {
  final int sentTotalWon;
  final int receivedTotalWon;
  final int entryCount;
  final int eventCount;

  const AnniversaryLedgerTotals({
    required this.sentTotalWon,
    required this.receivedTotalWon,
    required this.entryCount,
    required this.eventCount,
  });
}

class AnniversaryLedgerRow {
  final String eventId;
  final String eventTitle;
  final AnniversaryKind kind;
  final bool isLunar;
  final DateTime eventDate;
  final GiftHistoryEntry entry;

  const AnniversaryLedgerRow({
    required this.eventId,
    required this.eventTitle,
    required this.kind,
    required this.isLunar,
    required this.eventDate,
    required this.entry,
  });
}

/// 순수 Dart 경조사 · 기념일 합계/필터 계산 유틸
class AnniversaryLedgerStats {
  static AnniversaryLedgerTotals computeTotals(List<AnniversaryLedgerRow> rows) {
    int sent = 0;
    int received = 0;
    final eventIds = <String>{};
    for (final r in rows) {
      eventIds.add(r.eventId);
      final amt = r.entry.amountWon ?? 0;
      if (amt <= 0) continue;
      if (r.entry.direction == GiftDirection.sent) {
        sent += amt;
      } else {
        received += amt;
      }
    }
    return AnniversaryLedgerTotals(
      sentTotalWon: sent,
      receivedTotalWon: received,
      entryCount: rows.length,
      eventCount: eventIds.length,
    );
  }
}
