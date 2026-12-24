import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/calendar_engine/year_overview_engine.dart';
import '../../domain/models/project_tracker_models.dart';

/// 연간 한눈에 보기 (12개월 미니 그리드) + 52주 포모도로·프로젝트 달성 잔디 히트맵
class YearOverviewView extends ConsumerStatefulWidget {
  final int initialYear;
  final ValueChanged<DateTime> onSelectMonth;

  const YearOverviewView({
    super.key,
    required this.initialYear,
    required this.onSelectMonth,
  });

  @override
  ConsumerState<YearOverviewView> createState() => _YearOverviewViewState();
}

class _YearOverviewViewState extends ConsumerState<YearOverviewView> {
  late int _year;
  DateTime? _inspectedHeatmapDate;

  @override
  void initState() {
    super.initState();
    _year = widget.initialYear;
  }

  @override
  void didUpdateWidget(covariant YearOverviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialYear != widget.initialYear && _year != widget.initialYear) {
      _year = widget.initialYear;
      _inspectedHeatmapDate = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(appStateProvider);
    final todayNow = DateTime.now();
    final today = DateTime(todayNow.year, todayNow.month, todayNow.day);

    final visibleCalIds = state.calendars
        .where((c) => c.isVisible && !c.isAutoDeduplicated)
        .map((c) => c.id)
        .toSet();
    final filteredRaw = state.events.where((e) {
      if (e.isDeleted) return false;
      if (!visibleCalIds.contains(e.calendarId)) return false;
      if (state.showOnlyMustKeep && !e.isMustKeep) return false;
      if (state.activeCategoryFilterId != null &&
          e.categoryId != state.activeCategoryFilterId) {
        return false;
      }
      return true;
    }).toList();
    final expandedYearEvents = CalendarLayoutEngine.expandRecurringEventsForRange(
      events: filteredRaw,
      rangeStart: DateTime(_year, 1, 1),
      rangeEnd: DateTime(_year, 12, 31),
    );

    final data = YearOverviewEngine.build(
      year: _year,
      events: expandedYearEvents,
      projects: state.trackerProjects,
      referenceToday: today,
    );

    final inspectedSummary = _inspectedHeatmapDate != null
        ? data.summaryFor(_inspectedHeatmapDate!)
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final crossAxisCount = w >= 1100
            ? 6
            : (w >= 780 ? 4 : (w >= 500 ? 3 : 2));

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1) 연도 헤더 + 범례
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      IconButton.outlined(
                        style: AppButtonStyles.toolbarIcon,
                        onPressed: () => setState(() {
                          _year--;
                          _inspectedHeatmapDate = null;
                        }),
                        icon: const Icon(Icons.chevron_left_rounded, size: 18),
                      ),
                      Text(
                        '$_year년 연간 보기',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      IconButton.outlined(
                        style: AppButtonStyles.toolbarIcon,
                        onPressed: () => setState(() {
                          _year++;
                          _inspectedHeatmapDate = null;
                        }),
                        icon: const Icon(Icons.chevron_right_rounded, size: 18),
                      ),
                      if (_year != today.year)
                        TextButton(
                          onPressed: () => setState(() {
                            _year = today.year;
                            _inspectedHeatmapDate = null;
                          }),
                          child: Text(l10n.t('올해', 'This Year')),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    children: [
                      _LegendDot(color: AppColors.primary, label: l10n.t('오늘', 'Today')),
                      _LegendDot(color: const Color(0xFFD4653F), label: l10n.t('시험·D-Day', 'D-Day')),
                      _LegendDot(color: const Color(0xFF3B6B8C), label: l10n.t('장기·휴가', 'Multi-day')),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 2) 12개월 미니 그리드
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 12,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 196,
                ),
                itemBuilder: (ctx, idx) {
                  final month = idx + 1;
                  return _MiniMonthCard(
                    year: _year,
                    month: month,
                    today: today,
                    data: data,
                    onTap: () => widget.onSelectMonth(DateTime(_year, month, 1)),
                  );
                },
              ),
              const SizedBox(height: 20),

