import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/calendar_stickers.dart';
import '../../core/widgets/swipe_to_delete.dart';
import '../../data/local/app_state_controller.dart';
import '../calendar/calendar_context_menu.dart';
import '../calendar/event_editor_dialog.dart';
import '../share_and_maps/smart_share_sheet.dart';
import 'shopping_list_panel.dart';
import 'todo_memo_board.dart';

/// 할 일 탭 내부 세그먼트 상태 (false = 할 일·메모, true = 쇼핑 리스트)
final todoShowShoppingSegmentProvider = StateProvider<bool>((ref) => false);

class TodoTabView extends ConsumerStatefulWidget {
  const TodoTabView({super.key});

  @override
  ConsumerState<TodoTabView> createState() => _TodoTabViewState();
}

class _TodoTabViewState extends ConsumerState<TodoTabView> {
  bool _memoBoardMode = false;

  Future<void> _confirmAndDeleteTodo(
    BuildContext context,
    AppStateNotifier notifier,
    AppL10n l10n,
    String id,
    String title,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('할 일 삭제', 'Delete To-Do'), style: const TextStyle(fontWeight: FontWeight.w700)),
        content: Text(l10n.t('"$title" 할 일을 삭제하시겠습니까?\n삭제 후에도 하단 Undo로 바로 되돌릴 수 있습니다.', 'Delete "$title"?\nYou can still undo immediately.')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.t('취소', 'Cancel'))),
          FilledButton(
            style: AppButtonStyles.dangerFilled,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.t('삭제', 'Delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      notifier.deleteTodo(id);
    }
  }

  Future<void> _openFixedExpensePresets(
    BuildContext context,
    AppStateNotifier notifier,
    AppL10n l10n,
  ) async {
    const presets = [
      ('월세 이체', 650000, 25),
      ('통신비 자동이체', 55000, 15),
      ('신용카드 결제일', 500000, 14),
      ('OTT · 클라우드 구독 갱신', 17000, 12),
      ('적금 자동이체', 300000, 26),
    ];
    await showAdaptiveModal<void>(
      context: context,
      maxWidth: 460,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.payments_rounded, color: AppColors.amberDark),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.t('고정 지출 · 구독 리마인더 1탭 추가', 'Fixed Expense & Subscription Presets'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.of(ctx).pop(), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              Text(
                l10n.t('매월 반복 + 하루 전/당일 알림 + 미완료 자동 이월로 등록됩니다.', 'Added as monthly recurring To-Do with auto-rollover & reminders.'),
                style: TextStyle(fontSize: 12.5, color: Theme.of(ctx).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              ...presets.map((p) {
                final fmtWon = NumberFormat('#,###').format(p.$2);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Theme.of(ctx).colorScheme.outline.withValues(alpha: 0.5)),
                    ),
                    title: Text(p.$1, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                    subtitle: Text('매월 ${p.$3}일 · 예정 $fmtWon원'),
                    trailing: FilledButton.tonal(
                      onPressed: () {
                        notifier.addFixedExpensePreset(title: p.$1, amountWon: p.$2, dayOfMonth: p.$3);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text("'${p.$1}' 고정 지출 리마인더가 추가되었습니다.")),
                        );
                        Navigator.of(ctx).pop();
                      },
                      child: Text(l10n.t('추가', 'Add')),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);
    final catMap = {for (final c in state.categories) c.id: c};
    final activeTodos = state.visibleTodos.where((t) => !t.isCompleted).toList()
      ..sort((a, b) {
        final mk = (b.isMustKeep ? 1 : 0).compareTo(a.isMustKeep ? 1 : 0);
        if (mk != 0) return mk;
        return a.dueDateOnly.compareTo(b.dueDateOnly);
      });
    final doneTodos = state.visibleTodos.where((t) => t.isCompleted).toList();
    final activeShoppingCount =
        state.visibleShoppingItems.where((i) => !i.isChecked).length;
    final showShoppingPref = ref.watch(todoShowShoppingSegmentProvider);
    final showShoppingNow = state.enableShoppingList && showShoppingPref;
    final spec = AdaptiveLayoutSpec.of(context);

    final activeWidgets = activeTodos.map((td) {
      final cat = catMap[td.categoryId];
      final emphColor = Color(
        td.emphasisColorValue ?? CalendarStickerCatalog.defaultMustKeepColorValue,
      );
      return SwipeToDeleteWrapper(
        dismissKey: ValueKey('swipe_todo_active_${td.id}'),
        itemTitle: td.title,
        isTodo: true,
        onConfirmedDelete: () => notifier.deleteTodo(td.id),
        child: CalendarContextTrigger(
          onOpenMenu: (pos) => showTodoContextMenu(
            context: context,
            ref: ref,
            todo: td,
            globalPosition: pos,
          ),
          child: Card(
          margin: const EdgeInsets.only(bottom: 10),
          shape: td.isMustKeep
              ? RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: emphColor, width: 1.6),
                )
              : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: td.isCompleted,
                  onChanged: (_) => notifier.toggleTodoCompleted(td.id),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (td.isMustKeep || td.stickerId != null) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (td.isMustKeep)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: emphColor,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  l10n.t('★ 필수', '★ Must-Keep'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            if (td.stickerId != null)
                              CalendarStickerBadge(stickerId: td.stickerId!, size: 18),
                          ],
                        ),
                        const SizedBox(height: 5),
                      ],
                      Text(
                        td.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        td.isFreeMemo
                            ? '${l10n.t('자유 메모', 'Free Note')}  ·  ${cat?.name ?? l10n.t('일반', 'General')}'
                            : '${l10n.t('마감일', 'Due')}: ${DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(td.dueDate)}${td.dueTime != null ? ' ${td.dueTime}' : ''}  ·  ${cat?.name ?? l10n.t('일반', 'General')}${td.repeatRule != null ? '  ·  ${td.repeatRule == 'DAILY' ? '매일' : td.repeatRule == 'WEEKLY' ? '매주' : '매월'}' : ''}${td.amountWon != null && td.amountWon! > 0 ? '  ·  ${NumberFormat('#,###').format(td.amountWon)}원' : ''}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: td.isFreeMemo
                              ? AppColors.amberDark
                              : Theme.of(context).textTheme.bodySmall?.color,
                          fontWeight: td.isFreeMemo ? FontWeight.w700 : null,
                        ),
                      ),
                      if (td.memo != null && td.memo!.trim().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          td.memo!,
                          style: const TextStyle(fontSize: 13, height: 1.45),
                        ),
                      ],
                      if (td.reminders.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: td.reminders
                              .map((r) => Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.primarySoft,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${l10n.t('미리알림', 'Alert')} · $r',
                                      style: const TextStyle(
                                        color: AppColors.primary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.share_rounded, size: 20),
                      tooltip: l10n.t('할 일 옵션 공유', 'Share To-Do'),
                      onPressed: () => showTodoSmartShareSheet(context, td),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      tooltip: l10n.t('수정', 'Edit'),
                      onPressed: () {
                        if (td.isFreeMemo) {
                          showQuickNoteEditorSheet(context, ref, existing: td);
                        } else {
                          showEventOrTodoEditor(
                            context,
                            initialDate: td.dueDateOnly,
                            existingTodo: td,
                          );
                        }
                      },
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.coral),
                      tooltip: l10n.t('삭제', 'Delete'),
                      onPressed: () => _confirmAndDeleteTodo(context, notifier, l10n, td.id, td.title),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        ),
      );
    }).toList();

    final doneWidgets = doneTodos
        .map((td) => SwipeToDeleteWrapper(
              dismissKey: ValueKey('swipe_todo_done_${td.id}'),
              itemTitle: td.title,
              isTodo: true,
              backgroundMargin: const EdgeInsets.only(bottom: 8),
              onConfirmedDelete: () => notifier.deleteTodo(td.id),
              child: Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Checkbox(
                    value: true,
                    onChanged: (_) => notifier.toggleTodoCompleted(td.id),
                  ),
                  title: Text(
                    td.title,
                    style: const TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey),
                  ),
                  subtitle: Text(
                    td.isFreeMemo
                        ? '📝 ${l10n.t('자유 메모 · 완료 처리됨', 'Free Note · Completed')}'
                        : '${l10n.t('마감일', 'Due')}: ${DateFormat('yyyy.MM.dd').format(td.dueDate)} · ${l10n.t('완료되어 잔여 알림 종료됨', 'Completed · reminders cleared')}',
                  ),
                  trailing: IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.coral),
                    tooltip: l10n.t('삭제', 'Delete'),
                    onPressed: () => _confirmAndDeleteTodo(context, notifier, l10n, td.id, td.title),
                  ),
                ),
              ),
            ))
        .toList();

    // 달성률 집계는 마감일이 있는 할 일만 계산 (날짜 없는 자유 메모는 제외)
    final datedActiveCount = activeTodos.where((t) => !t.isFreeMemo).length;
    final datedDoneCount = doneTodos.where((t) => !t.isFreeMemo).length;
    final totalCount = datedActiveCount + datedDoneCount;
    final progressRate = totalCount == 0 ? 0.0 : datedDoneCount / totalCount;
    final plannedFixedExpenseWon = activeTodos.fold<int>(0, (sum, t) => sum + (t.amountWon ?? 0));

    final quickMemoBar = Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showQuickNoteEditorSheet(context, ref),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Row(
            children: [
              const Icon(Icons.sticky_note_2_outlined, size: 18, color: AppColors.amberDark),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.t('빠른 자유 메모 남기기… (달력 미표시 · 1탭 승격 가능)', 'Jot a quick free note…'),
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).hintColor,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.add_circle_outline_rounded, size: 18, color: AppColors.primary),
            ],
          ),
        ),
      ),
    );

    final progressSummaryCard = Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.t('할 일 달성률', 'Completion Progress'),
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                Text(
                  '$datedDoneCount / $totalCount (${(progressRate * 100).round()}%)  ·  ${l10n.t('진행 중 $datedActiveCount', 'Active $datedActiveCount')}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.emerald,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: progressRate,
              minHeight: 6,
              borderRadius: BorderRadius.circular(999),
              color: AppColors.emerald,
            ),
            if (plannedFixedExpenseWon > 0) ...[
              const SizedBox(height: 6),
              Text(
                '💰 ${l10n.t('예정 고정 지출 · 구독 합계', 'Planned Fixed Expenses')}: ${NumberFormat('#,###').format(plannedFixedExpenseWon)}원',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.amberDark),
              ),
            ],
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          showShoppingNow
              ? l10n.t('🛍 쇼핑 리스트', '🛍 Shopping List')
              : l10n.t('할 일 · 메모', 'To-Do & Notes'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (!showShoppingNow) ...[
            IconButton(
              tooltip: _memoBoardMode
                  ? l10n.t('리스트 보기로 전환', 'Switch to List View')
                  : l10n.t('포스트잇 메모 보드로 전환', 'Switch to Post-it Memo Board'),
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _memoBoardMode = !_memoBoardMode),
              icon: Icon(
                _memoBoardMode ? Icons.view_list_rounded : Icons.grid_view_rounded,
              ),
            ),
            if (spec.isCompact)
              IconButton(
                tooltip: l10n.t('고정비 프리셋', 'Fixed Expenses'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _openFixedExpensePresets(context, notifier, l10n),
                icon: const Icon(Icons.payments_outlined, size: 20),
              )
            else
              OutlinedButton.icon(
                style: AppButtonStyles.toolbarOutlined,
                onPressed: () => _openFixedExpensePresets(context, notifier, l10n),
                icon: const Icon(Icons.payments_outlined, size: 16),
                label: Text(l10n.t('고정비 프리셋', 'Fixed Expenses')),
              ),
            const SizedBox(width: 6),
            FilledButton.tonalIcon(
              style: AppButtonStyles.toolbarFilled,
              onPressed: () => showEventOrTodoEditor(
                context,
                initialDate: state.selectedDate,
                startAsTodo: true,
              ),
              icon: const Icon(Icons.add_task_rounded, size: 16),
              label: Text(l10n.t('새 할 일', 'New')),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      body: Column(
        children: [
          if (state.enableShoppingList)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: false,
                        icon: const Icon(Icons.check_box_outlined, size: 16),
                        label: Text(l10n.t('할 일 (${activeTodos.length})', 'To-Do (${activeTodos.length})')),
                      ),
                      ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                        label: Text(l10n.t('쇼핑 ($activeShoppingCount)', 'Shopping ($activeShoppingCount)')),
                      ),
                    ],
                    selected: {showShoppingNow},
                    onSelectionChanged: (s) =>
                        ref.read(todoShowShoppingSegmentProvider.notifier).state = s.first,
                  ),
                ),
              ),
            ),
          Expanded(
            child: showShoppingNow
                ? const ShoppingListPanel()
                : (_memoBoardMode
                    ? const TodoMemoBoardView()
                    : LayoutBuilder(
                        builder: (context, constraints) {
          // 좌측 NavigationRail/사이드바를 제외한 실제 본문 폭 기준:
          // 가로 모드이면서 본문 폭이 820dp 이상일 때만 2단 좌우 분할 (태블릿 세로 모드는 풀폭 1단!)
          final useSideBySide =
              spec.orientation == Orientation.landscape && constraints.maxWidth >= 820;

          if (useSideBySide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 62,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      quickMemoBar,
                      Text(
                        l10n.t('진행 중 (${activeTodos.length})', 'Active (${activeTodos.length})'),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      const SizedBox(height: 10),
                      ...activeWidgets,
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  flex: 38,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      progressSummaryCard,
                      Text(
                        l10n.t('완료됨 (${doneTodos.length})', 'Completed (${doneTodos.length})'),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      const SizedBox(height: 8),
                      ...doneWidgets,
                    ],
                  ),
                ),
              ],
            );
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  quickMemoBar,
                  if (spec.isTabletOrLarger) progressSummaryCard,
                  Text(
                    l10n.t('진행 중 (${activeTodos.length})', 'Active (${activeTodos.length})'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(height: 10),
                  ...activeWidgets,
                  const SizedBox(height: 20),
                  Text(
                    l10n.t('완료됨 (${doneTodos.length})', 'Completed (${doneTodos.length})'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  ...doneWidgets,
                  ],
                ),
              ),
            );
          },
        )),
          ),
        ],
      ),
    );
  }
}
