import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/swipe_to_delete.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/shopping_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

/// 초경량 범용 쇼핑 · 장보기 리스트 패널 (가계부 제외 · 한 손 체크 · 카톡 공유 · LWW 동기화)
class ShoppingListPanel extends ConsumerStatefulWidget {
  const ShoppingListPanel({super.key});

  @override
  ConsumerState<ShoppingListPanel> createState() => _ShoppingListPanelState();
}

class _ShoppingListPanelState extends ConsumerState<ShoppingListPanel> {
  final _titleCtrl = TextEditingController();
  final _memoCtrl = TextEditingController();
  String? _selectedGroupId = kShoppingGroupGroceryId; // null = 전체 보기
  bool _showMemoField = false;
  bool _showCompleted = true;
  int? _parkingTargetWon; // null=꺼짐, 10000 / 30000 / 50000 등 무료주차 목표 금액

  @override
  void dispose() {
    _titleCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  void _submitNewItem(AppStateNotifier notifier) {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final targetGroup = _selectedGroupId ?? kShoppingGroupGroceryId;
    notifier.addShoppingItem(
      groupId: targetGroup,
      title: title,
      memo: _memoCtrl.text.trim(),
    );
    _titleCtrl.clear();
    _memoCtrl.clear();
  }

  Future<void> _openPriceInputDialog(
    BuildContext context,
    AppStateNotifier notifier,
    ShoppingItem item,
  ) async {
    final priceCtrl = TextEditingController(
      text: item.priceWon != null ? '${item.priceWon}' : '',
    );
    bool autoCheck = !item.isChecked;
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
            void addDelta(int delta) {
              final cur = int.tryParse(priceCtrl.text.replaceAll(',', '').trim()) ?? 0;
              final next = (cur + delta).clamp(0, 99999999);
              priceCtrl.text = '$next';
              setModalState(() {});
            }

            return AlertDialog(
              title: Text(
                '${item.title} 가격 입력',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: priceCtrl,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      final parsed = int.tryParse(
                        priceCtrl.text.replaceAll(',', '').trim(),
                      );
                      notifier.updateShoppingItemPrice(
                        item.id,
                        parsed,
                        autoCheck: autoCheck,
                      );
                      Navigator.of(ctx).pop();
                    },
                    decoration: const InputDecoration(
                      labelText: '가격 (원 · 선택 입력)',
                      hintText: '예: 12800',
                      suffixText: '원',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        label: const Text('+1천'),
                        onPressed: () => addDelta(1000),
                      ),
                      ActionChip(
                        label: const Text('+5천'),
                        onPressed: () => addDelta(5000),
                      ),
                      ActionChip(
                        label: const Text('+1만'),
                        onPressed: () => addDelta(10000),
                      ),
                      ActionChip(
                        label: const Text('지우기'),
                        onPressed: () {
                          priceCtrl.clear();
                          setModalState(() {});
                        },
                      ),
                    ],
                  ),
                  if (!item.isChecked) ...[
                    const SizedBox(height: 6),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: autoCheck,
                      onChanged: (v) => setModalState(() => autoCheck = v ?? true),
                      title: const Text(
                        '입력과 동시에 장바구니 담음(체크)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('취소'),
                ),
                FilledButton(
                  onPressed: () {
                    final parsed = int.tryParse(
                      priceCtrl.text.replaceAll(',', '').trim(),
                    );
                    notifier.updateShoppingItemPrice(
                      item.id,
                      parsed,
                      autoCheck: autoCheck,
                    );
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('확인'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      priceCtrl.dispose();
    }
  }

  Widget _buildPricePill(
    BuildContext context,
    AppStateNotifier notifier,
    ShoppingItem item,
  ) {
    final hasPrice = item.priceWon != null && item.priceWon! > 0;
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: () => _openPriceInputDialog(context, notifier, item),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: hasPrice
              ? (item.isChecked
                  ? AppColors.emeraldSoft.withValues(alpha: 0.8)
                  : AppColors.primarySoft.withValues(alpha: 0.7))
              : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: hasPrice
                ? (item.isChecked ? AppColors.emerald : AppColors.primary)
                : Theme.of(context).dividerColor,
          ),
        ),
        child: Text(
          hasPrice ? formatWonSimple(item.priceWon!) : '₩',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: hasPrice
                ? (item.isChecked ? AppColors.emerald : AppColors.primary)
                : Theme.of(context).hintColor,
          ),
        ),
      ),
    );
  }

  Future<void> _openAddGroupDialog(BuildContext context, AppStateNotifier notifier) async {
    final nameCtrl = TextEditingController();
    final emojiCtrl = TextEditingController(text: '🏷');
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('새 쇼핑 그룹 추가', style: TextStyle(fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '그룹 이름 (예: 다이소, 코스트코, 약국)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: emojiCtrl,
                decoration: const InputDecoration(
                  labelText: '아이콘 이모지 (선택)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final createdId = notifier.addShoppingGroup(
                  name: name,
                  emoji: emojiCtrl.text.trim(),
                );
                if (mounted) {
                  setState(() => _selectedGroupId = createdId);
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('추가'),
            ),
          ],
        ),
      );
    } finally {
      nameCtrl.dispose();
      emojiCtrl.dispose();
    }
  }

  Future<void> _openEditFavoritesDialog(
    BuildContext context,
    AppStateNotifier notifier,
    List<String> favorites,
  ) async {
    final addCtrl = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
            final currentFavs = ref.watch(appStateProvider).shoppingFavorites;
            return AlertDialog(
              title: const Text('자주 사는 물건 편집', style: TextStyle(fontWeight: FontWeight.w700)),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: addCtrl,
                              decoration: const InputDecoration(
                                labelText: '자주 사는 품목 추가',
                                hintText: '예: 콩나물, 칫솔',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () {
                              final txt = addCtrl.text.trim();
                              if (txt.isEmpty) return;
                              notifier.toggleShoppingFavorite(txt);
                              addCtrl.clear();
                              setModalState(() {});
                            },
                            child: const Text('추가'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: currentFavs
                            .map(
                              (fav) => InputChip(
                                label: Text(fav),
                                onDeleted: () {
                                  notifier.toggleShoppingFavorite(fav);
                                  setModalState(() {});
                                },
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('닫기'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      addCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);

    final groups = state.visibleShoppingGroups;
    final groupMap = {for (final g in groups) g.id: g};
    final effectiveGroupId =
        (_selectedGroupId != null && groupMap.containsKey(_selectedGroupId))
            ? _selectedGroupId
            : null;

    final allItems = state.visibleShoppingItems;
    final scopedItems = effectiveGroupId == null
        ? allItems
        : allItems.where((it) => it.groupId == effectiveGroupId).toList();
    final activeItems = scopedItems.where((it) => !it.isChecked).toList();
    final checkedItems = scopedItems.where((it) => it.isChecked).toList();
    final activeTitlesLower = activeItems.map((e) => e.title.toLowerCase()).toSet();

    final currentGroupLabel = effectiveGroupId == null
        ? l10n.t('전체 쇼핑', 'All Shopping')
        : groupMap[effectiveGroupId]!.displayLabel;

    final showFavoritesBar = effectiveGroupId == null ||
        effectiveGroupId == kShoppingGroupGroceryId;

    final checkedPriceSum = checkedItems.fold<int>(
      0,
      (sum, it) => sum + (it.priceWon ?? 0),
    );
    final anyPriceEntered = scopedItems.any((it) => (it.priceWon ?? 0) > 0);
    final showPriceTotalBar = anyPriceEntered || _parkingTargetWon != null;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
          children: [
            // 1) 용도별 그룹 필터 칩 (전체 · 장보기 · 문구·교재 · 의류·잡화 · 온라인 + 커스텀 그룹)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(l10n.t('전체 (${allItems.where((i) => !i.isChecked).length})', 'All')),
                      selected: effectiveGroupId == null,
                      onSelected: (_) => setState(() => _selectedGroupId = null),
                    ),
                  ),
                  ...groups.map((grp) {
                    final cnt = allItems
                        .where((i) => i.groupId == grp.id && !i.isChecked)
                        .length;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onLongPress: grp.isDefault
                            ? null
                            : () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text('${grp.displayLabel} 그룹 삭제'),
                                    content: const Text(
                                      '이 그룹을 삭제하시겠습니까?\n들어 있던 품목은 장보기 그룹으로 안전하게 이동됩니다.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: const Text('취소'),
                                      ),
                                      FilledButton(
                                        style: AppButtonStyles.dangerFilled,
                                        onPressed: () => Navigator.of(ctx).pop(true),
                                        child: const Text('삭제'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true && mounted) {
                                  notifier.deleteShoppingGroup(grp.id);
                                  setState(() => _selectedGroupId = kShoppingGroupGroceryId);
                                }
                              },
                        child: ChoiceChip(
                          label: Text(cnt > 0 ? '${grp.displayLabel} ($cnt)' : grp.displayLabel),
                          selected: effectiveGroupId == grp.id,
                          onSelected: (_) => setState(() => _selectedGroupId = grp.id),
                        ),
                      ),
                    );
                  }),
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 16),
                    label: Text(l10n.t('그룹', 'Group')),
                    onPressed: () => _openAddGroupDialog(context, notifier),
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    avatar: const Icon(Icons.local_parking_rounded, size: 15),
                    label: Text(
                      _parkingTargetWon != null
                          ? '주차 ${_parkingTargetWon! ~/ 10000}만'
                          : '무료주차',
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _parkingTargetWon != null,
                    onSelected: (v) {
                      setState(() => _parkingTargetWon = v ? 30000 : null);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 2) 초경량 1줄 빠른 입력 바
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _titleCtrl,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submitNewItem(notifier),
                    decoration: InputDecoration(
                      hintText: effectiveGroupId == kShoppingGroupStudyId
                          ? l10n.t('살 문구·교재 입력 (예: 수능특강 수학)', 'Add stationery / books')
                          : (effectiveGroupId == kShoppingGroupFashionId
                              ? l10n.t('살 의류·잡화 입력 (예: 흰색 운동화 270)', 'Add clothing / shoes')
                              : l10n.t('살 물건 입력 (예: 두부 2모, 대파)', 'Add item to buy')),
                      isDense: true,
                      suffixIcon: IconButton(
                        tooltip: l10n.t('수량·메모 입력 토글', 'Toggle note'),
                        onPressed: () => setState(() => _showMemoField = !_showMemoField),
                        icon: Icon(
                          _showMemoField ? Icons.notes_rounded : Icons.note_add_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => _submitNewItem(notifier),
                  child: Text(l10n.t('담기', 'Add')),
                ),
              ],
            ),
            if (_showMemoField) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _memoCtrl,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submitNewItem(notifier),
                decoration: InputDecoration(
                  hintText: l10n.t('수량 · 매장 메모 (선택, 예: 2개, 시장 야채가게)', 'Quantity / store note (optional)'),
                  isDense: true,
                ),
              ),
            ],
            const SizedBox(height: 12),

            // 3) 자주 사는 물건 1탭 즐겨찾기 칩 (장보기 / 전체)
            if (showFavoritesBar) ...[
              Wrap(
                spacing: 6,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l10n.t('⭐ 자주 사는 물건 (1탭 바로 담기)', '⭐ Quick-Add Favorites'),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () => _openEditFavoritesDialog(
                      context,
                      notifier,
                      state.shoppingFavorites,
                    ),
                    child: Text(l10n.t('편집', 'Edit'), style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: state.shoppingFavorites.map((fav) {
                  final alreadyIn = activeTitlesLower.contains(fav.toLowerCase());
                  return ActionChip(
                    avatar: Icon(
                      alreadyIn ? Icons.check_rounded : Icons.add_rounded,
                      size: 15,
                      color: alreadyIn ? AppColors.emerald : AppColors.primary,
                    ),
                    label: Text(
                      fav,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: alreadyIn ? AppColors.emerald : null,
                      ),
                    ),
                    onPressed: () {
                      if (!alreadyIn) {
                        notifier.addShoppingItem(
                          groupId: effectiveGroupId ?? kShoppingGroupGroceryId,
                          title: fav,
                        );
                      }
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
            ],

            // 4) 남은 구매 품목
            Text(
              l10n.t('살 물건 (${activeItems.length})', 'To Buy (${activeItems.length})'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
            ),
            const SizedBox(height: 8),
            if (activeItems.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Text(
                  l10n.t(
                    '남은 구매 품목이 없습니다. 위에서 품목을 입력하거나 자주 사는 물건을 1탭으로 담아 보세요.',
                    'No items left to buy. Add an item above or tap a favorite chip.',
                  ),
                  style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                ),
              )
            else
              ...activeItems.map((it) {
                final grp = groupMap[it.groupId];
                return SwipeToDeleteWrapper(
                  dismissKey: ValueKey('swipe_shop_${it.id}'),
                  itemTitle: it.title,
                  isTodo: true,
                  onConfirmedDelete: () => notifier.deleteShoppingItem(it.id),
                  child: Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      leading: Checkbox(
                        value: it.isChecked,
                        onChanged: (_) => notifier.toggleShoppingItemChecked(it.id),
                      ),
                      title: Text(
                        it.title,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      subtitle: (it.memo != null && it.memo!.isNotEmpty) ||
                              (effectiveGroupId == null && grp != null)
                          ? Text(
                              [
                                if (effectiveGroupId == null && grp != null) grp.displayLabel,
                                if (it.memo != null && it.memo!.isNotEmpty) it.memo!,
                              ].join(' · '),
                              style: const TextStyle(fontSize: 11.5),
                            )
                          : null,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildPricePill(context, notifier, it),
                          IconButton(
                            tooltip: l10n.t('삭제', 'Delete'),
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            padding: EdgeInsets.zero,
                            onPressed: () => notifier.deleteShoppingItem(it.id),
                            icon: const Icon(Icons.close_rounded, size: 17),
                          ),
                        ],
                      ),
                      onTap: () => notifier.toggleShoppingItemChecked(it.id),
                    ),
                  ),
                );
              }),

            // 5) 구매 완료 섹션
            if (checkedItems.isNotEmpty) ...[
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _showCompleted = !_showCompleted),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        _showCompleted
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.keyboard_arrow_right_rounded,
                        size: 20,
                        color: AppColors.emerald,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        l10n.t(
                          '✓ 구매 완료 (${checkedItems.length})',
                          '✓ Purchased (${checkedItems.length})',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: AppColors.emerald,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_showCompleted)
                ...checkedItems.map((it) {
                  return Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.4),
                    child: ListTile(
                      dense: true,
                      leading: Checkbox(
                        value: true,
                        onChanged: (_) => notifier.toggleShoppingItemChecked(it.id),
                      ),
                      title: Text(
                        it.title,
                        style: const TextStyle(
                          decoration: TextDecoration.lineThrough,
                          color: Colors.grey,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildPricePill(context, notifier, it),
                          IconButton(
                            tooltip: l10n.t('삭제', 'Delete'),
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            padding: EdgeInsets.zero,
                            onPressed: () => notifier.deleteShoppingItem(it.id),
                            icon: const Icon(Icons.close_rounded, size: 17, color: Colors.grey),
                          ),
                        ],
                      ),
                      onTap: () => notifier.toggleShoppingItemChecked(it.id),
                    ),
                  );
                }),
            ],

            // 5-1) 조건부 하단 담은 금액 합계 & 무료주차 계산기 바
            if (showPriceTotalBar) ...[
              const SizedBox(height: 14),
              Builder(
                builder: (context) {
                  final target = _parkingTargetWon;
                  final reached = target != null && checkedPriceSum >= target;
                  final remaining = target != null ? (target - checkedPriceSum) : 0;
                  final accent = reached ? AppColors.emerald : AppColors.amberDark;
                  final bg = reached
                      ? AppColors.emeraldSoft.withValues(alpha: 0.65)
                      : AppColors.amberSoft.withValues(alpha: 0.65);

                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.4),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '🛒 담은 금액 합계 (${checkedItems.where((i) => (i.priceWon ?? 0) > 0).length}건)',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: accent,
                              ),
                            ),
                            Text(
                              formatWonSimple(checkedPriceSum),
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              '무료주차 기준:',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                            ),
                            for (final preset in <int?>[null, 10000, 30000, 50000])
                              ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  preset == null ? '끄기' : '${preset ~/ 10000}만',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: _parkingTargetWon == preset,
                                onSelected: (_) =>
                                    setState(() => _parkingTargetWon = preset),
                              ),
                          ],
                        ),
                        if (target != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            reached
                                ? '✓ ${target ~/ 10000}만원 무료주차 달성! (+${formatWonSimple(checkedPriceSum - target)} 여유)'
                                : '🚗 ${target ~/ 10000}만원 무료주차까지 ${formatWonSimple(remaining)} 남았습니다.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],

            // 6) 하단 공유 · 완료 비우기 액션 바 (Wrap으로 소형 화면 안전)
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                FilledButton.icon(
                  style: AppButtonStyles.toolbarFilled,
                  onPressed: scopedItems.isEmpty
                      ? null
                      : () async {
                          final shareText = formatShoppingShareText(
                            groupLabel: currentGroupLabel,
                            items: scopedItems,
                          );
                          final ok = await NativePlatformBridge.openNativeShareSheet(shareText);
                          if (context.mounted && !ok) {
                            await Clipboard.setData(ClipboardData(text: shareText));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    l10n.t('쇼핑 목록이 클립보드에 복사되었습니다.', 'Shopping list copied.'),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  icon: const Icon(Icons.share_rounded, size: 15),
                  label: Text(l10n.t('공유', 'Share')),
                ),
                if (checkedItems.isNotEmpty)
                  OutlinedButton.icon(
                    style: AppButtonStyles.toolbarOutlined,
                    onPressed: () => notifier.clearCheckedShoppingItems(
                      groupId: effectiveGroupId,
                    ),
                    icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                    label: Text(l10n.t('구매 완료 비우기 (${checkedItems.length})', 'Clear Checked')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
