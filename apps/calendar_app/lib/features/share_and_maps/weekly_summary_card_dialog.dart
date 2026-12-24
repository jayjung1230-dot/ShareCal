import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/calendar_engine/weekly_summary_card_engine.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';
import '../calendar/calendar_timeline_views.dart';

/// 이번 주 가족/팀 일정 요약 1장 카드(PNG 이미지 1탭 공유) 모달
Future<void> showWeeklySummaryCardDialog(
  BuildContext context,
  WidgetRef ref, {
  DateTime? referenceDate,
}) {
  return showAdaptiveModal<void>(
    context: context,
    maxWidth: 640,
    builder: (_) => _WeeklySummaryCardSheet(
      initialDate: referenceDate ?? ref.read(appStateProvider).selectedDate,
    ),
  );
}

class _WeeklySummaryCardSheet extends ConsumerStatefulWidget {
  final DateTime initialDate;
  const _WeeklySummaryCardSheet({required this.initialDate});

  @override
  ConsumerState<_WeeklySummaryCardSheet> createState() =>
      _WeeklySummaryCardSheetState();
}

class _WeeklySummaryCardSheetState
    extends ConsumerState<_WeeklySummaryCardSheet> {
  final _cardKey = GlobalKey();
  late DateTime _refDate;
  WeeklySummaryScope _scope = WeeklySummaryScope.allFamily;
  String? _profileId;
  bool _includeTimetable = true;
  bool _includeTodoAndSupplies = true;
  bool _hideExpenseAmounts = true;
  bool _timelineCardMode = false;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _timelineCardMode = ref.read(calendarTimelineModeProvider);
    _refDate = DateTime(
      widget.initialDate.year,
      widget.initialDate.month,
      widget.initialDate.day,
    );
  }

  Future<void> _sharePng(
    BuildContext context,
    WeeklySummaryData data,
    String title,
  ) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final l10n = AppL10n.of(context);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      Uint8List? pngBytes;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 2.5);
        final byteData =
            await image.toByteData(format: ui.ImageByteFormat.png);
        pngBytes = byteData?.buffer.asUint8List();
      }
      final plainText = data.toPlainTextSummary(headerTitle: title);
      final ok = await NativePlatformBridge.openNativeShareSheet(
        plainText,
        imageBytes: pngBytes,
      );
      if (context.mounted && !ok) {
        await Clipboard.setData(ClipboardData(text: plainText));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                l10n.t('주간 요약 텍스트가 클립보드에 복사되었습니다.', 'Weekly summary copied.'),
              ),
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(appStateProvider);
    final weekStart = DateTime(_refDate.year, _refDate.month, _refDate.day - (_refDate.weekday - 1));
    final weekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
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
    final expandedWeekEvents = CalendarLayoutEngine.expandRecurringEventsForRange(
      events: filteredRaw,
      rangeStart: weekStart,
      rangeEnd: DateTime(weekEnd.year, weekEnd.month, weekEnd.day + 30),
    );

    final data = WeeklySummaryCardEngine.build(
      options: WeeklySummaryOptions(
        referenceDate: _refDate,
        scope: _scope,
        profileId: _scope == WeeklySummaryScope.profile ? _profileId : null,
        includeTimetable: _includeTimetable,
        includeTodoAndSupplies: _includeTodoAndSupplies,
        hideExpenseAmounts: _hideExpenseAmounts,
      ),
      events: expandedWeekEvents,
      todos: state.visibleTodos,
      activeTimetables: state.activeTimetables,
      categories: state.categories,
      profiles: state.timetableProfiles,
    );

    final selectedProfileName = switch (_scope) {
      WeeklySummaryScope.allFamily => l10n.t('우리 가족', 'All Family'),
      WeeklySummaryScope.selfOnly => l10n.t('사용자 본인', 'My'),
      WeeklySummaryScope.profile => state.timetableProfiles
              .where((p) => p.id == _profileId)
              .map((p) => p.name)
              .firstOrNull ??
          l10n.t('우리 가족', 'All Family'),
    };
    final cardHeaderTitle = '$selectedProfileName 주간 브리핑';
    const wdNames = ['월', '화', '수', '목', '금', '토', '일'];

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.view_week_rounded, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('주간 일정 요약 1장 카드', 'Weekly Summary Card'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // 주간 이동 + 프로필 선택
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton.outlined(
                  style: AppButtonStyles.toolbarIcon,
                  onPressed: () => setState(
                    () => _refDate = _refDate.subtract(const Duration(days: 7)),
                  ),
                  icon: const Icon(Icons.chevron_left_rounded, size: 18),
                ),
                Text(
                  '${data.weekStart.month}/${data.weekStart.day} ~ ${data.weekEnd.month}/${data.weekEnd.day}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                IconButton.outlined(
                  style: AppButtonStyles.toolbarIcon,
                  onPressed: () => setState(
                    () => _refDate = _refDate.add(const Duration(days: 7)),
                  ),
                  icon: const Icon(Icons.chevron_right_rounded, size: 18),
                ),
                ChoiceChip(
                  label: Text(l10n.t('전체 가족', 'All Family'), style: const TextStyle(fontSize: 12)),
                  selected: _scope == WeeklySummaryScope.allFamily,
                  onSelected: (_) => setState(() {
                    _scope = WeeklySummaryScope.allFamily;
                    _profileId = null;
                  }),
                ),
                ChoiceChip(
                  label: Text(l10n.t('사용자 본인', 'Me'), style: const TextStyle(fontSize: 12)),
                  selected: _scope == WeeklySummaryScope.selfOnly,
                  onSelected: (_) => setState(() {
                    _scope = WeeklySummaryScope.selfOnly;
                    _profileId = null;
                  }),
                ),
                ...state.timetableProfiles.map(
                  (p) => ChoiceChip(
                    label: Text(p.name, style: const TextStyle(fontSize: 12)),
                    selected: _scope == WeeklySummaryScope.profile && _profileId == p.id,
                    onSelected: (_) => setState(() {
                      _scope = WeeklySummaryScope.profile;
                      _profileId = p.id;
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 포함 옵션 칩 + 목록/타임라인 카드 전환
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  height: 36,
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    style: AppButtonStyles.toolbarSegmented,
                    segments: [
                      ButtonSegment(
                        value: false,
                        icon: const Icon(Icons.view_list_rounded, size: 15),
                        label: Text(l10n.t('목록 카드', 'List')),
                      ),
                      ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.schedule_rounded, size: 15),
                        label: Text(l10n.t('타임라인 카드', 'Timeline')),
                      ),
                    ],
                    selected: {_timelineCardMode},
                    onSelectionChanged: (s) => setState(() => _timelineCardMode = s.first),
                  ),
                ),
                FilterChip(
                  label: const Text('시간표·학원 포함', style: TextStyle(fontSize: 11.5)),
                  selected: _includeTimetable,
                  onSelected: (v) => setState(() => _includeTimetable = v),
                ),
                FilterChip(
                  label: const Text('할 일·준비물 포함', style: TextStyle(fontSize: 11.5)),
                  selected: _includeTodoAndSupplies,
                  onSelected: (v) => setState(() => _includeTodoAndSupplies = v),
                ),
                FilterChip(
                  label: const Text('지출 금액 숨김', style: TextStyle(fontSize: 11.5)),
                  selected: _hideExpenseAmounts,
                  onSelected: (v) => setState(() => _hideExpenseAmounts = v),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // PNG로 캡처될 실제 인포그래픽 카드
            RepaintBoundary(
              key: _cardKey,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.25),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 카드 헤더
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cardHeaderTitle,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${data.weekStart.year}.${data.weekStart.month}.${data.weekStart.day}(월) ~ ${data.weekEnd.month}.${data.weekEnd.day}(일) · 일정 ${data.totalEvents}건 · 필수 ${data.mustKeepCount}건',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.92),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (data.featuredDdayTitle != null &&
                              data.featuredDdayLabel != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    data.featuredDdayLabel!,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  Text(
                                    data.featuredDdayTitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.9),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 월~일 7일 요약 (목록형 또는 타임라인형)
                    if (_timelineCardMode)
                      _WeeklyTimelineShareGrid(data: data, wdNames: wdNames)
                    else
                    ...data.days.map((day) {
                      final wd = wdNames[day.date.weekday - 1];
                      final isWeekend =
                          day.date.weekday == 6 || day.date.weekday == 7;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: day.lines.isEmpty
                              ? const Color(0xFFF8FAFC)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 68,
                              child: Text(
                                '${day.date.month}/${day.date.day}($wd)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                  color: day.date.weekday == 7
                                      ? const Color(0xFFDC2626)
                                      : (isWeekend
                                          ? const Color(0xFF2563EB)
                                          : const Color(0xFF1E293B)),
                                ),
                              ),
                            ),
                            Expanded(
                              child: day.lines.isEmpty
                                  ? const Text(
                                      '예정된 일정 없음',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    )
                                  : Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: day.lines.take(6).map((line) {
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 3),
                                          child: Row(
                                            children: [
                                              Text(
                                                '[${line.timeLabel}] ',
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF475569),
                                                ),
                                              ),
                                              if (line.ownerLabel != null &&
                                                  line.ownerLabel!.isNotEmpty)
                                                Container(
                                                  margin: const EdgeInsets.only(right: 5),
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 5,
                                                    vertical: 1,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Color(line.ownerColorValue)
                                                        .withValues(alpha: 0.16),
                                                    borderRadius: BorderRadius.circular(5),
                                                  ),
                                                  child: Text(
                                                    line.ownerLabel!,
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight: FontWeight.w600,
                                                      color: Color(line.ownerColorValue),
                                                    ),
                                                  ),
                                                ),
                                              Expanded(
                                                child: Text(
                                                  '${line.isMustKeep ? '★ ' : ''}${line.title}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: line.isMustKeep
                                                        ? FontWeight.w700
                                                        : FontWeight.w700,
                                                    color:
                                                        const Color(0xFF0F172A),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                    ),
                            ),
                          ],
                        ),
                      );
                    }),

                    if (data.suppliesHighlights.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '🎒 준비물 체크: ${data.suppliesHighlights.take(4).join(' · ')}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    const Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'ShareCal · 무서버 가족 주간 공유 카드',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 공유 액션 버튼 (소형 화면·큰 글씨에서도 오버플로우 방지)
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
                      final txt =
                          data.toPlainTextSummary(headerTitle: cardHeaderTitle);
                      await Clipboard.setData(ClipboardData(text: txt));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('주간 브리핑 텍스트가 클립보드에 복사되었습니다.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('텍스트 복사'),
                  ),
                  FilledButton.icon(
                    onPressed: _sharing
                        ? null
                        : () => _sharePng(context, data, cardHeaderTitle),
                    icon: _sharing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.share_rounded, size: 18),
                    label: Text(
                      _timelineCardMode
                          ? '타임라인 PNG 공유 (카톡·문자)'
                          : 'PNG 카드 공유 (카톡·문자)',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 주간 공유 카드용 7일 세로 시간축(타임라인) 인포그래픽 그리드
class _WeeklyTimelineShareGrid extends StatelessWidget {
  final WeeklySummaryData data;
  final List<String> wdNames;

  const _WeeklyTimelineShareGrid({
    required this.data,
    required this.wdNames,
  });

  @override
  Widget build(BuildContext context) {
    // 1) 실제 시간표/일정이 있는 최소~최대 시간대 자동 압축 (기본 09~20시)
    int minHour = 9;
    int maxHour = 20;
    final legendMap = <String, int>{};

    for (final day in data.days) {
      for (final line in day.lines) {
        if (line.ownerLabel != null && line.ownerLabel!.isNotEmpty) {
          legendMap[line.ownerLabel!] = line.ownerColorValue;
        }
        if (line.startMinutes >= 0) {
          final sh = (line.startMinutes ~/ 60).clamp(0, 23);
          final eh = ((line.endMinutes > line.startMinutes
                      ? line.endMinutes
                      : line.startMinutes + 60) /
                  60.0)
              .ceil()
              .clamp(sh + 1, 24);
          if (sh < minHour) minHour = sh;
          if (eh > maxHour) maxHour = eh;
        }
      }
    }
    final hourCount = (maxHour - minHour).clamp(6, 16);
    const double hourHeight = 28.0;
    const double axisW = 30.0;

    final hasTopItems = data.days.any((d) => d.lines.any((l) => l.startMinutes < 0));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (legendMap.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: legendMap.entries
                .map(
                  (e) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: Color(e.value),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        e.key,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ],
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
        ],

        // 요일 헤더
        Row(
          children: [
            const SizedBox(width: axisW),
            ...List.generate(7, (i) {
              final d = data.days[i].date;
              return Expanded(
                child: Text(
                  '${wdNames[i]} ${d.day}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: i == 6
                        ? const Color(0xFFDC2626)
                        : (i == 5 ? const Color(0xFF2563EB) : const Color(0xFF334155)),
                  ),
                ),
              );
            }),
          ],
        ),
        const SizedBox(height: 4),

        // 최상단 할 일 · 종일
        if (hasTopItems)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: const BoxDecoration(
              color: Color(0xFFFFFBEB),
              border: Border.symmetric(
                horizontal: BorderSide(color: Color(0xFFE2E8F0)),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(
                  width: axisW,
                  child: Text(
                    '할일',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
                ...List.generate(7, (i) {
                  final topLines =
                      data.days[i].lines.where((l) => l.startMinutes < 0).take(2).toList();
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Column(
                        children: topLines
                            .map(
                              (l) => Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 2),
                                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                                decoration: BoxDecoration(
                                  color: Color(l.ownerColorValue).withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  l.kind == 'todo' ? '☑${l.title}' : l.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 8,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1E293B),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),

        // 7열 세로 시간축
        SizedBox(
          height: hourCount * hourHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final colW = ((constraints.maxWidth - axisW) / 7).clamp(20.0, 200.0);
              return Stack(
                children: [
                  for (int idx = 0; idx < hourCount; idx++)
                    Positioned(
                      top: idx * hourHeight,
                      left: 0,
                      right: 0,
                      height: hourHeight,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: axisW,
                            child: Text(
                              (minHour + idx).toString().padLeft(2, '0'),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Container(
                              decoration: const BoxDecoration(
                                border: Border(
                                  top: BorderSide(color: Color(0xFFE2E8F0), width: 0.7),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (int col = 0; col < 7; col++) ...[
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: axisW + col * colW,
                      width: 0.7,
                      child: Container(color: const Color(0xFFE2E8F0)),
                    ),
                    ..._packSummaryLines(
                      data.days[col].lines.where((l) => l.startMinutes >= 0).toList(),
                    ).map((packed) {
                      final line = packed.line;
                      final maxRel = (hourCount * 60 - 15).clamp(0, hourCount * 60);
                      final relStart = (packed.startMin - minHour * 60).clamp(0, maxRel);
                      final remaining = (hourCount * 60 - relStart).clamp(15, hourCount * 60);
                      final minDur = remaining < 35 ? remaining : 35;
                      final rawDur = (packed.endMin - packed.startMin).clamp(minDur, remaining);
                      final c = Color(line.ownerColorValue);
                      final laneW = (colW / packed.laneCount);
                      final tip =
                          '${line.ownerLabel != null ? "[${line.ownerLabel}] " : ""}${line.title}\n${line.timeLabel}';
                      return Positioned(
                        top: (relStart / 60.0) * hourHeight + 1,
                        left: axisW + col * colW + laneW * packed.lane + 1,
                        width: (laneW - 2).clamp(10.0, 200.0),
                        height: ((rawDur / 60.0) * hourHeight - 2).clamp(18.0, hourCount * hourHeight),
                        child: Tooltip(
                          message: tip,
                          waitDuration: const Duration(milliseconds: 220),
                          showDuration: const Duration(seconds: 3),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                            decoration: BoxDecoration(
                              color: c.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(4),
                              border: Border(left: BorderSide(color: c, width: 2)),
                            ),
                            child: Text(
                              line.ownerLabel != null
                                  ? '[${line.ownerLabel}] ${line.title}'
                                  : line.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                                height: 1.15,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  /// 주간 공유 타임라인 카드용 클러스터별 비겹침(좌우 분할) 레인 패킹
  static List<({WeeklySummaryLine line, int startMin, int endMin, int lane, int laneCount})>
      _packSummaryLines(List<WeeklySummaryLine> timedLines) {
    if (timedLines.isEmpty) return const [];
    final items = timedLines.map((l) {
      final s = l.startMinutes.clamp(0, 23 * 60 + 30);
      final e = (l.endMinutes > s ? l.endMinutes : s + 60).clamp(s + 30, 24 * 60);
      return (line: l, s: s, e: e);
    }).toList()
      ..sort((a, b) {
        final c = a.s.compareTo(b.s);
        return c != 0 ? c : b.e.compareTo(a.e);
      });

    final result =
        <({WeeklySummaryLine line, int startMin, int endMin, int lane, int laneCount})>[];
    var cluster = <({WeeklySummaryLine line, int s, int e})>[];
    int maxEnd = -1;

    void flush() {
      if (cluster.isEmpty) return;
      final laneEnds = <int>[];
      final assigned = <({WeeklySummaryLine line, int s, int e, int lane})>[];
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
        assigned.add((line: it.line, s: it.s, e: it.e, lane: lane));
      }
      final count = laneEnds.length.clamp(1, 6);
      for (final a in assigned) {
        result.add((
          line: a.line,
          startMin: a.s,
          endMin: a.e,
          lane: a.lane.clamp(0, count - 1),
          laneCount: count,
        ));
      }
      cluster = [];
      maxEnd = -1;
    }

    for (final it in items) {
      if (cluster.isNotEmpty && it.s >= maxEnd) flush();
      cluster.add(it);
      if (it.e > maxEnd) maxEnd = it.e;
    }
    flush();
    return result;
  }
}
