import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/calendar_models.dart';
import 'calendar_context_menu.dart';
import 'event_editor_dialog.dart';

/// 일간·주간 달력 및 주간 공유 카드의 보기 방식 (false = 목록형, true = 세로 시간축 타임라인형)
final calendarTimelineModeProvider = StateProvider<bool>((ref) => false);

class _TimedBlockLayout {
  final CalendarEvent event;
  final int startMin;
  final int endMin;
  final int lane;
  final int laneCount;

  const _TimedBlockLayout({
    required this.event,
    required this.startMin,
    required this.endMin,
    required this.lane,
    required this.laneCount,
  });
}

List<_TimedBlockLayout> _packTimedBlocks(List<CalendarEvent> timedEvents) {
  if (timedEvents.isEmpty) return const [];
  final items = timedEvents.map((ev) {
    final s = (ev.startAt.hour * 60 + ev.startAt.minute).clamp(0, 23 * 60 + 35);
    final rawEnd = ev.endAt.hour * 60 + ev.endAt.minute;
    final e = (rawEnd <= s ? s + 45 : rawEnd).clamp(s + 25, 24 * 60);
    return (ev: ev, s: s, e: e);
  }).toList()
    ..sort((a, b) {
      final cmp = a.s.compareTo(b.s);
      return cmp != 0 ? cmp : b.e.compareTo(a.e);
    });

  // 겹치는 일정 클러스터별로 독립 레인 분할 (겹치지 않는 일정은 100% 폭 유지, 겹치는 일정은 오버랩 없이 좌우 축소)
  final result = <_TimedBlockLayout>[];
  var cluster = <({CalendarEvent ev, int s, int e})>[];
  int clusterMaxEnd = -1;

  void flushCluster() {
    if (cluster.isEmpty) return;
    final laneEnds = <int>[];
    final assigned = <({CalendarEvent ev, int s, int e, int lane})>[];
    for (final it in cluster) {
      int lane = -1;
      for (int i = 0; i < laneEnds.length; i++) {
        if (laneEnds[i] <= it.s) {
          lane = i;
          laneEnds[i] = it.e;
          break;
        }
      }
      if (lane == -1) {
        lane = laneEnds.length;
        laneEnds.add(it.e);
      }
      assigned.add((ev: it.ev, s: it.s, e: it.e, lane: lane));
    }
    final totalLanes = laneEnds.length.clamp(1, 6);
    for (final a in assigned) {
      result.add(
        _TimedBlockLayout(
          event: a.ev,
          startMin: a.s,
          endMin: a.e,
          lane: a.lane.clamp(0, totalLanes - 1),
          laneCount: totalLanes,
        ),
      );
    }
    cluster = [];
    clusterMaxEnd = -1;
  }

  for (final it in items) {
    if (cluster.isNotEmpty && it.s >= clusterMaxEnd) {
      flushCluster();
    }
    cluster.add(it);
    if (it.e > clusterMaxEnd) clusterMaxEnd = it.e;
  }
  flushCluster();
  return result;
}

/// 일간 세로 시간축(타임라인) 뷰 — 최상단 [☑ 할 일 · 종일] 고정 + 00:00~24:00 세로 시간축
class DayTimelineView extends ConsumerStatefulWidget {
  final DateTime selectedDate;
  final List<CalendarEvent> events;
  final List<TodoItem> todos;
  final Map<String, CalendarCategory> catMap;

  const DayTimelineView({
    super.key,
    required this.selectedDate,
    required this.events,
    required this.todos,
    required this.catMap,
  });

  @override
  ConsumerState<DayTimelineView> createState() => _DayTimelineViewState();
}

class _DayTimelineViewState extends ConsumerState<DayTimelineView> {
  static const double _hourHeight = 56.0;
  static const double _axisWidth = 50.0;
  late final ScrollController _scrollCtrl;

