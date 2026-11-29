import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/html_description_cleaner.dart';
import '../../core/widgets/calendar_stickers.dart';
import '../../core/widgets/swipe_to_delete.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/calendar_engine/reminder_scheduler.dart';
import '../../domain/calendar_engine/smart_suggestion_engine.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/models/calendar_models.dart';
import '../share_and_maps/map_selector_dialog.dart';
import '../share_and_maps/smart_share_sheet.dart';
import 'calendar_context_menu.dart';
import 'event_editor_dialog.dart';

class MonthCalendarView extends ConsumerStatefulWidget {
  final bool showInlineDetailPanel;
  final AdaptiveLayoutSpec? layoutSpec;
  const MonthCalendarView({
    super.key,
    required this.showInlineDetailPanel,
    this.layoutSpec,
  });

  @override
  ConsumerState<MonthCalendarView> createState() => _MonthCalendarViewState();
}

class _MonthCalendarViewState extends ConsumerState<MonthCalendarView> {
  DateTime? _hoveredDragDate;

  void _checkMustKeepDropConflict(BuildContext context, String movedEventId) {
    final state = ref.read(appStateProvider);
    final moved = state.events.where((e) => e.id == movedEventId && !e.isDeleted).firstOrNull;
    if (moved == null || moved.isAllDay) return;
    final conflicts = CalendarLayoutEngine.findConflicts(
      startAt: moved.startAt,
      endAt: moved.endAt,
      isAllDay: false,
      existingEvents: state.visibleEvents,
      excludeEventId: moved.id,
    ).where((c) => c.isMustKeep).toList();
    if (conflicts.isEmpty || !context.mounted) return;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.gpp_maybe_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                '필수 일정 보호 경고',
                style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF991B1B)),
              ),
            ),
          ],
        ),
        content: Text(
          "이동한 날짜(${DateFormat('M월 d일').format(moved.startDateOnly)})의 같은 시간에 필수 일정 [★ ${conflicts.first.title}]이 있습니다.\n이동을 되돌리시겠습니까?",
          style: const TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('그대로 유지'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () {
              ref.read(appStateProvider.notifier).undoLatest();
              Navigator.of(ctx).pop();
            },
            child: const Text('이동 되돌리기 (Undo)'),
          ),
        ],
      ),
    );
  }

  List<DateTime> _buildCalendarWeeks(DateTime focusedMonth) {
    final firstOfMonth = DateTime(focusedMonth.year, focusedMonth.month, 1);
    final lastOfMonth = DateTime(focusedMonth.year, focusedMonth.month + 1, 0);
    final leadingDays = firstOfMonth.weekday % 7;
    final totalCellsNeeded = leadingDays + lastOfMonth.day;
    final weekCount = (totalCellsNeeded / 7).ceil().clamp(5, 6);
    final gridStart = DateTime(firstOfMonth.year, firstOfMonth.month, 1 - leadingDays);
    return List.generate(
      weekCount,
      (w) => DateTime(gridStart.year, gridStart.month, gridStart.day + w * 7),
    );
  }

  Future<void> _showAddCategoryDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    int pickedColor = AppColors.primary.toARGB32();
    final palette = [
      AppColors.primary.toARGB32(),
      AppColors.coral.toARGB32(),
      AppColors.sky.toARGB32(),
      AppColors.emerald.toARGB32(),
      AppColors.amber.toARGB32(),
      AppColors.violet.toARGB32(),
    ];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('새 카테고리 추가', style: TextStyle(fontWeight: FontWeight.w800)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: '카테고리 이름', hintText: '예: 학업, 취미, 프로젝트'),
              ),
              const SizedBox(height: 14),
              const Text('대표 색상', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: palette.map((c) {
                  final sel = pickedColor == c;
                  return GestureDetector(
                    onTap: () => setModalState(() => pickedColor = c),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: Color(c),
                      child: sel ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('취소')),
            FilledButton(
              onPressed: () {
                ref.read(appStateProvider.notifier).addCategory(nameCtrl.text, pickedColor);
                Navigator.of(ctx).pop();
              },
              child: const Text('추가'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddTemplateDialog(BuildContext context, WidgetRef ref) async {
    final state = ref.read(appStateProvider);
    final nameCtrl = TextEditingController();
    bool isTodo = false;
    String categoryId = state.categories.first.id;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('새 일정 도장(템플릿) 추가', style: TextStyle(fontWeight: FontWeight.w800)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: '도장 이름', hintText: '예: 오후반 근무, 필라테스, 공과금 납부'),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('마감일 할 일(To-Do) 도장으로 생성'),
                value: isTodo,
                onChanged: (v) => setModalState(() => isTodo = v),
              ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: categoryId,
                decoration: const InputDecoration(labelText: '카테고리'),
                items: state.categories
                    .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setModalState(() => categoryId = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('취소')),
            FilledButton(
              onPressed: () {
                ref.read(appStateProvider.notifier).addTemplate(
                      name: nameCtrl.text,
                      isTodo: isTodo,
                      categoryId: categoryId,
                    );
                Navigator.of(ctx).pop();
              },
              child: const Text('추가'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);
    final weeks = _buildCalendarWeeks(state.focusedMonth);
    final catMap = {for (final c in state.categories) c.id: c};

    final calendarBody = Column(
      children: [
        // 월 이동 헤더 + 월간/주간/일간 뷰 전환 (한국어·영어 모든 화면 폭에서 오버플로우 방지)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      onPressed: () => notifier.changeMonth(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Text(
                      l10n.formatYearMonth(state.focusedMonth),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      overflow: TextOverflow.ellipsis,
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      onPressed: () => notifier.changeMonth(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                    const SizedBox(width: 4),
                    OutlinedButton(
                      onPressed: () => notifier.selectDate(DateTime.now()),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                      ),
                      child: Text(l10n.t('오늘', 'Today'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                    ),
                  ],
                ),
                // 월간 / 주간 / 일간 전환 버튼
                SegmentedButton<CalendarViewMode>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: [
                    ButtonSegment(value: CalendarViewMode.month, label: Text(l10n.t('월간', 'Month'), style: const TextStyle(fontSize: 11))),
                    ButtonSegment(value: CalendarViewMode.week, label: Text(l10n.t('주간', 'Week'), style: const TextStyle(fontSize: 11))),
                    ButtonSegment(value: CalendarViewMode.day, label: Text(l10n.t('일간', 'Day'), style: const TextStyle(fontSize: 11))),
                  ],
                  selected: {state.viewMode},
                  onSelectionChanged: (s) => notifier.setViewMode(s.first),
                ),
              ],
            ),
          ),
        ),

        // 카테고리 필터 칩 + 새 카테고리 추가 버튼
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  avatar: Icon(
                    Icons.star_rounded,
                    size: 16,
                    color: state.showOnlyMustKeep ? Colors.white : const Color(0xFFDC2626),
                  ),
                  label: Text(
                    l10n.t('필수만 보기', 'Must-Keep'),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: state.showOnlyMustKeep ? Colors.white : const Color(0xFFDC2626),
                    ),
                  ),
                  selected: state.showOnlyMustKeep,
                  selectedColor: const Color(0xFFDC2626),
                  checkmarkColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFDC2626)),
                  onSelected: (_) => notifier.toggleShowOnlyMustKeep(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(l10n.t('전체', 'All')),
                  selected: state.activeCategoryFilterId == null && !state.showOnlyMustKeep,
                  onSelected: (_) {
                    notifier.setCategoryFilter(null);
                    if (state.showOnlyMustKeep) notifier.toggleShowOnlyMustKeep();
                  },
                ),
              ),
              ...state.categories.map((cat) {
                final selected = state.activeCategoryFilterId == cat.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: cat.color, radius: 5),
                    label: Text(l10n.categoryName(cat.name)),
                    selected: selected,
                    onSelected: (_) => notifier.setCategoryFilter(selected ? null : cat.id),
                  ),
                );
              }),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 15),
                label: Text(l10n.t('카테고리', 'Category'), style: const TextStyle(fontSize: 12)),
                onPressed: () => _showAddCategoryDialog(context, ref),
              ),
            ],
          ),
        ),

        // 원터치 일정 도장(Templates) 바 + 새 도장 추가 버튼
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
            children: [
              Center(
                child: Text(
                  l10n.t('일정 도장:', 'Stamps:'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              ...state.templates.map((tpl) {
                final cat = catMap[tpl.categoryId];
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InputChip(
                    avatar: Icon(
                      tpl.isTodo ? Icons.check_box_outlined : Icons.approval_rounded,
                      size: 15,
                      color: cat?.color ?? AppColors.primary,
                    ),
                    label: Text(tpl.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    onPressed: () => notifier.applyTemplateToSelectedDate(tpl),
                    onDeleted: state.templates.length > 1
                        ? () => notifier.deleteTemplate(tpl.id)
                        : null,
                  ),
                );
              }),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 15),
                label: Text(l10n.t('도장 추가', 'Add Stamp'), style: const TextStyle(fontSize: 12)),
                onPressed: () => _showAddTemplateDialog(context, ref),
              ),
            ],
          ),
        ),

        // 드래그 중 목표 날짜 미리보기 배너 또는 날짜 탭 정밀 이동 모드 배너
        if (_hoveredDragDate != null || state.pendingMoveItem != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 2),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _hoveredDragDate != null ? AppColors.primary : const Color(0xFF0284C7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  _hoveredDragDate != null ? Icons.open_with_rounded : Icons.touch_app_rounded,
                  size: 17,
                  color: Colors.white,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _hoveredDragDate != null
                        ? '${DateFormat('M월 d일 (E)', 'ko_KR').format(_hoveredDragDate!)}로 이동 (손을 떼면 확정)'
                        : "'${state.pendingMoveItem!.title}' 이동 중 — 옮길 날짜 칸을 탭하세요",
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_hoveredDragDate == null && state.pendingMoveItem != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                    ),
                    onPressed: notifier.cancelPendingMove,
                    child: const Text('취소', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
              ],
            ),
          )
        else if (state.copiedItem != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 2),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.emerald,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.content_paste_rounded, size: 17, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "'${state.copiedItem!.title}' 복사됨 · 빈 날짜 우클릭/꾹 누르기 또는 Cmd+V로 연속 붙여넣기",
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.emerald,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                  ),
                  onPressed: () {
                    final pastedId = notifier.pasteCopiedItemToDate(state.selectedDate);
                    if (pastedId != null) {
                      _checkMustKeepDropConflict(context, pastedId);
                    }
                  },
                  child: Text(
                    '${DateFormat('M/d').format(state.selectedDate)}에 붙여넣기',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 4),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                  ),
                  onPressed: notifier.clearCopiedItem,
                  child: const Text('닫기', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                ),
              ],
            ),
          ),

        // 본문: 월간 / 주간 / 일간 뷰 전환
        if (state.viewMode == CalendarViewMode.month) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: l10n.weekdaysShort.asMap().entries.map((e) {
                final c = e.key == 0
                    ? AppColors.coral
                    : (e.key == 6 ? AppColors.googleBlue : Theme.of(context).textTheme.bodySmall?.color);
                return Expanded(
                  child: Center(
                    child: Text(
                      e.value,
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: c),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                children: weeks.map((weekStart) {
                  return Expanded(
                    child: _WeekRowWidget(
                      weekStart: weekStart,
                      focusedMonth: state.focusedMonth,
                      selectedDate: state.selectedDate,
                      showLunarDates: state.showLunarDates,
                      events: state.visibleEvents,
                      todos: state.visibleTodos,
                      suggestions: state.visibleSuggestions,
                      catMap: catMap,
                      onSelectDay: (d) {
                        if (state.pendingMoveItem != null) {
                          final moving = state.pendingMoveItem!;
                          notifier.completePendingMoveOnDate(d);
                          if (!moving.isTodo) {
                            _checkMustKeepDropConflict(context, moving.id);
                          }
                          return;
                        }
                        notifier.selectDate(d);
                        if (!widget.showInlineDetailPanel) {
                          _openMobileDaySheet(context, d);
                        }
                      },
                      onHoverDragDay: (d) {
                        if (_hoveredDragDate != d) {
                          setState(() => _hoveredDragDate = d);
                        }
                      },
                      onDropEvent: (payload, targetDate) {
                        setState(() => _hoveredDragDate = null);
                        if (payload.startsWith('td:')) {
                          notifier.moveTodoToDate(payload.substring(3), targetDate);
                        } else if (payload.startsWith('ev:')) {
                          final evId = payload.substring(3);
                          notifier.moveEventToDate(evId, targetDate);
                          _checkMustKeepDropConflict(context, evId);
                        } else {
                          notifier.moveEventToDate(payload, targetDate);
                          _checkMustKeepDropConflict(context, payload);
                        }
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ] else if (state.viewMode == CalendarViewMode.week)
          Expanded(
            child: _WeekFocusedView(
              selectedDate: state.selectedDate,
              showLunarDates: state.showLunarDates,
              events: state.visibleEvents,
              todos: state.visibleTodos,
              suggestions: state.visibleSuggestions,
              catMap: catMap,
              onSelectDay: (d) => notifier.selectDate(d),
            ),
          )
        else
          Expanded(
            child: SelectedDayDetailPanel(date: state.selectedDate),
          ),
      ],
    );

    final spec = widget.layoutSpec ?? AdaptiveLayoutSpec.of(context);
    final detailLayout = widget.showInlineDetailPanel
        ? spec.detailLayout
        : CalendarDetailLayout.bottomSheet;

    if (detailLayout == CalendarDetailLayout.bottomSheet ||
        state.viewMode == CalendarViewMode.day) {
      return calendarBody;
    }

    // 1) 폴더블 세로 힌지 책 모드 (좌: 달력 / 힌지 여백 / 우: 선택 날짜 상세)
    if (detailLayout == CalendarDetailLayout.hingeBookSplit && spec.hingeBounds != null) {
      final hingeWidth = spec.hingeBounds!.width.clamp(12.0, 48.0);
      return Row(
        children: [
          Expanded(child: calendarBody),
          SizedBox(width: hingeWidth, child: const Center(child: VerticalDivider(width: 1))),
          Expanded(child: SelectedDayDetailPanel(date: state.selectedDate)),
        ],
      );
    }

    // 2) 폴더블 가로 힌지 테이블탑 모드 (상: 달력 / 힌지 여백 / 하: 선택 날짜 상세)
    if (detailLayout == CalendarDetailLayout.hingeTabletopSplit && spec.hingeBounds != null) {
      final hingeHeight = spec.hingeBounds!.height.clamp(12.0, 48.0);
      return Column(
        children: [
          Expanded(child: calendarBody),
          SizedBox(height: hingeHeight, child: const Center(child: Divider(height: 1))),
          Expanded(child: SelectedDayDetailPanel(date: state.selectedDate)),
        ],
      );
    }

    // 3) Medium 세로 태블릿/폴더블 (iPad mini·11" 세로, Z Fold 펼침 세로): 상하 분할
    if (detailLayout == CalendarDetailLayout.bottomSplit) {
      return Column(
        children: [
          Expanded(flex: 58, child: calendarBody),
          const Divider(height: 1),
          Expanded(
            flex: 42,
            child: SelectedDayDetailPanel(date: state.selectedDate),
          ),
        ],
      );
    }

    // 4) Expanded / Large / 가로 태블릿: 좌우 마스터-디테일 분할
    final calendarFlex = spec.isLarge ? 66 : 62;
    final detailFlex = 100 - calendarFlex;
    return Row(
      children: [
        Expanded(flex: calendarFlex, child: calendarBody),
        const VerticalDivider(width: 1),
        Expanded(
          flex: detailFlex,
          child: SelectedDayDetailPanel(date: state.selectedDate),
        ),
      ],
    );
  }

  void _openMobileDaySheet(BuildContext context, DateTime date) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.62,
        child: SelectedDayDetailPanel(date: date),
      ),
    );
  }
}

/// 주간(Week) 전용 상세 타임라인 뷰 (며칠 연결선 + 요일별 일정·To-Do 카드)
class _WeekFocusedView extends ConsumerWidget {
  final DateTime selectedDate;
  final bool showLunarDates;
  final List<CalendarEvent> events;
  final List<TodoItem> todos;
  final List<SuggestedCalendarItem> suggestions;
  final Map<String, CalendarCategory> catMap;
  final ValueChanged<DateTime> onSelectDay;

  const _WeekFocusedView({
    required this.selectedDate,
    required this.showLunarDates,
    required this.events,
    required this.todos,
    required this.suggestions,
    required this.catMap,
    required this.onSelectDay,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(appStateProvider.notifier);
    final weekStart = selectedDate.subtract(Duration(days: selectedDate.weekday % 7));
    final days = List.generate(7, (i) => DateTime(weekStart.year, weekStart.month, weekStart.day + i));

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: days.length,
      itemBuilder: (context, index) {
        final d = days[index];
        final isSel = d.year == selectedDate.year && d.month == selectedDate.month && d.day == selectedDate.day;
        final dayEvents = events.where((e) => !d.isBefore(e.startDateOnly) && !d.isAfter(e.endDateOnly)).toList()
          ..sort((a, b) => (b.isMustKeep ? 1 : 0).compareTo(a.isMustKeep ? 1 : 0));
        final dayTodos = todos.where((t) => t.dueDateOnly == d).toList()
          ..sort((a, b) => (b.isMustKeep ? 1 : 0).compareTo(a.isMustKeep ? 1 : 0));
        final daySuggestions = suggestions.where((s) => s.dateOnly == d).toList();
        final holiday = CalendarLayoutEngine.getKoreanHoliday(d);

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isSel ? AppColors.primary : Theme.of(context).dividerColor,
              width: isSel ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onSelectDay(d),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        DateFormat('M월 d일 (E)', 'ko_KR').format(d),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: isSel ? AppColors.primary : null,
                        ),
                      ),
                      if (showLunarDates) ...[
                        const SizedBox(width: 8),
                        Text(
                          CalendarLayoutEngine.formatLunarDate(d),
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                      if (holiday != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          holiday,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.coral),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (dayEvents.isEmpty && dayTodos.isEmpty && daySuggestions.isEmpty)
                    const Text('일정/할 일 없음', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ...dayEvents.map((ev) {
                    final cat = catMap[ev.categoryId];
                    final emphColor = Color(ev.emphasisColorValue ?? CalendarStickerCatalog.defaultMustKeepColorValue);
                    return CalendarContextTrigger(
                      onOpenMenu: (pos) => showEventContextMenu(
                        context: context,
                        ref: ref,
                        event: ev,
                        globalPosition: pos,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Container(
                          padding: ev.isMustKeep ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4) : EdgeInsets.zero,
                          decoration: ev.isMustKeep
                              ? BoxDecoration(
                                  color: emphColor,
                                  borderRadius: BorderRadius.circular(8),
                                )
                              : null,
                          child: Row(
                            children: [
                              if (ev.stickerId != null) ...[
                                CalendarStickerBadge(stickerId: ev.stickerId!, size: 16),
                                const SizedBox(width: 6),
                              ] else ...[
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: ev.isMustKeep ? Colors.white : (cat?.color ?? AppColors.primary),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(
                                  '${ev.isMustKeep ? "★ " : ""}${ev.isAllDay ? "[종일/연결]" : DateFormat('HH:mm').format(ev.startAt)} ${ev.title}',
                                  style: TextStyle(
                                    fontWeight: ev.isMustKeep ? FontWeight.w800 : FontWeight.w700,
                                    fontSize: 13,
                                    color: ev.isMustKeep ? Colors.white : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  ...dayTodos.map((td) => CalendarContextTrigger(
                        onOpenMenu: (pos) => showTodoContextMenu(
                          context: context,
                          ref: ref,
                          todo: td,
                          globalPosition: pos,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              Icon(
                                td.isCompleted ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                size: 16,
                                color: td.isCompleted ? Colors.grey : AppColors.amber,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  td.title,
                                  style: TextStyle(
                                    fontSize: 13,
                                    decoration: td.isCompleted ? TextDecoration.lineThrough : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )),
                  ...daySuggestions.map((sg) => Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.violet.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.violet.withValues(alpha: 0.45)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.auto_awesome_rounded, size: 14, color: AppColors.violet),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '[추천] ${sg.isAllDay ? "종일" : DateFormat('HH:mm').format(sg.suggestedStart)} ${sg.title}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.violet,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () => notifier.acceptSuggestion(sg),
                                child: const Text('확정', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                                tooltip: '이 추천 끄기',
                                icon: const Icon(Icons.close_rounded, size: 15, color: Colors.grey),
                                onPressed: () => notifier.dismissSuggestionPattern(sg),
                              ),
                            ],
                          ),
                        ),
                      )),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WeekRowWidget extends ConsumerWidget {
  final DateTime weekStart;
  final DateTime focusedMonth;
  final DateTime selectedDate;
  final bool showLunarDates;
  final List<CalendarEvent> events;
  final List<TodoItem> todos;
  final List<SuggestedCalendarItem> suggestions;
  final Map<String, CalendarCategory> catMap;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<DateTime?> onHoverDragDay;
  final void Function(String eventId, DateTime targetDate) onDropEvent;

  const _WeekRowWidget({
    required this.weekStart,
    required this.focusedMonth,
    required this.selectedDate,
    required this.showLunarDates,
    required this.events,
    required this.todos,
    required this.suggestions,
    required this.catMap,
    required this.onSelectDay,
    required this.onHoverDragDay,
    required this.onDropEvent,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spanningBars = CalendarLayoutEngine.computeWeekSpanningBars(
      weekStart: weekStart,
      events: events,
    );
    final maxLane = spanningBars.isEmpty
        ? 0
        : spanningBars.map((b) => b.lane).reduce((a, b) => a > b ? a : b) + 1;
    final visibleLanes = maxLane.clamp(0, 2);
    const barHeight = 20.0;
    const barGap = 3.0;
    final topItemsOffset = 26.0 + visibleLanes * (barHeight + barGap);
    final today = DateTime.now();

    return LayoutBuilder(
      builder: (context, constraints) {
        final colWidth = constraints.maxWidth / 7;
        final rowHeight = constraints.maxHeight.isFinite ? constraints.maxHeight : 88.0;
        final maxSingleEvents = AdaptiveLayoutSpec.maxSingleEventsForRowHeight(
          rowHeight,
          topItemsOffset,
        );
        return Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
          ),
          child: Stack(
            children: [
              Row(
                children: List.generate(7, (col) {
                  final day = DateTime(weekStart.year, weekStart.month, weekStart.day + col);
                  final isCurrentMonth = day.month == focusedMonth.month;
                  final isSelected =
                      day.year == selectedDate.year && day.month == selectedDate.month && day.day == selectedDate.day;
                  final isToday = day.year == today.year && day.month == today.month && day.day == today.day;
                  final holiday = CalendarLayoutEngine.getKoreanHoliday(day);

                  final singleEvents = events.where((e) {
                    if (e.isDeleted || e.isMultiDay) return false;
                    return e.startDateOnly == day;
                  }).toList()
                    ..sort((a, b) => (b.isMustKeep ? 1 : 0).compareTo(a.isMustKeep ? 1 : 0));

                  final dayTodos = todos.where((t) => !t.isDeleted && t.dueDateOnly == day).toList()
                    ..sort((a, b) => (b.isMustKeep ? 1 : 0).compareTo(a.isMustKeep ? 1 : 0));
                  final daySuggestions = suggestions.where((s) => s.dateOnly == day).toList();

                  // 날짜 칸 우상단에 표시할 대표 스티커 (필수 일정 스티커 최우선)
                  String? cellStickerId;
                  for (final ev in singleEvents) {
                    if (ev.stickerId != null) {
                      cellStickerId = ev.stickerId;
                      break;
                    }
                  }
                  if (cellStickerId == null) {
                    for (final td in dayTodos) {
                      if (td.stickerId != null) {
                        cellStickerId = td.stickerId;
                        break;
                      }
                    }
                  }

                  return Expanded(
                    child: DragTarget<String>(
                      onWillAcceptWithDetails: (_) {
                        onHoverDragDay(day);
                        return true;
                      },
                      onLeave: (_) => onHoverDragDay(null),
                      onAcceptWithDetails: (details) => onDropEvent(details.data, day),
                      builder: (context, candidateData, rejectedData) {
                        final isHoveringDrop = candidateData.isNotEmpty;
                        return CalendarContextTrigger(
                          mobileHoldDuration: const Duration(milliseconds: 950),
                          onOpenMenu: (pos) => showEmptyDayContextMenu(
                            context: context,
                            ref: ref,
                            day: day,
                            globalPosition: pos,
                          ),
                          child: InkWell(
                            onTap: () => onSelectDay(day),
                            child: Container(
                            decoration: BoxDecoration(
                              color: isHoveringDrop
                                  ? AppColors.primary.withValues(alpha: 0.16)
                                  : (isSelected
                                      ? AppColors.primary.withValues(alpha: 0.08)
                                      : Colors.transparent),
                              border: isHoveringDrop
                                  ? Border.all(color: AppColors.primary, width: 2)
                                  : Border(
                                      right: col < 6
                                          ? BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.45))
                                          : BorderSide.none,
                                    ),
                            ),
                            padding: const EdgeInsets.fromLTRB(4, 3, 4, 2),
                            child: ClipRect(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 22,
                                        height: 22,
                                        alignment: Alignment.center,
                                        decoration: isToday
                                            ? const BoxDecoration(
                                                color: AppColors.primary,
                                                shape: BoxShape.circle,
                                              )
                                            : null,
                                        child: Text(
                                          '${day.day}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: isToday || isSelected ? FontWeight.w800 : FontWeight.w600,
                                            color: isToday
                                                ? Colors.white
                                                : (!isCurrentMonth
                                                    ? Colors.grey
                                                    : (col == 0 || holiday != null
                                                        ? AppColors.coral
                                                        : (col == 6 ? AppColors.googleBlue : null))),
                                          ),
                                        ),
                                      ),
                                      if (holiday != null) ...[
                                        const SizedBox(width: 2),
                                        Expanded(
                                          child: Text(
                                            holiday,
                                            style: const TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.coral,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ] else if (showLunarDates && (isSelected || day.day == 1 || day.day == 15)) ...[
                                        const SizedBox(width: 2),
                                        Expanded(
                                          child: Text(
                                            CalendarLayoutEngine.formatLunarDate(day).replaceAll('음 ', '음'),
                                            style: const TextStyle(
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.grey,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ] else
                                        const Spacer(),
                                      if (cellStickerId != null)
                                        CalendarStickerBadge(stickerId: cellStickerId, size: 15),
                                    ],
                                  ),
                                  SizedBox(height: (topItemsOffset - 25).clamp(2, 56)),
                                  ...singleEvents.take(maxSingleEvents).map((ev) {
                                    final catColor = catMap[ev.categoryId]?.color ?? AppColors.primary;
                                    final emphColor = Color(
                                      ev.emphasisColorValue ?? CalendarStickerCatalog.defaultMustKeepColorValue,
                                    );
                                    final eventVisual = Padding(
                                      padding: const EdgeInsets.only(bottom: 2),
                                      child: ev.isMustKeep
                                          ? Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                                              decoration: BoxDecoration(
                                                color: emphColor,
                                                borderRadius: BorderRadius.circular(5),
                                              ),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '★ ${ev.title}',
                                                      style: const TextStyle(
                                                        fontSize: 9.8,
                                                        fontWeight: FontWeight.w800,
                                                        color: Colors.white,
                                                      ),
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            )
                                          : Row(
                                              children: [
                                                Container(
                                                  width: 6,
                                                  height: 6,
                                                  decoration: BoxDecoration(color: catColor, shape: BoxShape.circle),
                                                ),
                                                const SizedBox(width: 3),
                                                Expanded(
                                                  child: Text(
                                                    ev.title,
                                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                    );

                                    return CalendarDraggableContextItem(
                                      dragData: 'ev:${ev.id}',
                                      onDragEnded: () => onHoverDragDay(null),
                                      onOpenMenu: (pos) => showEventContextMenu(
                                        context: context,
                                        ref: ref,
                                        event: ev,
                                        globalPosition: pos,
                                      ),
                                      dragFeedback: Material(
                                        elevation: 6,
                                        borderRadius: BorderRadius.circular(10),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                          decoration: BoxDecoration(
                                            color: ev.isMustKeep ? emphColor : catColor,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            ev.isMustKeep ? '★ ${ev.title}' : ev.title,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                      child: eventVisual,
                                    );
                                  }),
                                  ...dayTodos.take(1).map((td) {
                                    final catColor = catMap[td.categoryId]?.color ?? AppColors.amber;
                                    final todoVisual = GestureDetector(
                                      onTap: () => ref.read(appStateProvider.notifier).toggleTodoCompleted(td.id),
                                      child: Row(
                                        children: [
                                          Icon(
                                            td.isCompleted
                                                ? Icons.check_box_rounded
                                                : Icons.check_box_outline_blank_rounded,
                                            size: 13,
                                            color: td.isCompleted ? Colors.grey : catColor,
                                          ),
                                          const SizedBox(width: 2),
                                          Expanded(
                                            child: Text(
                                              td.title,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                decoration:
                                                    td.isCompleted ? TextDecoration.lineThrough : null,
                                                color: td.isCompleted ? Colors.grey : null,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );

                                    return CalendarDraggableContextItem(
                                      dragData: 'td:${td.id}',
                                      onDragEnded: () => onHoverDragDay(null),
                                      onOpenMenu: (pos) => showTodoContextMenu(
                                        context: context,
                                        ref: ref,
                                        todo: td,
                                        globalPosition: pos,
                                      ),
                                      dragFeedback: Material(
                                        elevation: 6,
                                        borderRadius: BorderRadius.circular(10),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                          decoration: BoxDecoration(
                                            color: catColor,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            '☐ ${td.title}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                      child: todoVisual,
                                    );
                                  }),
                                  if (daySuggestions.isNotEmpty &&
                                      (singleEvents.isEmpty || dayTodos.isEmpty) &&
                                      visibleLanes < 2)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 1),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.auto_awesome_rounded,
                                            size: 9.5,
                                            color: AppColors.violet,
                                          ),
                                          const SizedBox(width: 2),
                                          Expanded(
                                            child: Text(
                                              daySuggestions.first.title,
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.violet.withValues(alpha: 0.85),
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          ),
                        );
                      },
                    ),
                  );
                }),
              ),
              ...spanningBars.where((b) => b.lane < 2).map((bar) {
                final catColor = catMap[bar.event.categoryId]?.color ?? AppColors.sky;
                final isMustKeep = bar.event.isMustKeep;
                final emphColor = Color(
                  bar.event.emphasisColorValue ?? CalendarStickerCatalog.defaultMustKeepColorValue,
                );
                final left = bar.startCol * colWidth + (bar.continuesFromPrevWeek ? 0 : 4);
                final width = (bar.endCol - bar.startCol + 1) * colWidth -
                    (bar.continuesFromPrevWeek ? 0 : 4) -
                    (bar.continuesToNextWeek ? 0 : 4);
                final top = 26.0 + bar.lane * (barHeight + barGap);

                final barVisual = GestureDetector(
                  onTap: () => onSelectDay(bar.event.startDateOnly),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: isMustKeep ? emphColor : catColor.withValues(alpha: 0.16),
                      border: Border.all(
                        color: isMustKeep ? emphColor : catColor,
                        width: isMustKeep ? 1.5 : 1.4,
                      ),
                      borderRadius: BorderRadius.horizontal(
                        left: Radius.circular(bar.continuesFromPrevWeek ? 0 : 7),
                        right: Radius.circular(bar.continuesToNextWeek ? 0 : 7),
                      ),
                    ),
                    child: Row(
                      children: [
                        if (bar.event.stickerId != null) ...[
                          CalendarStickerBadge(stickerId: bar.event.stickerId!, size: 14),
                          const SizedBox(width: 4),
                        ] else ...[
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isMustKeep ? Colors.white : catColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            '${bar.continuesFromPrevWeek ? "━━ " : ""}${isMustKeep ? "★ " : ""}${bar.event.title}${bar.continuesToNextWeek ? " ━━▶" : ""}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: isMustKeep ? Colors.white : catColor,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );

                return Positioned(
                  left: left,
                  top: top,
                  width: width.clamp(24, constraints.maxWidth),
                  height: barHeight,
                  child: CalendarDraggableContextItem(
                    dragData: 'ev:${bar.event.id}',
                    onDragEnded: () => onHoverDragDay(null),
                    onOpenMenu: (pos) => showEventContextMenu(
                      context: context,
                      ref: ref,
                      event: bar.event,
                      globalPosition: pos,
                    ),
                    dragFeedback: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: isMustKeep ? emphColor : catColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          isMustKeep ? '★ ${bar.event.title}' : bar.event.title,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    child: barVisual,
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

class SelectedDayDetailPanel extends ConsumerWidget {
  final DateTime date;
  const SelectedDayDetailPanel({super.key, required this.date});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);
    final catMap = {for (final c in state.categories) c.id: c};
    final dayOnly = DateTime(date.year, date.month, date.day);

    final dayEvents = state.visibleEvents.where((e) {
      return !dayOnly.isBefore(e.startDateOnly) && !dayOnly.isAfter(e.endDateOnly);
    }).toList()
      ..sort((a, b) => (b.isMustKeep ? 1 : 0).compareTo(a.isMustKeep ? 1 : 0));

    final dayTodos = state.visibleTodos.where((t) => t.dueDateOnly == dayOnly).toList()
      ..sort((a, b) => (b.isMustKeep ? 1 : 0).compareTo(a.isMustKeep ? 1 : 0));
    final daySuggestions = state.visibleSuggestions.where((s) => s.dateOnly == dayOnly).toList();
    final holiday = CalendarLayoutEngine.getKoreanHoliday(dayOnly);
    final lunarStr = CalendarLayoutEngine.formatLunarDate(dayOnly);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.formatMonthDayWeekday(dayOnly),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    if (state.showLunarDates || holiday != null)
                      Text(
                        state.showLunarDates && holiday != null
                            ? '$lunarStr  ·  $holiday'
                            : (state.showLunarDates ? lunarStr : holiday!),
                        style: TextStyle(
                          color: holiday != null ? AppColors.coral : Colors.grey,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => showEventOrTodoEditor(context, initialDate: dayOnly),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l10n.t('추가', 'Add')),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                l10n.t('일정 (${dayEvents.length})', 'Events (${dayEvents.length})'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              const SizedBox(height: 8),
              if (dayEvents.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    l10n.t(
                      '등록된 일정이 없습니다. 우측 상단 [추가] 또는 하단 [+]로 등록해 보세요.',
                      'No events scheduled. Tap [Add] or [+] to create one.',
                    ),
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ),
              ...dayEvents.map((ev) {
                final cat = catMap[ev.categoryId];
                final dday = ev.showDday
                    ? CalendarLayoutEngine.formatDday(ev.startDateOnly, DateTime.now())
                    : null;
                final isDark = Theme.of(context).brightness == Brightness.dark;
                final emphColor = Color(
                  ev.emphasisColorValue ?? CalendarStickerCatalog.defaultMustKeepColorValue,
                );
                return SwipeToDeleteWrapper(
                  dismissKey: ValueKey('swipe_day_ev_${ev.id}'),
                  itemTitle: ev.title,
                  isTodo: false,
                  onConfirmedDelete: () => notifier.deleteEvent(ev.id),
                  child: CalendarContextTrigger(
                    onOpenMenu: (pos) => showEventContextMenu(
                      context: context,
                      ref: ref,
                      event: ev,
                      globalPosition: pos,
                    ),
                    child: Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    color: ev.isMustKeep
                        ? (isDark ? emphColor.withValues(alpha: 0.16) : const Color(0xFFFFFBEB))
                        : null,
                    shape: ev.isMustKeep
                        ? RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: BorderSide(color: emphColor, width: 1.8),
                          )
                        : null,
                    child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (ev.isMustKeep)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: emphColor,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: const Text(
                                        '★ 반드시 지켜야 할 일정',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  if (ev.stickerId != null)
                                    CalendarStickerBadge(stickerId: ev.stickerId!, size: 22),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: (cat?.color ?? AppColors.primary).withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      cat?.name ?? '일반',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: cat?.color ?? AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  if (ev.isLunar)
                                    Text(
                                      ev.lunarLabel ?? '음력',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.violet,
                                      ),
                                    ),
                                  if (dday != null)
                                    Text(
                                      dday,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.coral,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              icon: const Icon(Icons.share_rounded, size: 18),
                              tooltip: '스마트 카드 / 다회차 예약 공유',
                              onPressed: () => showSmartShareSheet(context, ev),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              tooltip: '수정',
                              onPressed: () => showEventOrTodoEditor(
                                context,
                                initialDate: dayOnly,
                                existingEvent: ev,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              icon: const Icon(Icons.delete_outline_rounded, size: 18),
                              tooltip: '삭제 (Undo 가능)',
                              onPressed: () => notifier.deleteEvent(ev.id),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(ev.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(
                          ev.isAllDay
                              ? '${DateFormat('MM.dd').format(ev.startAt)} ~ ${DateFormat('MM.dd').format(ev.endAt)} (종일 · ${ev.spanDays}일)'
                              : '${DateFormat('HH:mm').format(ev.startAt)} ~ ${DateFormat('HH:mm').format(ev.endAt)}',
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).textTheme.bodySmall?.color,
                          ),
                        ),
                        if (ev.reminderMinutes.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: ev.reminderMinutes.map((m) {
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.primarySoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '미리알림 · ${ReminderScheduler.formatEventReminderLabel(m, isAllDay: ev.isAllDay)}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                        if (ev.locationName != null && ev.locationName!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () => showFourMapsSelectorDialog(context, ev.locationName!),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.location_on_rounded, size: 16, color: AppColors.primary),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      ev.locationName!,
                                      style: const TextStyle(
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  const Icon(Icons.open_in_new_rounded, size: 15, color: AppColors.primary),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (ev.description != null && ev.description!.trim().isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: SelectableText(
                              HtmlDescriptionCleaner.clean(ev.description),
                              style: const TextStyle(fontSize: 13, height: 1.5),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ),
                  ),
                );
              }),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '마감 할 일 (${dayTodos.length})',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () => showEventOrTodoEditor(
                      context,
                      initialDate: dayOnly,
                      startAsTodo: true,
                    ),
                    child: const Text('+ 추가'),
                  ),
                ],
              ),
              ...dayTodos.map((td) {
                return SwipeToDeleteWrapper(
                  dismissKey: ValueKey('swipe_day_td_${td.id}'),
                  itemTitle: td.title,
                  isTodo: true,
                  backgroundMargin: const EdgeInsets.only(bottom: 8),
                  onConfirmedDelete: () => notifier.deleteTodo(td.id),
                  child: Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Checkbox(
                      value: td.isCompleted,
                      onChanged: (_) => notifier.toggleTodoCompleted(td.id),
                    ),
                    title: Text(
                      td.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        decoration: td.isCompleted ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (td.memo != null && td.memo!.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            td.memo!,
                            style: const TextStyle(fontSize: 12.5, height: 1.4),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (td.dueTime != null) Text('마감 ${td.dueTime}'),
                            ...td.reminders.map(
                              (r) => Text(
                                '미리알림: $r',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          icon: const Icon(Icons.share_rounded, size: 18),
                          tooltip: '할 일 옵션 공유',
                          onPressed: () => showTodoSmartShareSheet(context, td),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          onPressed: () => notifier.deleteTodo(td.id),
                        ),
                      ],
                    ),
                  ),
                  ),
                );
              }),
              if (daySuggestions.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Icon(Icons.auto_awesome_rounded, size: 16, color: AppColors.violet),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '스마트 반복 · 추천 일정 (${daySuggestions.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: AppColors.violet,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...daySuggestions.map((sg) {
                  final cat = catMap[sg.categoryId];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.violet.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.violet.withValues(alpha: 0.5),
                        width: 1.3,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.violet.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '✨ ${sg.reasonBadge}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.violet,
                                ),
                              ),
                            ),
                            if (cat != null)
                              Text(
                                cat.name,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: cat.color,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(sg.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(
                          sg.isAllDay
                              ? '종일 추천 일정${sg.locationName != null ? " · ${sg.locationName}" : ""}'
                              : '${DateFormat('HH:mm').format(sg.suggestedStart)} ~ ${DateFormat('HH:mm').format(sg.suggestedEnd)}${sg.locationName != null ? " · ${sg.locationName}" : ""}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(context).textTheme.bodySmall?.color,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              ),
                              onPressed: () => notifier.acceptSuggestion(sg),
                              icon: const Icon(Icons.check_rounded, size: 16),
                              label: const Text('일정 확정', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            ),
                            if (sg.suggestedRrule != null)
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                ),
                                onPressed: () => notifier.acceptSuggestion(sg, registerAsRecurring: true),
                                icon: const Icon(Icons.repeat_rounded, size: 15),
                                label: const Text('정식 반복 등록', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              ),
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              ),
                              onPressed: () => notifier.skipSuggestionOnce(sg),
                              child: const Text('이번만 건너뛰기', style: TextStyle(fontSize: 11.5)),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                foregroundColor: AppColors.coral,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              ),
                              onPressed: () => notifier.dismissSuggestionPattern(sg),
                              child: const Text('이 추천 끄기', style: TextStyle(fontSize: 11.5)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
