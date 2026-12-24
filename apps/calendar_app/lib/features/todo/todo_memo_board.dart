import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/calendar_models.dart';

/// 종이 노트 스타일 빠른 메모 · 할 일 에디터 (색지 6종 · 📌 고정 · 자유 메모 ↔ 마감일 1탭 승격)
Future<void> showQuickNoteEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  TodoItem? existing,
}) {
  return showAdaptiveModal<void>(
    context: context,
    maxWidth: 520,
    builder: (_) => _QuickNoteEditorBody(existing: existing),
  );
}

class _QuickNoteEditorBody extends ConsumerStatefulWidget {
  final TodoItem? existing;
  const _QuickNoteEditorBody({this.existing});

  @override
  ConsumerState<_QuickNoteEditorBody> createState() =>
      _QuickNoteEditorBodyState();
}

class _QuickNoteEditorBodyState extends ConsumerState<_QuickNoteEditorBody> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _memoCtrl;
  late bool _isFreeMemo;
  late bool _isPinned;
  late int? _noteColorValue;
  late DateTime _dueDate;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    final now = DateTime.now();
    _titleCtrl = TextEditingController(text: ex?.title ?? '');
    _memoCtrl = TextEditingController(text: ex?.memo ?? '');
    _isFreeMemo = ex?.isFreeMemo ?? true;
    _isPinned = ex?.isPinned ?? false;
    _noteColorValue = ex?.noteColorValue ?? 0xFFFEF9C3;
    _dueDate = ex?.dueDateOnly ?? DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final title = _titleCtrl.text.trim();
    final body = _memoCtrl.text.trim();
    if (title.isEmpty && body.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final state = ref.read(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final ex = widget.existing;
    final calId = ex?.calendarId ??
        (state.calendars.isNotEmpty
            ? state.calendars.first.id
            : 'cal_google_primary');
    final catId = ex?.categoryId ??
        (state.categories.isNotEmpty
            ? state.categories.first.id
            : 'cat_personal');

    final resolvedTitle =
        title.isNotEmpty ? title : body.split('\n').first.trim();

    final todo = (ex != null)
        ? ex.copyWith(
            title: resolvedTitle,
            memo: body,
            dueDate: _dueDate,
            reminders: _isFreeMemo
                ? const []
                : (ex.reminders.isEmpty ? const ['당일 09:00'] : ex.reminders),
            isFreeMemo: _isFreeMemo,
            isPinned: _isPinned,
            noteColorValue: _noteColorValue,
            clearNoteColor: _noteColorValue == null,
            updatedAtMs: nowMs,
          )
        : TodoItem(
            id: const Uuid().v4(),
            calendarId: calId,
            categoryId: catId,
            title: resolvedTitle,
            memo: body.isNotEmpty ? body : null,
            dueDate: _dueDate,
            reminders: _isFreeMemo ? const [] : const ['당일 09:00'],
            isFreeMemo: _isFreeMemo,
            isPinned: _isPinned,
            noteColorValue: _noteColorValue,
            updatedAtMs: nowMs,
          );

    notifier.saveTodo(todo);
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    if (ex != null && ex.isFreeMemo != _isFreeMemo) {
      messenger?.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            _isFreeMemo
                ? '자유 메모로 전환되었습니다 (달력 미표시 · 알림 해제)'
                : '${_dueDate.month}월 ${_dueDate.day}일 달력에 할 일로 반영되었습니다',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final paperBg = _noteColorValue != null
        ? Color(_noteColorValue!).withValues(alpha: isDark ? 0.22 : 1.0)
        : Theme.of(context).colorScheme.surface;

    return SafeArea(
      child: Container(
        decoration: BoxDecoration(
          color: paperBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : Colors.black.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _isFreeMemo
                          ? '자유 메모 · 달력 미표시'
                          : '할 일 · ${_dueDate.month}/${_dueDate.day} 마감',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip: _isPinned ? '고정 해제' : '상단 고정',
                    onPressed: () => setState(() => _isPinned = !_isPinned),
                    icon: Icon(
                      _isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                      color: _isPinned ? AppColors.amberDark : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleCtrl,
                autofocus: widget.existing == null,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                decoration: const InputDecoration(
                  hintText: '제목 (비워두면 본문 첫 줄 자동 사용)',
                  border: InputBorder.none,
                  filled: false,
                ),
              ),
              const Divider(height: 12),
              TextField(
                controller: _memoCtrl,
                maxLines: 7,
                minLines: 4,
                style: const TextStyle(fontSize: 14, height: 1.55),
                decoration: const InputDecoration(
                  hintText: '자유롭게 메모를 적어보세요… (체크리스트, 참고 공지, 아이디어)',
                  border: InputBorder.none,
                  filled: false,
                ),
              ),
              const SizedBox(height: 12),

              // 색지 팔레트 6종
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('색지:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ...kTodoNotePaperColors.map((c) {
                    final selected = _noteColorValue == c;
                    return GestureDetector(
                      onTap: () => setState(() => _noteColorValue = c),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: c != null ? Color(c) : Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? AppColors.primary : Colors.black26,
                            width: selected ? 2.5 : 1.2,
                          ),
                        ),
                        child: selected
                            ? const Icon(Icons.check_rounded, size: 15, color: AppColors.primary)
                            : null,
                      ),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 14),

              // 하단 툴바 (Wrap으로 소형 화면 안전)
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        if (_isFreeMemo) {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _dueDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null && mounted) {
                            setState(() {
                              _dueDate = picked;
                              _isFreeMemo = false;
                            });
                          }
                        } else {
                          setState(() => _isFreeMemo = true);
                        }
                      },
                      icon: Icon(
                        _isFreeMemo ? Icons.calendar_today_rounded : Icons.notes_rounded,
                        size: 15,
                      ),
                      label: Text(_isFreeMemo ? '마감일 붙이기' : '자유 메모로 전환'),
                    ),
                    FilledButton.icon(
                      onPressed: _save,
                      icon: const Icon(Icons.check_rounded, size: 17),
                      label: const Text('저장'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 2열(모바일) / 3~4열(태블릿·데스크탑) 포스트잇 메모 보드 뷰
class TodoMemoBoardView extends ConsumerStatefulWidget {
  const TodoMemoBoardView({super.key});

  @override
  ConsumerState<TodoMemoBoardView> createState() => _TodoMemoBoardViewState();
}

class _TodoMemoBoardViewState extends ConsumerState<TodoMemoBoardView> {
  String _filter = 'all'; // all | pinned | due | free

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    var items = state.visibleTodos.where((t) => !t.isCompleted).toList()
      ..sort((a, b) {
        final pin = (b.isPinned ? 1 : 0).compareTo(a.isPinned ? 1 : 0);
        if (pin != 0) return pin;
        final mk = (b.isMustKeep ? 1 : 0).compareTo(a.isMustKeep ? 1 : 0);
        if (mk != 0) return mk;
        return b.updatedAtMs.compareTo(a.updatedAtMs);
      });

    if (_filter == 'pinned') {
      items = items.where((t) => t.isPinned).toList();
    } else if (_filter == 'due') {
      items = items.where((t) => !t.isFreeMemo).toList();
    } else if (_filter == 'free') {
      items = items.where((t) => t.isFreeMemo).toList();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 960
            ? 4
            : (constraints.maxWidth >= 640 ? 3 : 2);
        final buckets = List.generate(cols, (_) => <TodoItem>[]);
        for (int i = 0; i < items.length; i++) {
          buckets[i % cols].add(items[i]);
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 92),
          children: [
            // 0.5초 빠른 메모 입력 바
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => showQuickNoteEditorSheet(context, ref),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Theme.of(context).dividerColor, width: 1.2),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.edit_note_rounded, color: AppColors.primary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.t('메모나 할 일 빠르게 적기…', 'Take a quick note or to-do…'),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).hintColor,
                        ),
                      ),
                    ),
                    const Icon(Icons.add_circle_outline_rounded, size: 19, color: AppColors.primary),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 필터 칩
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final entry in const [
                    ('all', '전체'),
                    ('pinned', '📌 고정'),
                    ('due', '📅 마감일 있음'),
                    ('free', '📝 자유 메모'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                        selected: _filter == entry.$1,
                        onSelected: (_) => setState(() => _filter = entry.$1),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (items.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Text(
                  l10n.t('메모가 비어 있습니다. 상단 바를 눌러 포스트잇 메모를 남겨 보세요.', 'No notes yet. Tap above to jot one down.'),
                  style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor),
                ),
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(cols, (colIdx) {
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: colIdx == 0 ? 0 : 5,
                        right: colIdx == cols - 1 ? 0 : 5,
                      ),
                      child: Column(
                        children: buckets[colIdx].map((td) {
                          final bg = td.noteColorValue != null
                              ? Color(td.noteColorValue!).withValues(alpha: isDark ? 0.24 : 1.0)
                              : Theme.of(context).colorScheme.surfaceContainerLowest;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => showQuickNoteEditorSheet(context, ref, existing: td),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: bg,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: td.isPinned
                                        ? AppColors.amberDark.withValues(alpha: 0.65)
                                        : Theme.of(context).dividerColor,
                                    width: td.isPinned ? 1.5 : 1.0,
                                  ),
                                  boxShadow: isDark
                                      ? null
                                      : [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.055),
                                            blurRadius: 8,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: td.isFreeMemo
                                                  ? (isDark
                                                      ? Colors.white.withValues(alpha: 0.12)
                                                      : Colors.black.withValues(alpha: 0.08))
                                                  : AppColors.coral.withValues(alpha: isDark ? 0.22 : 0.10),
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              td.isFreeMemo
                                                  ? '📝 ${l10n.t('자유 메모', 'Note')}'
                                                  : '📅 ${td.dueDateOnly.month}/${td.dueDateOnly.day}',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w600,
                                                color: td.isFreeMemo
                                                    ? Theme.of(context).colorScheme.onSurfaceVariant
                                                    : AppColors.coral,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        InkWell(
                                          borderRadius: BorderRadius.circular(999),
                                          onTap: () => notifier.saveTodo(
                                            td.copyWith(
                                              isPinned: !td.isPinned,
                                              updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                                            ),
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(3),
                                            child: Icon(
                                              td.isPinned
                                                  ? Icons.push_pin_rounded
                                                  : Icons.push_pin_outlined,
                                              size: 15,
                                              color: td.isPinned
                                                  ? AppColors.amberDark
                                                  : Theme.of(context).hintColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      td.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                                    ),
                                    if ((td.memo ?? '').trim().isNotEmpty) ...[
                                      const SizedBox(height: 5),
                                      Text(
                                        td.memo!.trim(),
                                        maxLines: 5,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          height: 1.45,
                                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () => notifier.toggleTodoCompleted(td.id),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                td.isFreeMemo
                                                    ? Icons.check_circle_outline_rounded
                                                    : Icons.check_box_outline_blank_rounded,
                                                size: 15,
                                                color: td.isFreeMemo
                                                    ? Theme.of(context).hintColor
                                                    : AppColors.primary,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                l10n.t('완료', 'Done'),
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: td.isFreeMemo
                                                      ? Theme.of(context).hintColor
                                                      : AppColors.primary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  );
                }),
              ),
          ],
        );
      },
    );
  }
}
