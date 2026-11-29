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

class TodoTabView extends ConsumerWidget {
  const TodoTabView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                                    fontWeight: FontWeight.w800,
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
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${l10n.t('마감일', 'Due')}: ${DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(td.dueDate)}${td.dueTime != null ? ' ${td.dueTime}' : ''}  ·  ${cat?.name ?? l10n.t('일반', 'General')}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).textTheme.bodySmall?.color,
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
                      onPressed: () => showEventOrTodoEditor(
                        context,
                        initialDate: td.dueDateOnly,
                        existingTodo: td,
                      ),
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
                    '${l10n.t('마감일', 'Due')}: ${DateFormat('yyyy.MM.dd').format(td.dueDate)} · ${l10n.t('완료되어 잔여 알림 종료됨', 'Completed · reminders cleared')}',
                  ),
                ),
              ),
            ))
        .toList();

    final totalCount = activeTodos.length + doneTodos.length;
    final progressRate = totalCount == 0 ? 0.0 : doneTodos.length / totalCount;

    final progressSummaryCard = Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.t('할 일 달성률', 'Completion Progress'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
                Text(
                  '${doneTodos.length} / $totalCount (${(progressRate * 100).round()}%)  ·  ${l10n.t('진행 중 ${activeTodos.length}', 'Active ${activeTodos.length}')}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.emerald,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progressRate,
              minHeight: 8,
              borderRadius: BorderRadius.circular(999),
              color: AppColors.emerald,
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('마감일 할 일 (To-Do)', 'Due To-Dos'), style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          FilledButton.tonalIcon(
            onPressed: () => showEventOrTodoEditor(
              context,
              initialDate: state.selectedDate,
              startAsTodo: true,
            ),
            icon: const Icon(Icons.add_task_rounded),
            label: Text(l10n.t('새 할 일', 'New To-Do')),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: LayoutBuilder(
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
                      Text(
                        l10n.t('진행 중 (${activeTodos.length})', 'Active (${activeTodos.length})'),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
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
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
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
                  if (spec.isTabletOrLarger) progressSummaryCard,
                  Text(
                    l10n.t('진행 중 (${activeTodos.length})', 'Active (${activeTodos.length})'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  const SizedBox(height: 10),
                  ...activeWidgets,
                  const SizedBox(height: 20),
                  Text(
                    l10n.t('완료됨 (${doneTodos.length})', 'Completed (${doneTodos.length})'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  ...doneWidgets,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
