import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/calendar_stickers.dart';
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
      return CalendarContextTrigger(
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
          child: ListTile(
            leading: Checkbox(
              value: td.isCompleted,
              onChanged: (_) => notifier.toggleTodoCompleted(td.id),
            ),
            title: Row(
              children: [
                if (td.isMustKeep) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: emphColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      '★ 필수',
                      style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                if (td.stickerId != null) ...[
                  CalendarStickerBadge(stickerId: td.stickerId!, size: 18),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(td.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  '마감일: ${DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(td.dueDate)}${td.dueTime != null ? ' ${td.dueTime}' : ''}  ·  ${cat?.name ?? '일반'}',
                ),
                if (td.memo != null && td.memo!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    td.memo!,
                    style: const TextStyle(fontSize: 13, height: 1.45),
                  ),
                ],
                const SizedBox(height: 6),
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
                              '미리알림 · $r',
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
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.share_rounded, size: 20),
                  tooltip: '할 일 옵션 공유',
                  onPressed: () => showTodoSmartShareSheet(context, td),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => showEventOrTodoEditor(
                    context,
                    initialDate: td.dueDateOnly,
                    existingTodo: td,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }).toList();

    final doneWidgets = doneTodos
        .map((td) => Card(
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
                subtitle: Text('마감일: ${DateFormat('yyyy.MM.dd').format(td.dueDate)} · 완료되어 잔여 알림 종료됨'),
              ),
            ))
        .toList();

    final totalCount = activeTodos.length + doneTodos.length;
    final progressRate = totalCount == 0 ? 0.0 : doneTodos.length / totalCount;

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
      body: spec.isTabletOrLarger
          ? Row(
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
                      Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.t('할 일 달성률', 'Completion Progress'),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${doneTodos.length} / $totalCount (${(progressRate * 100).round()}%)',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.emerald),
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
                      ),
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
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(l10n.t('진행 중 (${activeTodos.length})', 'Active (${activeTodos.length})'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 8),
                ...activeWidgets,
                const SizedBox(height: 20),
                Text(l10n.t('완료됨 (${doneTodos.length})', 'Completed (${doneTodos.length})'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 8),
                ...doneWidgets,
              ],
            ),
    );
  }
}
