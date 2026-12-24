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
import '../../domain/models/project_tracker_models.dart';
import '../../domain/models/shopping_models.dart';
import '../../domain/models/timetable_models.dart';
import '../settings/anniversary_report_card.dart';
import '../share_and_maps/map_selector_dialog.dart';
import '../share_and_maps/smart_share_sheet.dart';
import '../share_and_maps/weekly_summary_card_dialog.dart';
import 'calendar_context_menu.dart';
import 'calendar_timeline_views.dart';
import 'calendar_weather_widgets.dart';
import 'event_editor_dialog.dart';
import 'visit_counter_strip.dart';
import 'year_overview_view.dart';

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
  bool _showVisitBarInsteadOfStamps = true;
  bool _showFilterBar = false;
  bool _showQuickBar = false;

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
        title: const Row(
          children: [
            Icon(Icons.gpp_maybe_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                '필수 일정 보호 경고',
                style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF991B1B)),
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
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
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

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            title: const Text('새 카테고리 추가', style: TextStyle(fontWeight: FontWeight.w700)),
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
    } finally {
      nameCtrl.dispose();
    }
  }

  Future<void> _showAddTemplateDialog(BuildContext context, WidgetRef ref) async {
    final state = ref.read(appStateProvider);
    final nameCtrl = TextEditingController();
    bool isTodo = false;
    String categoryId = state.categories.isNotEmpty
        ? state.categories.first.id
        : 'cat_personal';

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            title: const Text('새 일정 도장(템플릿) 추가', style: TextStyle(fontWeight: FontWeight.w700)),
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
                  borderRadius: AppRadius.dropdownBorder,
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
    } finally {
      nameCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final useTimeline = ref.watch(calendarTimelineModeProvider);
    final l10n = AppL10n.of(context);
    final weeks = _buildCalendarWeeks(state.focusedMonth);
    final catMap = {for (final c in state.categories) c.id: c};

    final List<Widget> topHeaderWidgets = [
        // 반응형 고정 앵커 헤더:
        // - 넓은 화면(>=880px): 1행 고정 (좌: < 오늘 > 날짜 / 우: [시간축] 주간카드 [일간|주간|월간|연간] 필터 도장)
        // - 좁은 화면(<880px): 2행 고정 (1행: < 오늘 > 날짜 · 필터 도장 / 2행: [일간|주간|월간|연간] · [시간축] 주간카드)
        // - 동일 해상도에서 날짜 이동·뷰 전환·필터/도장 토글 시 어떤 버튼도 좌표가 밀리지 않음
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final isWideHeader = constraints.maxWidth >= 880;
              final sel = state.selectedDate;
              final String headerText;
              switch (state.viewMode) {
                case CalendarViewMode.day:
                  headerText = l10n.t(
                    DateFormat('yyyy.M.d (E)', 'ko_KR').format(sel),
                    DateFormat('MMM d, yyyy (E)', 'en_US').format(sel),
                  );
                  break;
                case CalendarViewMode.week:
                  final sun = DateTime(sel.year, sel.month, sel.day - (sel.weekday % 7));
                  final sat = DateTime(sun.year, sun.month, sun.day + 6);
                  headerText = '${sun.year}.${sun.month}/${sun.day} ~ ${sat.month}/${sat.day}';
                  break;
                case CalendarViewMode.month:
                  headerText = l10n.formatYearMonth(state.focusedMonth);
                  break;
                case CalendarViewMode.year:
                  headerText = l10n.t(
                    '${state.focusedMonth.year}년',
                    '${state.focusedMonth.year}',
                  );
                  break;
              }

              final prevBtn = IconButton(
                style: AppButtonStyles.toolbarIcon,
                onPressed: () {
                  switch (state.viewMode) {
                    case CalendarViewMode.day:
                      notifier.selectDate(state.selectedDate.subtract(const Duration(days: 1)));
                      break;
                    case CalendarViewMode.week:
                      notifier.selectDate(state.selectedDate.subtract(const Duration(days: 7)));
                      break;
                    case CalendarViewMode.month:
                      notifier.changeMonth(-1);
                      break;
                    case CalendarViewMode.year:
                      notifier.changeMonth(-12);
                      break;
                  }
                },
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
              );

              final todayBtn = OutlinedButton(
                onPressed: () => notifier.selectDate(DateTime.now()),
                style: AppButtonStyles.toolbarOutlined,
                child: Text(l10n.t('오늘', 'Today')),
              );

              final nextBtn = IconButton(
                style: AppButtonStyles.toolbarIcon,
                onPressed: () {
                  switch (state.viewMode) {
                    case CalendarViewMode.day:
                      notifier.selectDate(state.selectedDate.add(const Duration(days: 1)));
                      break;
                    case CalendarViewMode.week:
                      notifier.selectDate(state.selectedDate.add(const Duration(days: 7)));
                      break;
                    case CalendarViewMode.month:
                      notifier.changeMonth(1);
                      break;
                    case CalendarViewMode.year:
                      notifier.changeMonth(12);
                      break;
                  }
                },
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
              );

              final titleWidget = Expanded(
                child: Text(
                  headerText,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );

              final viewModeSegment = SegmentedButton<CalendarViewMode>(
                showSelectedIcon: false,
                style: AppButtonStyles.toolbarSegmented,
                segments: [
                  ButtonSegment(value: CalendarViewMode.day, label: Text(l10n.t('일간', 'Day'))),
                  ButtonSegment(value: CalendarViewMode.week, label: Text(l10n.t('주간', 'Week'))),
                  ButtonSegment(value: CalendarViewMode.month, label: Text(l10n.t('월간', 'Month'))),
                  ButtonSegment(value: CalendarViewMode.year, label: Text(l10n.t('연간', 'Year'))),
                ],
                selected: {state.viewMode},
                onSelectionChanged: (s) => notifier.setViewMode(s.first),
              );

              final timelineBtn = OutlinedButton.icon(
                style: AppButtonStyles.toolbarOutlined,
                onPressed: () => ref
                    .read(calendarTimelineModeProvider.notifier)
                    .state = !useTimeline,
                icon: Icon(
                  useTimeline
                      ? Icons.view_list_rounded
                      : Icons.schedule_rounded,
                  size: 16,
                ),
                label: Text(
                  useTimeline
                      ? l10n.t('목록 보기', 'List')
                      : l10n.t('시간축 보기', 'Timeline'),
                ),
              );

              final weeklyCardBtn = FilledButton.icon(
                style: AppButtonStyles.toolbarFilled,
                onPressed: () => showWeeklySummaryCardDialog(
                  context,
                  ref,
                  referenceDate: state.selectedDate,
                ),
                icon: const Icon(Icons.share_rounded, size: 15),
                label: Text(l10n.t('주간 공유', 'Share')),
              );

              final filterActive = _showFilterBar ||
                  state.activeCategoryFilterId != null ||
                  state.showOnlyMustKeep;
              final filterBtn = IconButton.outlined(
                style: AppButtonStyles.toolbarIcon.copyWith(
                  backgroundColor: filterActive
                      ? WidgetStatePropertyAll(AppColors.primarySoft)
                      : null,
                ),
                tooltip: l10n.t('카테고리 필터', 'Category Filter'),
                onPressed: () => setState(() => _showFilterBar = !_showFilterBar),
                icon: Icon(
                  Icons.tune_rounded,
                  size: 17,
                  color: filterActive ? AppColors.primary : null,
                ),
              );

              final quickBarBtn = IconButton.outlined(
                style: AppButtonStyles.toolbarIcon.copyWith(
                  backgroundColor: _showQuickBar
                      ? WidgetStatePropertyAll(AppColors.primarySoft)
                      : null,
                ),
                tooltip: l10n.t('일정 도장 · 방문 바', 'Stamps & Visits'),
                onPressed: () => setState(() => _showQuickBar = !_showQuickBar),
                icon: Icon(
                  Icons.approval_outlined,
                  size: 17,
                  color: _showQuickBar ? AppColors.primary : null,
                ),
              );

              final showTimelineBtn = state.viewMode == CalendarViewMode.day ||
                  state.viewMode == CalendarViewMode.week;

              if (isWideHeader) {
                return SizedBox(
                  height: 36,
                  child: Row(
                    children: [
                      prevBtn,
                      const SizedBox(width: 4),
                      todayBtn,
                      const SizedBox(width: 4),
                      nextBtn,
                      const SizedBox(width: 10),
                      titleWidget,
                      const SizedBox(width: 8),
                      if (showTimelineBtn) ...[
                        timelineBtn,
                        const SizedBox(width: 6),
                      ],
                      viewModeSegment,
                      const SizedBox(width: 6),
                      filterBtn,
                      const SizedBox(width: 6),
                      quickBarBtn,
                      const SizedBox(width: 6),
                      weeklyCardBtn,
                    ],
                  ),
                );
              }

              return Column(
                children: [
                  SizedBox(
                    height: 36,
                    child: Row(
                      children: [
                        prevBtn,
                        const SizedBox(width: 4),
                        todayBtn,
                        const SizedBox(width: 4),
                        nextBtn,
                        const SizedBox(width: 8),
                        titleWidget,
                        const SizedBox(width: 6),
                        filterBtn,
                        const SizedBox(width: 6),
                        quickBarBtn,
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 36,
                    child: Row(
                      children: [
                        viewModeSegment,
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (showTimelineBtn) ...[
                                    timelineBtn,
                                    const SizedBox(width: 6),
                                  ],
                                  weeklyCardBtn,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),

        // 카테고리 필터 칩 (평소엔 접어두어 달력을 시원하게 유지, 필터 버튼 탭 시 부드럽게 펼침)
        // showCheckmark: false + 좌측 12px 통일로 선택/해제 시 칩 위치가 흔들리지 않음
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: (_showFilterBar ||
                  state.activeCategoryFilterId != null ||
                  state.showOnlyMustKeep)
              ? SizedBox(
                  height: 42,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Center(
                          child: FilterChip(
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            avatar: Icon(
                              Icons.star_rounded,
                              size: 15,
                              color: state.showOnlyMustKeep ? Colors.white : AppColors.coral,
                            ),
                            label: Text(
                              l10n.t('필수만 보기', 'Must-Keep'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: state.showOnlyMustKeep ? Colors.white : AppColors.coral,
                              ),
                            ),
                            selected: state.showOnlyMustKeep,
                            selectedColor: AppColors.coral,
                            side: const BorderSide(color: AppColors.coral),
                            onSelected: (_) => notifier.toggleShowOnlyMustKeep(),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Center(
                          child: ChoiceChip(
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            label: Text(
                              l10n.t('전체', 'All'),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            selected: state.activeCategoryFilterId == null && !state.showOnlyMustKeep,
                            onSelected: (_) {
                              notifier.setCategoryFilter(null);
                              if (state.showOnlyMustKeep) notifier.toggleShowOnlyMustKeep();
                            },
                          ),
                        ),
                      ),
                      ...state.categories.map((cat) {
                        final selected = state.activeCategoryFilterId == cat.id;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Center(
                            child: ChoiceChip(
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              avatar: CircleAvatar(backgroundColor: cat.color, radius: 5),
                              label: Text(
                                l10n.categoryName(cat.name),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              selected: selected,
                              onSelected: (_) => notifier.setCategoryFilter(selected ? null : cat.id),
                            ),
                          ),
                        );
                      }),
                      Center(
                        child: ActionChip(
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          avatar: const Icon(Icons.add_rounded, size: 15),
                          label: Text(l10n.t('카테고리', 'Category'), style: const TextStyle(fontSize: 12)),
                          onPressed: () => _showAddCategoryDialog(context, ref),
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),

        // 원터치 1줄 퀵 바 (도장/방문 아이콘 탭 시 부드럽게 펼침 · 좌측 12px / 높이 42px 통일)
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_showQuickBar
              ? const SizedBox.shrink()
              : (state.enableVisitCounter && _showVisitBarInsteadOfStamps)
                  ? VisitCounterStrip(
            targetDate: state.selectedDate,
            leadingSwitcher: ActionChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              backgroundColor: AppColors.primary.withValues(alpha: 0.12),
              side: BorderSide(color: AppColors.primary.withValues(alpha: 0.45)),
              tooltip: l10n.t('일정 도장 바로 전환', 'Switch to Stamps bar'),
              label: Text(
                l10n.t('방문 ⇄', 'Visits ⇄'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
              onPressed: () => setState(() => _showVisitBarInsteadOfStamps = false),
            ),
          )
              : SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                if (state.enableVisitCounter)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Center(
                      child: ActionChip(
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: AppColors.amberDark.withValues(alpha: 0.12),
                        side: BorderSide(color: AppColors.amberDark.withValues(alpha: 0.45)),
                        tooltip: l10n.t('방문 카운터 바로 전환', 'Switch to Visit Counter bar'),
                        label: Text(
                          l10n.t('도장 ⇄', 'Stamps ⇄'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.amberDark,
                          ),
                        ),
                        onPressed: () => setState(() => _showVisitBarInsteadOfStamps = true),
                      ),
                    ),
                  )
                else ...[
                  Center(
                    child: Text(
                      l10n.t('일정 도장:', 'Stamps:'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                ...state.templates.map((tpl) {
                  final cat = catMap[tpl.categoryId];
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Center(
                      child: InputChip(
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
                    ),
                  );
                }),
                Center(
                  child: ActionChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: const Icon(Icons.add_rounded, size: 15),
                    label: Text(l10n.t('도장 추가', 'Add Stamp'), style: const TextStyle(fontSize: 12)),
                    onPressed: () => _showAddTemplateDialog(context, ref),
                  ),
                ),
              ],
            ),
          ),
        ),

        // 드래그 중 목표 날짜 미리보기 배너 또는 날짜 탭 정밀 이동 모드 배너
        if (_hoveredDragDate != null || state.pendingMoveItem != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 2),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _hoveredDragDate != null ? AppColors.primary : const Color(0xFF3B6B8C),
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
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5),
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
                    child: const Text('취소', style: TextStyle(fontWeight: FontWeight.w700)),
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
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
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
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5),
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
                  child: const Text('닫기', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                ),
              ],
            ),
          ),
    ];

    // 본문: 월간 / 주간 / 일간 / 연간 뷰 (상단 헤더는 항상 100% 폭 고정, 아래 본문만 분할)
    final calendarContent = Column(
      children: [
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
                      todos: state.calendarVisibleTodos,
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
            child: useTimeline
                ? WeekTimelineView(
                    selectedDate: state.selectedDate,
                    events: state.visibleEvents,
                    todos: state.calendarVisibleTodos,
                    catMap: catMap,
                    onSelectDay: (d) => notifier.selectDate(d),
                  )
                : _WeekFocusedView(
                    selectedDate: state.selectedDate,
                    showLunarDates: state.showLunarDates,
                    events: state.visibleEvents,
                    todos: state.calendarVisibleTodos,
                    suggestions: state.visibleSuggestions,
                    catMap: catMap,
                    onSelectDay: (d) => notifier.selectDate(d),
                  ),
          )
        else if (state.viewMode == CalendarViewMode.year)
          Expanded(
            child: YearOverviewView(
              initialYear: state.focusedMonth.year,
              onSelectMonth: (monthDate) {
                notifier.selectDate(monthDate);
                notifier.setViewMode(CalendarViewMode.month);
              },
            ),
          )
        else
          Expanded(
            child: useTimeline
                ? DayTimelineView(
                    selectedDate: state.selectedDate,
                    events: state.visibleEvents,
                    todos: state.calendarVisibleTodos,
                    catMap: catMap,
                  )
                : SelectedDayDetailPanel(date: state.selectedDate),
          ),
      ],
    );

    final spec = widget.layoutSpec ?? AdaptiveLayoutSpec.of(context);
    final detailLayout = widget.showInlineDetailPanel
        ? spec.detailLayout
        : CalendarDetailLayout.bottomSheet;

    final Widget bodySection;
    if (detailLayout == CalendarDetailLayout.bottomSheet ||
        state.viewMode == CalendarViewMode.day ||
        state.viewMode == CalendarViewMode.year) {
      bodySection = calendarContent;
    } else if (detailLayout == CalendarDetailLayout.hingeBookSplit && spec.hingeBounds != null) {
      // 1) 폴더블 세로 힌지 책 모드 (좌: 달력 / 힌지 여백 / 우: 선택 날짜 상세)
      final hingeWidth = spec.hingeBounds!.width.clamp(12.0, 48.0);
      bodySection = Row(
        children: [
          Expanded(child: calendarContent),
          SizedBox(width: hingeWidth, child: const Center(child: VerticalDivider(width: 1))),
          Expanded(child: SelectedDayDetailPanel(date: state.selectedDate)),
        ],
      );
    } else if (detailLayout == CalendarDetailLayout.hingeTabletopSplit && spec.hingeBounds != null) {
      // 2) 폴더블 가로 힌지 테이블탑 모드 (상: 달력 / 힌지 여백 / 하: 선택 날짜 상세)
      final hingeHeight = spec.hingeBounds!.height.clamp(12.0, 48.0);
      bodySection = Column(
        children: [
          Expanded(child: calendarContent),
          SizedBox(height: hingeHeight, child: const Center(child: Divider(height: 1))),
          Expanded(child: SelectedDayDetailPanel(date: state.selectedDate)),
        ],
      );
    } else if (detailLayout == CalendarDetailLayout.bottomSplit) {
      // 3) Medium 세로 태블릿/폴더블 (iPad mini·11" 세로, Z Fold 펼침 세로): 상하 분할
      bodySection = Column(
        children: [
          Expanded(flex: 58, child: calendarContent),
          const Divider(height: 1),
          Expanded(
            flex: 42,
            child: SelectedDayDetailPanel(date: state.selectedDate),
          ),
        ],
      );
    } else {
      // 4) Expanded / Large / 가로 태블릿: 좌우 마스터-디테일 분할
      final calendarFlex = spec.isLarge ? 66 : 62;
      final detailFlex = 100 - calendarFlex;
      bodySection = Row(
        children: [
          Expanded(flex: calendarFlex, child: calendarContent),
          const VerticalDivider(width: 1),
          Expanded(
            flex: detailFlex,
            child: SelectedDayDetailPanel(date: state.selectedDate),
          ),
        ],
      );
    }

    return Column(
      children: [
        ...topHeaderWidgets,
        const Divider(height: 1),
        Expanded(child: bodySection),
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
        final appState = ref.watch(appStateProvider);
        final dayWeather = appState.weatherForDate(d);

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
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              DateFormat('M월 d일 (E)', 'ko_KR').format(d),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: isSel ? AppColors.primary : null,
                              ),
                            ),
                            if (showLunarDates)
                              Text(
                                CalendarLayoutEngine.formatLunarDate(d),
                                style: const TextStyle(fontSize: 11, color: Colors.grey),
                              ),
                            if (holiday != null)
                              Text(
                                holiday,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.coral),
                              ),
                          ],
                        ),
                        if (dayWeather != null)
                          WeekRowWeatherBadge(
                            forecast: dayWeather,
                            settings: appState.weatherSettings,
                          ),
                      ],
                    ),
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
                                  '${ev.isCancelled ? "[취소] " : (ev.isMustKeep ? "★ " : "")}${ev.isAllDay ? "[종일/연결]" : DateFormat('HH:mm').format(ev.startAt)} ${ev.title}',
                                  style: TextStyle(
                                    fontWeight: ev.isMustKeep ? FontWeight.w600 : FontWeight.w700,
                                    fontSize: 13,
                                    decoration: ev.isCancelled ? TextDecoration.lineThrough : null,
                                    color: ev.isCancelled
                                        ? Colors.grey
                                        : (ev.isMustKeep ? Colors.white : null),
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
                              const Icon(Icons.event_repeat_rounded, size: 14, color: AppColors.violet),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '[제안] ${sg.isAllDay ? "종일" : DateFormat('HH:mm').format(sg.suggestedStart)} ${sg.title}',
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
                                child: const Text('확정', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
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
                  final appState = ref.watch(appStateProvider);
                  final dayProjectGoals = appState.enableTrackerTab
                      ? appState.trackerProjects.where((p) {
                          if (p.isArchived) return false;
                          final goal = p.targetDate ?? p.endDateOnly;
                          return goal.year == day.year && goal.month == day.month && goal.day == day.day;
                        }).toList()
                      : const <TrackerProject>[];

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
                            onDoubleTap: () {
                              onSelectDay(day);
                              showEventOrTodoEditor(context, initialDate: day);
                            },
                            child: Builder(
                              builder: (cellCtx) {
                                final appState = ref.watch(appStateProvider);
                                final dayWeather = appState.weatherForDate(day);
                                final isDarkCell = Theme.of(cellCtx).brightness == Brightness.dark;
                                final weatherBg = (dayWeather != null &&
                                        appState.weatherSettings.showMonthBackground)
                                    ? CalendarWeatherStyle.cellBackgroundTint(
                                        dayWeather.condition,
                                        isDark: isDarkCell,
                                      )
                                    : Colors.transparent;
                                return Container(
                            decoration: BoxDecoration(
                              color: isHoveringDrop
                                  ? AppColors.primary.withValues(alpha: 0.16)
                                  : (isSelected
                                      ? AppColors.primary.withValues(alpha: 0.10)
                                      : weatherBg),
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
                                            fontWeight: isToday || isSelected ? FontWeight.w600 : FontWeight.w600,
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
                                      if (dayWeather != null) ...[
                                        MonthCellWeatherCorner(
                                          forecast: dayWeather,
                                          settings: appState.weatherSettings,
                                        ),
                                        if (cellStickerId != null) const SizedBox(width: 2),
                                      ],
                                      if (cellStickerId != null)
                                        CalendarStickerBadge(stickerId: cellStickerId, size: 15),
                                    ],
                                  ),
                                  SizedBox(height: (topItemsOffset - 25).clamp(2, 56)),
                                  ...dayProjectGoals.take(1).map(
                                    (proj) => Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(bottom: 2),
                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                                      decoration: BoxDecoration(
                                        color: AppColors.coralSoft,
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(color: AppColors.coral.withValues(alpha: 0.45)),
                                      ),
                                      child: Text(
                                        proj.title,
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.coral,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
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
                                                        fontWeight: FontWeight.w600,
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
                                                    ev.isCancelled ? '[취소] ${ev.title}' : ev.title,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w600,
                                                      decoration: ev.isCancelled ? TextDecoration.lineThrough : null,
                                                      color: ev.isCancelled ? Colors.grey : null,
                                                    ),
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
                                              fontWeight: FontWeight.w600,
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
                                              fontWeight: FontWeight.w600,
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
                                            Icons.event_repeat_rounded,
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
                          );
                              },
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
                              fontWeight: FontWeight.w600,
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
                  width: constraints.maxWidth <= 24
                      ? constraints.maxWidth
                      : width.clamp(24, constraints.maxWidth),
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
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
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

    final dayTodos = state.calendarVisibleTodos.where((t) => t.dueDateOnly == dayOnly).toList()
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
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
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
        if (state.weatherForDate(dayOnly) != null)
          DayDetailWeatherStrip(
            forecast: state.weatherForDate(dayOnly)!,
            settings: state.weatherSettings,
            locationLabel: state.weatherLocationLabel,
          ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (state.enableTrackerTab) ...[
                Builder(
                  builder: (ctx) {
                    final goalProjects = state.trackerProjects.where((p) {
                      if (p.isArchived) return false;
                      final goal = p.targetDate ?? p.endDateOnly;
                      return goal.year == dayOnly.year && goal.month == dayOnly.month && goal.day == dayOnly.day;
                    }).toList();
                    if (goalProjects.isEmpty) return const SizedBox.shrink();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.coralSoft.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.coral.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.t('프로젝트 목표일 (${goalProjects.length})', 'Project Goal Deadlines (${goalProjects.length})'),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.coral),
                          ),
                          const SizedBox(height: 6),
                          ...goalProjects.map((p) {
                            final pct = (p.overallProgress() * 100).round();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                children: [
                                  Icon(p.category.icon, size: 14, color: AppColors.coral),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      p.title,
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    '${p.dDayLabel()} · $pct%',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.coral),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    );
                  },
                ),
              ],
              if (state.enableTimetableTab && state.showTimetableOnCalendar && state.activeTimetables.isNotEmpty) ...[
                Builder(
                  builder: (ctx) {
                    final profileMap = {for (final p in state.timetableProfiles) p.id: p};
                    final dayClassItems = <(TimetableProfile, TimetableEntry)>[];
                    for (final tt in state.activeTimetables) {
                      final p = profileMap[tt.profileId];
                      if (p == null) continue;
                      for (final e in tt.entries.where((e) => e.weekday == dayOnly.weekday)) {
                        dayClassItems.add((p, e));
                      }
                    }
                    dayClassItems.sort((a, b) => a.$2.startMinutes.compareTo(b.$2.startMinutes));
                    if (dayClassItems.isEmpty) return const SizedBox.shrink();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.view_week_rounded, size: 16, color: AppColors.primary),
                              const SizedBox(width: 6),
                              Text(
                                l10n.t('시간표 겹쳐 보기 (${dayClassItems.length})', 'Timetable Overlay (${dayClassItems.length})'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: dayClassItems.map((pair) {
                              final p = pair.$1;
                              final e = pair.$2;
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: p.color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: p.color.withValues(alpha: 0.35)),
                                ),
                                child: Text(
                                  '${p.name} · ${e.subject} (${formatMinutesOfDay(e.startMinutes)}~${formatMinutesOfDay(e.endMinutes)})',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.color),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              Text(
                l10n.t('일정 (${dayEvents.length})', 'Events (${dayEvents.length})'),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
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
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  if (ev.isCancelled)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        l10n.t('취소됨', 'Cancelled'),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.grey,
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
                                        fontWeight: FontWeight.w600,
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
                                        fontWeight: FontWeight.w600,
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
                        Text(
                          ev.title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            decoration: ev.isCancelled ? TextDecoration.lineThrough : null,
                            color: ev.isCancelled ? Theme.of(context).hintColor : null,
                          ),
                        ),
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
                        if (ev.anniversaryKind != null || ev.giftHistory.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.darkPrimarySoft.withValues(alpha: 0.35)
                                  : AppColors.primarySoft.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: (isDark ? AppColors.darkPrimary : AppColors.primary)
                                    .withValues(alpha: 0.25),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${(ev.anniversaryKind ?? AnniversaryKind.birthday).emoji} ${l10n.t('기념일 · 경조사 히스토리', 'Anniversary & Gift History')}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? AppColors.darkPrimaryLight : AppColors.primary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                if (ev.giftHistory.isEmpty)
                                  Text(
                                    l10n.t('아직 선물·축의금 기록이 없습니다.', 'No gift records yet.'),
                                    style: AppTypography.caption.copyWith(
                                      color: Theme.of(context).hintColor,
                                    ),
                                  )
                                else
                                  ...ev.giftHistory.take(3).map(
                                        (g) => Padding(
                                          padding: const EdgeInsets.only(bottom: 2),
                                          child: Text(
                                            '• ${g.formatOneLineKo()}',
                                            style: AppTypography.caption,
                                          ),
                                        ),
                                      ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      avatar: const Icon(Icons.add_rounded, size: 15),
                                      label: Text(l10n.t('기록 추가', 'Add Record')),
                                      onPressed: () => showAddGiftHistoryDialog(
                                        context,
                                        eventTitle: ev.title,
                                        initialYear: dayOnly.year,
                                        onSave: ({
                                          required year,
                                          required direction,
                                          amountWon,
                                          required itemNote,
                                          placeMealNote,
                                          memo,
                                        }) {
                                          notifier.addGiftHistoryEntry(
                                            eventId: ev.id,
                                            year: year,
                                            direction: direction,
                                            amountWon: amountWon,
                                            itemNote: itemNote,
                                            placeMealNote: placeMealNote,
                                            memo: memo,
                                            defaultKind: ev.anniversaryKind ?? AnniversaryKind.birthday,
                                          );
                                        },
                                      ),
                                    ),
                                    ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      avatar: const Icon(Icons.shopping_bag_outlined, size: 15),
                                      label: Text(l10n.t('쇼핑에 선물 추가', 'Add Gift to Shop')),
                                      onPressed: () {
                                        if (!state.enableShoppingList) {
                                          notifier.setEnableShoppingList(true);
                                        }
                                        notifier.addShoppingItem(
                                          groupId: kShoppingGroupGroceryId,
                                          title: '${ev.title} 선물',
                                        );
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text("'${ev.title} 선물'이 쇼핑 리스트에 추가되었습니다."),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ],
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
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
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
                    const Icon(Icons.event_repeat_rounded, size: 16, color: AppColors.violet),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '반복 제안 일정 (${daySuggestions.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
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
                                sg.reasonBadge,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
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
                        Text(sg.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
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
                              style: AppButtonStyles.toolbarFilled,
                              onPressed: () => notifier.acceptSuggestion(sg),
                              icon: const Icon(Icons.check_rounded, size: 16),
                              label: const Text('일정 확정'),
                            ),
                            if (sg.suggestedRrule != null)
                              OutlinedButton.icon(
                                style: AppButtonStyles.toolbarOutlined,
                                onPressed: () => notifier.acceptSuggestion(sg, registerAsRecurring: true),
                                icon: const Icon(Icons.repeat_rounded, size: 15),
                                label: const Text('정식 반복 등록'),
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