  @override
  void initState() {
    super.initState();
    // 기본 07:30 위치로 부드럽게 초기 스크롤
    _scrollCtrl = ScrollController(initialScrollOffset: 7.5 * _hourHeight);
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dayOnly = DateTime(
      widget.selectedDate.year,
      widget.selectedDate.month,
      widget.selectedDate.day,
    );
    final now = DateTime.now();
    final isToday = now.year == dayOnly.year &&
        now.month == dayOnly.month &&
        now.day == dayOnly.day;

    final dayEvents = widget.events
        .where((e) => !e.startDateOnly.isAfter(dayOnly) && !e.endDateOnly.isBefore(dayOnly))
        .toList();
    final allDayEvents = dayEvents.where((e) => e.isAllDay || e.isMultiDay).toList();
    final timedEvents = dayEvents.where((e) => !e.isAllDay && !e.isMultiDay).toList();
    final dayTodos = widget.todos.where((t) => t.dueDateOnly == dayOnly).toList();
    final packed = _packTimedBlocks(timedEvents);

    return Column(
      children: [
        // 1) 최상단 고정: 할 일(1탭 체크) + 종일 일정
        if (dayTodos.isNotEmpty || allDayEvents.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
                  : const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Theme.of(context).dividerColor
                    : AppColors.amber.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '☑ ${l10n.t('할 일 · 종일 일정', 'To-Dos & All-Day')}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDark ? const Color(0xFFFCD34D) : AppColors.amberDark,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ...dayTodos.map(
                      (td) => InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => notifier.toggleTodoCompleted(td.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Theme.of(context).dividerColor),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                td.isCompleted
                                    ? Icons.check_box_rounded
                                    : Icons.check_box_outline_blank_rounded,
                                size: 15,
                                color: td.isCompleted ? AppColors.emerald : AppColors.amberDark,
                              ),
                              const SizedBox(width: 4),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 180),
                                child: Text(
                                  td.title,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    decoration: td.isCompleted ? TextDecoration.lineThrough : null,
                                    color: td.isCompleted ? Theme.of(context).hintColor : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    ...allDayEvents.map((ev) {
                      final color = ev.isCancelled
                          ? Colors.grey
                          : (widget.catMap[ev.categoryId]?.color ?? AppColors.primary);
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => showEventOrTodoEditor(
                          context,
                          initialDate: dayOnly,
                          existingEvent: ev,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: ev.isCancelled ? 0.14 : 0.16),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: color.withValues(alpha: 0.45)),
                          ),
                          child: Text(
                            ev.isCancelled ? '[취소] ${ev.title}' : ev.title,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              decoration: ev.isCancelled ? TextDecoration.lineThrough : null,
                              color: ev.isCancelled ? Theme.of(context).hintColor : null,
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),
          ),

        // 2) 세로 시간축 (00:00 ~ 24:00)
        Expanded(
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            padding: const EdgeInsets.fromLTRB(8, 6, 12, 80),
            child: SizedBox(
              height: 24 * _hourHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final contentWidth =
                      (constraints.maxWidth - _axisWidth).clamp(120.0, 2000.0);
                  final nowMin = now.hour * 60 + now.minute;

                  return Stack(
                    children: [
                      // 시간 눈금 + 가로선
                      for (int h = 0; h < 24; h++)
                        Positioned(
                          top: h * _hourHeight,
                          left: 0,
                          right: 0,
                          height: _hourHeight,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: _axisWidth,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: Text(
                                    '${h.toString().padLeft(2, '0')}:00',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(context).hintColor,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: Border(
                                      top: BorderSide(
                                        color: Theme.of(context)
                                            .dividerColor
                                            .withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // 일정 블록
                      for (final b in packed)
                        Positioned(
                          top: (b.startMin / 60.0) * _hourHeight + 1,
                          left: _axisWidth + (contentWidth / b.laneCount) * b.lane + 2,
                          width: (contentWidth / b.laneCount) - 4,
                          height: (((b.endMin - b.startMin) / 60.0) * _hourHeight - 2)
                              .clamp(28.0, 24 * _hourHeight),
                          child: _TimelineEventTile(
                            event: b.event,
                            color: widget.catMap[b.event.categoryId]?.color ?? AppColors.primary,
                            dayOnly: dayOnly,
                          ),
                        ),

                      // 현재 시각 표시선
                      if (isToday)
                        Positioned(
                          top: (nowMin / 60.0) * _hourHeight,
                          left: _axisWidth - 5,
                          right: 0,
                          child: Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: const BoxDecoration(
                                  color: AppColors.coral,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Expanded(
                                child: Container(height: 1.8, color: AppColors.coral),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 주간 7일 세로 시간축(타임라인) 뷰 — 월~일 7열 + 최상단 할 일·종일 고정
class WeekTimelineView extends ConsumerStatefulWidget {
  final DateTime selectedDate;
  final List<CalendarEvent> events;
  final List<TodoItem> todos;
  final Map<String, CalendarCategory> catMap;
  final void Function(DateTime) onSelectDay;

  const WeekTimelineView({
    super.key,
    required this.selectedDate,
    required this.events,
    required this.todos,
    required this.catMap,
    required this.onSelectDay,
  });

  @override
  ConsumerState<WeekTimelineView> createState() => _WeekTimelineViewState();
}

class _WeekTimelineViewState extends ConsumerState<WeekTimelineView> {
  static const double _hourHeight = 48.0;
  static const double _axisWidth = 40.0;
  late final ScrollController _scrollCtrl;

  @override
  void initState() {
    super.initState();
    _scrollCtrl = ScrollController(initialScrollOffset: 8.0 * _hourHeight);
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final refDay = DateTime(
      widget.selectedDate.year,
      widget.selectedDate.month,
      widget.selectedDate.day,
    );
    final monday = DateTime(refDay.year, refDay.month, refDay.day - (refDay.weekday - 1));
    final weekDays = List.generate(
      7,
      (i) => DateTime(monday.year, monday.month, monday.day + i),
    );
    const wdKo = ['월', '화', '수', '목', '금', '토', '일'];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final topItemsPerDay = weekDays.map((d) {
      final todos = widget.todos.where((t) => t.dueDateOnly == d).toList();
      final allDays = widget.events
          .where((e) =>
              (e.isAllDay || e.isMultiDay) &&
              !e.startDateOnly.isAfter(d) &&
              !e.endDateOnly.isBefore(d))
          .toList();
      return (todos: todos, allDays: allDays);
    }).toList();
    final hasAnyTop = topItemsPerDay.any((x) => x.todos.isNotEmpty || x.allDays.isNotEmpty);

    return Column(
      children: [
        // 요일 헤더
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 8, 4),
          child: Row(
            children: [
              const SizedBox(width: _axisWidth),
              ...List.generate(7, (i) {
                final d = weekDays[i];
                final isToday = d == today;
                final isSel = d == refDay;
                return Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => widget.onSelectDay(d),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Column(
                        children: [
                          Text(
                            wdKo[i],
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: i == 6
                                  ? AppColors.coral
                                  : (i == 5 ? AppColors.sky : Theme.of(context).hintColor),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isToday
                                  ? AppColors.primary
                                  : (isSel ? AppColors.primary.withValues(alpha: 0.16) : null),
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${d.day}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isToday ? Colors.white : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),

        // 최상단 고정: 요일별 할 일 · 종일 일정
        if (hasAnyTop)
          Container(
            padding: const EdgeInsets.fromLTRB(6, 4, 8, 5),
            decoration: BoxDecoration(
              color: isDark
                  ? Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35)
                  : const Color(0xFFFFFBEB),
              border: Border(
                top: BorderSide(color: Theme.of(context).dividerColor),
                bottom: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _axisWidth,
                  child: Text(
                    '할일',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: isDark ? const Color(0xFFFCD34D) : AppColors.amberDark,
                    ),
                  ),
                ),
                ...List.generate(7, (i) {
                  final bundle = topItemsPerDay[i];
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: Column(
                        children: [
                          ...bundle.todos.take(2).map(
                                (td) => Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 2),
                                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: AppColors.amber.withValues(alpha: isDark ? 0.28 : 0.22),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    '☑${td.title}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      decoration: td.isCompleted ? TextDecoration.lineThrough : null,
                                    ),
                                  ),
                                ),
                              ),
                          ...bundle.allDays.take(2).map((ev) {
                            final c = ev.isCancelled
                                ? Colors.grey
                                : (widget.catMap[ev.categoryId]?.color ?? AppColors.primary);
                            return Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 2),
                              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: c.withValues(alpha: ev.isCancelled ? 0.14 : 0.2),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                ev.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  decoration: ev.isCancelled ? TextDecoration.lineThrough : null,
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),

        // 7열 세로 시간축
        Expanded(
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            padding: const EdgeInsets.fromLTRB(6, 4, 8, 80),
            child: SizedBox(
              height: 24 * _hourHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final colWidth = ((constraints.maxWidth - _axisWidth) / 7).clamp(24.0, 300.0);
                  final nowMin = now.hour * 60 + now.minute;

                  return Stack(
                    children: [
                      for (int h = 0; h < 24; h++)
                        Positioned(
                          top: h * _hourHeight,
                          left: 0,
                          right: 0,
                          height: _hourHeight,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: _axisWidth,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Text(
                                    h.toString().padLeft(2, '0'),
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(context).hintColor,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: Border(
                                      top: BorderSide(
                                        color: Theme.of(context)
                                            .dividerColor
                                            .withValues(alpha: 0.5),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // 세로 요일 구분선 + 각 요일 일정 블록
                      for (int col = 0; col < 7; col++) ...[
                        Positioned(
                          top: 0,
                          bottom: 0,
                          left: _axisWidth + col * colWidth,
                          width: 1,
                          child: Container(
                            color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
                          ),
                        ),
                        ..._packTimedBlocks(
                          widget.events
                              .where((e) =>
                                  !e.isAllDay &&
                                  !e.isMultiDay &&
                                  !e.startDateOnly.isAfter(weekDays[col]) &&
                                  !e.endDateOnly.isBefore(weekDays[col]))
                              .toList(),
                        ).map((b) {
                          final w = (colWidth / b.laneCount) - 2;
                          return Positioned(
                            top: (b.startMin / 60.0) * _hourHeight + 1,
                            left: _axisWidth + col * colWidth + (colWidth / b.laneCount) * b.lane + 1,
                            width: w.clamp(14.0, 300.0),
                            height: (((b.endMin - b.startMin) / 60.0) * _hourHeight - 2)
                                .clamp(22.0, 24 * _hourHeight),
                            child: _TimelineEventTile(
                              event: b.event,
                              color: widget.catMap[b.event.categoryId]?.color ?? AppColors.primary,
                              dayOnly: weekDays[col],
                              compact: true,
                            ),
                          );
                        }),
                        if (weekDays[col] == today)
                          Positioned(
                            top: (nowMin / 60.0) * _hourHeight,
                            left: _axisWidth + col * colWidth,
                            width: colWidth,
                            child: Container(height: 2, color: AppColors.coral),
                          ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TimelineEventTile extends ConsumerWidget {
  final CalendarEvent event;
  final Color color;
  final DateTime dayOnly;
  final bool compact;

  const _TimelineEventTile({
    required this.event,
    required this.color,
    required this.dayOnly,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cancelled = event.isCancelled;
    final tint = cancelled ? Colors.grey : color;
    final startStr =
        '${event.startAt.hour.toString().padLeft(2, '0')}:${event.startAt.minute.toString().padLeft(2, '0')}';
    final endStr =
        '${event.endAt.hour.toString().padLeft(2, '0')}:${event.endAt.minute.toString().padLeft(2, '0')}';
    final tooltipText = StringBuffer()
      ..write(cancelled ? '[취소] ${event.title}' : event.title)
      ..write('\n$startStr ~ $endStr');
    if (event.locationName != null && event.locationName!.trim().isNotEmpty) {
      tooltipText.write('\n📍 ${event.locationName!.trim()}');
    }

    return Tooltip(
      message: tooltipText.toString(),
      waitDuration: const Duration(milliseconds: 220),
      showDuration: const Duration(seconds: 3),
      preferBelow: false,
      child: CalendarContextTrigger(
      onOpenMenu: (pos) => showEventContextMenu(
        context: context,
        ref: ref,
        event: event,
        globalPosition: pos,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(compact ? 6 : 10),
        onTap: () => showEventOrTodoEditor(
          context,
          initialDate: dayOnly,
          existingEvent: event,
        ),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 3 : 8,
            vertical: compact ? 2 : 4,
          ),
          decoration: BoxDecoration(
            color: tint.withValues(alpha: cancelled ? (isDark ? 0.16 : 0.12) : (isDark ? 0.28 : 0.16)),
            borderRadius: BorderRadius.circular(compact ? 6 : 10),
            border: Border(
              left: BorderSide(color: tint, width: compact ? 2.5 : 3.5),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                cancelled ? '[취소] ${event.title}' : event.title,
                maxLines: compact ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 9.5 : 12,
                  fontWeight: FontWeight.w700,
                  decoration: cancelled ? TextDecoration.lineThrough : null,
                  color: cancelled ? Theme.of(context).hintColor : null,
                ),
              ),
              if (!compact)
                Text(
                  '$startStr${event.locationName != null ? ' · ${event.locationName}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    decoration: cancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
