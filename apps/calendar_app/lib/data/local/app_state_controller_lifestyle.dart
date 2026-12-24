part of 'app_state_controller.dart';

/// 범용 쇼핑 리스트(가격·무료주차) 및 자주 가는 공간 1탭 방문 카운터 확장
mixin _AppStateLifestyleMixin on _AppStateBase {
  // ---------------------------------------------------------------------------
  // 초경량 범용 쇼핑 · 장보기 리스트 (가계부 제외 · LWW 동기화)
  // ---------------------------------------------------------------------------

  void setEnableShoppingList(bool value) {
    state = state.copyWith(enableShoppingList: value);
    _saveToDisk();
  }

  void addShoppingItem({
    required String groupId,
    required String title,
    String? memo,
  }) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cleanMemo = (memo != null && memo.trim().isNotEmpty) ? memo.trim() : null;
    final item = ShoppingItem(
      id: 'shp_${_uuid.v4()}',
      groupId: groupId,
      title: trimmed,
      memo: cleanMemo,
      isChecked: false,
      updatedAtMs: nowMs,
    );
    state = state.copyWith(shoppingItems: [item, ...state.shoppingItems]);
    _saveToDisk();
  }

  void toggleShoppingItemChecked(String id) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.shoppingItems.map((it) {
      if (it.id != id) return it;
      return it.copyWith(isChecked: !it.isChecked, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(shoppingItems: next);
    _saveToDisk();
  }

  /// 현장 가격 선택 입력 (가격 입력 시 autoCheck=true면 자동으로 장바구니 담음 처리)
  void updateShoppingItemPrice(String id, int? priceWon, {bool autoCheck = true}) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final safePrice = (priceWon != null && priceWon > 0) ? priceWon : null;
    final next = state.shoppingItems.map((it) {
      if (it.id != id) return it;
      return it.copyWith(
        priceWon: safePrice,
        clearPrice: safePrice == null,
        isChecked: (autoCheck && safePrice != null) ? true : it.isChecked,
        updatedAtMs: nowMs,
      );
    }).toList();
    state = state.copyWith(shoppingItems: next);
    _saveToDisk();
  }

  void deleteShoppingItem(String id) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.shoppingItems.map((it) {
      if (it.id != id) return it;
      return it.copyWith(isDeleted: true, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(shoppingItems: next);
    _saveToDisk();
  }

  void clearCheckedShoppingItems({String? groupId}) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.shoppingItems.map((it) {
      if (it.isDeleted || !it.isChecked) return it;
      if (groupId != null && it.groupId != groupId) return it;
      return it.copyWith(isDeleted: true, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(shoppingItems: next);
    _saveToDisk();
  }

  String addShoppingGroup({required String name, String emoji = '🏷'}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return kShoppingGroupGroceryId;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final id = 'grp_${_uuid.v4()}';
    final grp = ShoppingGroup(
      id: id,
      name: trimmed,
      emoji: emoji.trim().isEmpty ? '🏷' : emoji.trim(),
      isDefault: false,
      updatedAtMs: nowMs,
    );
    state = state.copyWith(shoppingGroups: [...state.shoppingGroups, grp]);
    _saveToDisk();
    return id;
  }

  void deleteShoppingGroup(String groupId) {
    final target = state.shoppingGroups.where((g) => g.id == groupId).firstOrNull;
    if (target == null || target.isDefault) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final nextGroups = state.shoppingGroups.map((g) {
      if (g.id != groupId) return g;
      return g.copyWith(isDeleted: true, updatedAtMs: nowMs);
    }).toList();
    final nextItems = state.shoppingItems.map((it) {
      if (it.groupId != groupId) return it;
      return it.copyWith(groupId: kShoppingGroupGroceryId, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(shoppingGroups: nextGroups, shoppingItems: nextItems);
    _saveToDisk();
  }

  void toggleShoppingFavorite(String label) {
    final trimmed = label.trim();
    if (trimmed.isEmpty) return;
    final next = [...state.shoppingFavorites];
    if (next.contains(trimmed)) {
      next.remove(trimmed);
    } else {
      next.add(trimmed);
    }
    state = state.copyWith(shoppingFavorites: next);
    _saveToDisk();
  }

  // ---------------------------------------------------------------------------
  // 자주 가는 공간 1탭 방문 카운터 (하루 다회 +1/-1 · 주/월/연 통계)
  // ---------------------------------------------------------------------------

  void setEnableVisitCounter(bool value) {
    state = state.copyWith(enableVisitCounter: value);
    _saveToDisk();
  }

  void incrementVisitCounter(String counterId, {DateTime? date, int delta = 1}) {
    final targetDate = date ?? DateTime.now();
    final key = formatTrackerDateKey(targetDate);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.visitCounters.map((c) {
      if (c.id != counterId) return c;
      final map = Map<String, int>.from(c.dailyCounts);
      final updated = ((map[key] ?? 0) + delta).clamp(0, 99);
      if (updated == 0) {
        map.remove(key);
      } else {
        map[key] = updated;
      }
      return c.copyWith(dailyCounts: map, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(visitCounters: next);
    _saveToDisk();
  }

  String addVisitPlaceCounter({
    required String name,
    String emoji = '📍',
    int estimatedUnitWon = 0,
    int colorValue = 0xFF3B6B8C,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '';
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final id = 'vc_${_uuid.v4()}';
    final place = VisitPlaceCounter(
      id: id,
      name: trimmed,
      emoji: emoji.trim().isEmpty ? '📍' : emoji.trim(),
      colorValue: colorValue,
      estimatedUnitWon: estimatedUnitWon.clamp(0, 10000000),
      updatedAtMs: nowMs,
    );
    state = state.copyWith(visitCounters: [...state.visitCounters, place]);
    _saveToDisk();
    return id;
  }

  void updateVisitPlaceCounter({
    required String id,
    required String name,
    required String emoji,
    required int estimatedUnitWon,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.visitCounters.map((c) {
      if (c.id != id) return c;
      return c.copyWith(
        name: name.trim().isEmpty ? c.name : name.trim(),
        emoji: emoji.trim().isEmpty ? c.emoji : emoji.trim(),
        estimatedUnitWon: estimatedUnitWon.clamp(0, 10000000),
        updatedAtMs: nowMs,
      );
    }).toList();
    state = state.copyWith(visitCounters: next);
    _saveToDisk();
  }

  void deleteVisitPlaceCounter(String id) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.visitCounters.map((c) {
      if (c.id != id) return c;
      return c.copyWith(isDeleted: true, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(visitCounters: next);
    _saveToDisk();
  }

  // ---------------------------------------------------------------------------
  // 🎂 음력 기념일 · 경조사 선물/축의금 히스토리 관리
  // ---------------------------------------------------------------------------

  void addGiftHistoryEntry({
    required String eventId,
    required int year,
    required GiftDirection direction,
    int? amountWon,
    required String itemNote,
    String? placeMealNote,
    String? memo,
    AnniversaryKind? defaultKind,
  }) {
    final cleanNote = itemNote.trim();
    final cleanPlace = (placeMealNote != null && placeMealNote.trim().isNotEmpty)
        ? placeMealNote.trim()
        : null;
    final safeAmount = (amountWon != null && amountWon > 0) ? amountWon : null;
    if (cleanNote.isEmpty && cleanPlace == null && safeAmount == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final entry = GiftHistoryEntry(
      id: 'gift_${_uuid.v4()}',
      year: year,
      direction: direction,
      amountWon: safeAmount,
      itemNote: cleanNote,
      placeMealNote: cleanPlace,
      memo: (memo != null && memo.trim().isNotEmpty) ? memo.trim() : null,
      updatedAtMs: nowMs,
    );
    final nextEvents = state.events.map((ev) {
      if (ev.id != eventId) return ev;
      final updatedList = [entry, ...ev.giftHistory]
        ..sort((a, b) {
          final y = b.year.compareTo(a.year);
          return y != 0 ? y : b.updatedAtMs.compareTo(a.updatedAtMs);
        });
      return ev.copyWith(
        anniversaryKind: ev.anniversaryKind ?? defaultKind ?? AnniversaryKind.birthday,
        giftHistory: updatedList,
        updatedAtMs: nowMs,
      );
    }).toList();
    state = state.copyWith(events: nextEvents);
    _saveToDisk();
  }

  void deleteGiftHistoryEntry({
    required String eventId,
    required String entryId,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final nextEvents = state.events.map((ev) {
      if (ev.id != eventId) return ev;
      return ev.copyWith(
        giftHistory: ev.giftHistory.where((g) => g.id != entryId).toList(),
        updatedAtMs: nowMs,
      );
    }).toList();
    state = state.copyWith(events: nextEvents);
    _saveToDisk();
  }

}