              // 3) 연간 요약 KPI 카드 3종
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _YearKpiCard(
                    icon: Icons.timer_rounded,
                    color: AppColors.emerald,
                    label: l10n.t('누적 포모도로 집중', 'Total Focus'),
                    value: formatFocusMinutesKo(data.totalFocusMinutes),
                  ),
                  _YearKpiCard(
                    icon: Icons.local_fire_department_rounded,
                    color: AppColors.primary,
                    label: l10n.t('최장 연속 달성', 'Longest Streak'),
                    value: '${data.longestStreakDays}일',
                  ),
                  _YearKpiCard(
                    icon: Icons.flag_rounded,
                    color: AppColors.amber,
                    label: l10n.t('완료 D-Day · 활동일', 'D-Day · Active'),
                    value: '${data.completedDdayCount}건 · ${data.activeDaysCount}일',
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 4) 52주 집중·달성 잔디 히트맵
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.grid_on_rounded,
                          size: 18,
                          color: AppColors.emerald,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            l10n.t(
                              '$_year년 포모도로 집중 · 프로젝트 달성 잔디 히트맵',
                              '$_year Focus & Achievement Heatmap',
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        _HeatmapLevelLegend(),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: _YearHeatmapGrid(
                        year: _year,
                        data: data,
                        selectedDate: _inspectedHeatmapDate,
                        onSelectDate: (d) =>
                            setState(() => _inspectedHeatmapDate = d),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (inspectedSummary != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.emeraldSoft.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${inspectedSummary.date.year}.${inspectedSummary.date.month}.${inspectedSummary.date.day}  ·  '
                          '집중 ${formatFocusMinutesKo(inspectedSummary.focusMinutes)}  ·  '
                          '프로젝트 완료 ${inspectedSummary.completedTasks}건  ·  '
                          '일정 ${inspectedSummary.eventCount}건',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      Text(
                        l10n.t(
                          '날짜 칸을 탭하면 해당 날짜의 집중 시간과 달성 항목을 확인할 수 있습니다.',
                          'Tap any cell to inspect focus minutes and completed items.',
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Theme.of(context).hintColor,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MiniMonthCard extends StatelessWidget {
  final int year;
  final int month;
  final DateTime today;
  final YearOverviewData data;
  final VoidCallback onTap;

  const _MiniMonthCard({
    required this.year,
    required this.month,
    required this.today,
    required this.data,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final first = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final leadingBlanks = first.weekday % 7; // 일=0 .. 토=6
    final isCurrentMonth = year == today.year && month == today.month;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isCurrentMonth
              ? AppColors.primarySoft.withValues(alpha: 0.45)
              : Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isCurrentMonth
                ? AppColors.primary
                : Theme.of(context).dividerColor,
            width: isCurrentMonth ? 1.6 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$month월',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                color: isCurrentMonth ? AppColors.primary : null,
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                itemCount: leadingBlanks + daysInMonth,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 1,
                  crossAxisSpacing: 1,
                ),
                itemBuilder: (_, cellIdx) {
                  if (cellIdx < leadingBlanks) return const SizedBox.shrink();
                  final dayNum = cellIdx - leadingBlanks + 1;
                  final d = DateTime(year, month, dayNum);
                  final summary = data.summaryFor(d);
                  final isToday = d == today;

                  Color? bg;
                  Color? fg;
                  if (isToday) {
                    bg = AppColors.primary;
                    fg = Colors.white;
                  } else if (summary.hasDday || summary.hasMustKeep) {
                    bg = const Color(0xFFFEE2E2);
                    fg = const Color(0xFFB91C1C);
                  } else if (summary.isMultiDaySpan) {
                    bg = const Color(0xFFDBEAFE);
                    fg = const Color(0xFF1D4ED8);
                  } else if (summary.eventCount > 0) {
                    bg = AppColors.primarySoft.withValues(alpha: 0.55);
                  }

                  return Container(
                    alignment: Alignment.center,
                    decoration: bg != null
                        ? BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(4),
                          )
                        : null,
                    child: Text(
                      '$dayNum',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: (isToday || summary.hasDday)
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _YearHeatmapGrid extends StatelessWidget {
  final int year;
  final YearOverviewData data;
  final DateTime? selectedDate;
  final ValueChanged<DateTime> onSelectDate;

  const _YearHeatmapGrid({
    required this.year,
    required this.data,
    required this.selectedDate,
    required this.onSelectDate,
  });

  Color _levelColor(BuildContext context, int level) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (level) {
      case 1:
        return const Color(0xFFA7F3D0);
      case 2:
        return const Color(0xFF34D399);
      case 3:
        return const Color(0xFF3E8064);
      case 4:
        return const Color(0xFF047857);
      default:
        return isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final jan1 = DateTime(year, 1, 1);
    final dec31 = DateTime(year, 12, 31);
    final startSunday = DateTime(jan1.year, jan1.month, jan1.day - (jan1.weekday % 7));
    final totalDays = dec31.difference(startSunday).inDays + 1;
    final weekCount = (totalDays / 7).ceil();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(weekCount, (w) {
        return Padding(
          padding: const EdgeInsets.only(right: 3),
          child: Column(
            children: List.generate(7, (d) {
              final date = DateTime(
                startSunday.year,
                startSunday.month,
                startSunday.day + w * 7 + d,
              );
              if (date.year != year) {
                return const SizedBox(width: 13, height: 16);
              }
              final summary = data.summaryFor(date);
              final isSelected = selectedDate == date;
              return Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: GestureDetector(
                  onTap: () => onSelectDate(date),
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: _levelColor(context, summary.activityLevel),
                      borderRadius: BorderRadius.circular(3),
                      border: isSelected
                          ? Border.all(color: AppColors.primary, width: 1.5)
                          : null,
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      }),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _HeatmapLevelLegend extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const colors = [
      Color(0xFFE2E8F0),
      Color(0xFFA7F3D0),
      Color(0xFF34D399),
      Color(0xFF3E8064),
      Color(0xFF047857),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('적음 ', style: TextStyle(fontSize: 10.5)),
        ...colors.map(
          (c) => Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(2.5),
            ),
          ),
        ),
        const Text(' 많음', style: TextStyle(fontSize: 10.5)),
      ],
    );
  }
}

class _YearKpiCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  const _YearKpiCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 165),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: color.withValues(alpha: 0.14),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).hintColor,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
