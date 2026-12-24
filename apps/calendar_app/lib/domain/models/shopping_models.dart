/// 초경량 범용 쇼핑 · 장보기 리스트 도메인 모델 (순수 Dart · 가계부 제외)
class ShoppingGroup {
  final String id;
  final String name;
  final String emoji;
  final bool isDefault;
  final int updatedAtMs;
  final bool isDeleted;

  const ShoppingGroup({
    required this.id,
    required this.name,
    required this.emoji,
    this.isDefault = false,
    required this.updatedAtMs,
    this.isDeleted = false,
  });

  String get displayLabel => '$emoji $name';

  ShoppingGroup copyWith({
    String? name,
    String? emoji,
    bool? isDefault,
    int? updatedAtMs,
    bool? isDeleted,
  }) {
    return ShoppingGroup(
      id: id,
      name: name ?? this.name,
      emoji: emoji ?? this.emoji,
      isDefault: isDefault ?? this.isDefault,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'isDefault': isDefault,
        'updatedAtMs': updatedAtMs,
        'isDeleted': isDeleted,
      };

  factory ShoppingGroup.fromJson(Map<String, dynamic> json) => ShoppingGroup(
        id: json['id'] as String,
        name: json['name'] as String? ?? '기타',
        emoji: json['emoji'] as String? ?? '🛍',
        isDefault: json['isDefault'] as bool? ?? false,
        updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
        isDeleted: json['isDeleted'] as bool? ?? false,
      );
}

class ShoppingItem {
  final String id;
  final String groupId;
  final String title;
  final String? memo; // 수량·매장 등 가벼운 1줄 메모 (가격/가계부 제외)
  final int? priceWon; // 선택적 현장 가격(원) — 무료주차·카트 합계용 (가계부 누적 없음)
  final bool isChecked;
  final int updatedAtMs;
  final bool isDeleted;

  const ShoppingItem({
    required this.id,
    required this.groupId,
    required this.title,
    this.memo,
    this.priceWon,
    this.isChecked = false,
    required this.updatedAtMs,
    this.isDeleted = false,
  });

  ShoppingItem copyWith({
    String? groupId,
    String? title,
    String? memo,
    bool clearMemo = false,
    int? priceWon,
    bool clearPrice = false,
    bool? isChecked,
    int? updatedAtMs,
    bool? isDeleted,
  }) {
    return ShoppingItem(
      id: id,
      groupId: groupId ?? this.groupId,
      title: title ?? this.title,
      memo: clearMemo ? null : (memo ?? this.memo),
      priceWon: clearPrice ? null : (priceWon ?? this.priceWon),
      isChecked: isChecked ?? this.isChecked,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'groupId': groupId,
        'title': title,
        'memo': ?memo,
        'priceWon': ?priceWon,
        'isChecked': isChecked,
        'updatedAtMs': updatedAtMs,
        'isDeleted': isDeleted,
      };

  factory ShoppingItem.fromJson(Map<String, dynamic> json) => ShoppingItem(
        id: json['id'] as String,
        groupId: json['groupId'] as String? ?? kShoppingGroupGroceryId,
        title: json['title'] as String? ?? '',
        memo: json['memo'] as String?,
        priceWon: (json['priceWon'] as num?)?.toInt(),
        isChecked: json['isChecked'] as bool? ?? false,
        updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
        isDeleted: json['isDeleted'] as bool? ?? false,
      );
}

const String kShoppingGroupGroceryId = 'grp_grocery';
const String kShoppingGroupStudyId = 'grp_study';
const String kShoppingGroupFashionId = 'grp_fashion';
const String kShoppingGroupOnlineId = 'grp_online';

const List<ShoppingGroup> kDefaultShoppingGroups = [
  ShoppingGroup(
    id: kShoppingGroupGroceryId,
    name: '장보기',
    emoji: '🛒',
    isDefault: true,
    updatedAtMs: 1,
  ),
  ShoppingGroup(
    id: kShoppingGroupStudyId,
    name: '문구·교재',
    emoji: '✏️',
    isDefault: true,
    updatedAtMs: 1,
  ),
  ShoppingGroup(
    id: kShoppingGroupFashionId,
    name: '의류·잡화',
    emoji: '👕',
    isDefault: true,
    updatedAtMs: 1,
  ),
  ShoppingGroup(
    id: kShoppingGroupOnlineId,
    name: '온라인·기타',
    emoji: '📦',
    isDefault: true,
    updatedAtMs: 1,
  ),
];

const List<String> kDefaultGroceryFavorites = [
  '우유',
  '계란',
  '대파',
  '양파',
  '두부',
  '생수',
  '휴지',
  '삼겹살',
];

/// 원화 천 단위 콤마 포맷
String formatWonSimple(int won) {
  final neg = won < 0;
  final s = won.abs().toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return '${neg ? '-' : ''}${buf.toString()}원';
}

/// 카톡/문자 1탭 공유용 쇼핑 리스트 요약 문자열 생성
String formatShoppingShareText({
  required String groupLabel,
  required List<ShoppingItem> items,
}) {
  final active = items.where((i) => !i.isDeleted && !i.isChecked).toList();
  final done = items.where((i) => !i.isDeleted && i.isChecked).toList();
  final buf = StringBuffer();
  buf.writeln('🛍 ShareCal $groupLabel 목록 (남은 품목 ${active.length}개)');
  if (active.isEmpty) {
    buf.writeln('• 남은 구매 품목이 없습니다.');
  } else {
    for (final it in active) {
      final memoPart = (it.memo != null && it.memo!.trim().isNotEmpty)
          ? ' (${it.memo!.trim()})'
          : '';
      buf.writeln('☐ ${it.title}$memoPart');
    }
  }
  if (done.isNotEmpty) {
    buf.writeln('');
    buf.writeln('✓ 구매 완료 (${done.length}개): ${done.map((e) => e.title).join(', ')}');
  }
  return buf.toString().trim();
}
