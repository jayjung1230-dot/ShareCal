import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/models/calendar_models.dart';
import '../calendar/event_editor_dialog.dart';
import '../settings/anniversary_report_card.dart';
import '../share_and_maps/anniversary_share_dialog.dart';

/// 🎂 기념일 전용 탭 (Module 11 확장)
/// - 시작일 기반 N주년 · N일째 + 다음 기념일 D-Day 자동 계산 (음력 포함)
/// - 카드 접기/펼치기(Collapsible)로 평소엔 깔끔하게, 누르면 연도별 식사·장소·선물 기록 확인
class AnniversaryTabView extends ConsumerStatefulWidget {
  const AnniversaryTabView({super.key});

  @override
  ConsumerState<AnniversaryTabView> createState() => _AnniversaryTabViewState();
}

class _AnniversaryTabViewState extends ConsumerState<AnniversaryTabView> {
  AnniversaryKind? _filterKind;
  final Set<String> _expandedIds = <String>{};
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  DateTime _nextOccurrenceDate(CalendarEvent ev, DateTime today) {
    if (ev.isLunar || (ev.rrule != null && ev.rrule!.isNotEmpty)) {
      final expanded = CalendarLayoutEngine.expandRecurringEventsForRange(
        events: [ev],
        rangeStart: today,
        rangeEnd: today.add(const Duration(days: 380)),
      );
      final future = expanded
          .map((e) => e.startDateOnly)
          .where((d) => !d.isBefore(today))
          .toList()
        ..sort();
      if (future.isNotEmpty) return future.first;
    }
    final base = ev.anniversaryOriginDate ?? ev.startDateOnly;
    if (ev.anniversaryKind == AnniversaryKind.birthday ||
        ev.anniversaryKind == AnniversaryKind.wedding) {
      final thisYear = DateTime(today.year, base.month, base.day);
      if (!thisYear.isBefore(today)) return thisYear;
      return DateTime(today.year + 1, base.month, base.day);
    }
    return ev.startDateOnly;
  }

  String _formatDateDot(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  Future<void> _openQuickCreateAnniversaryDialog(BuildContext context) async {
    final l10n = AppL10n.of(context);
    final titleCtrl = TextEditingController();
    final state = ref.read(appStateProvider);
    var kind = AnniversaryKind.birthday;
    var originDate = DateTime.now();
    var isLunar = false;

    try {
      await showAdaptiveModal<void>(
        context: context,
        maxWidth: 440,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.t('새 기념일 추가', 'New Anniversary'),
                          style: AppTypography.sectionTitle,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: l10n.t('기념일 이름 (예: 결혼기념일, 엄마 생신)', 'Anniversary Title'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final k in AnniversaryKind.values)
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text('${k.emoji} ${l10n.t(k.labelKo, k.labelEn)}'),
                          selected: kind == k,
                          onSelected: (_) => setModalState(() => kind = k),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        style: AppButtonStyles.toolbarOutlined,
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: originDate,
                            firstDate: DateTime(1920),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setModalState(() => originDate = DateTime(picked.year, picked.month, picked.day));
                          }
                        },
                        icon: const Icon(Icons.calendar_today_rounded, size: 14),
                        label: Text('${l10n.t('시작 시기', 'Origin')} ${_formatDateDot(originDate)}'),
                      ),
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(l10n.t('음력 반복', 'Lunar')),
                        selected: isLunar,
                        onSelected: (v) => setModalState(() => isLunar = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(l10n.t('취소', 'Cancel')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () {
                          final title = titleCtrl.text.trim();
                          if (title.isEmpty) return;
                          final calId = state.calendars.isNotEmpty
                              ? state.calendars.first.id
                              : 'cal_google_primary';
                          final catId = state.categories.any((c) => c.id == 'cat_family')
                              ? 'cat_family'
                              : (state.categories.isNotEmpty ? state.categories.first.id : 'cat_personal');
                          final ev = CalendarEvent(
                            id: 'anniv_${const Uuid().v4()}',
                            calendarId: calId,
                            categoryId: catId,
                            title: title,
                            isAllDay: true,
                            startAt: originDate,
                            endAt: originDate,
                            rrule: 'FREQ=YEARLY',
                            isLunar: isLunar,
                            lunarLabel: isLunar ? '음력 반복' : null,
                            showDday: true,
                            anniversaryKind: kind,
                            anniversaryOriginDate: originDate,
                            reminderMinutes: const [10080, 1440],
                            updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                          );
                          ref.read(appStateProvider.notifier).saveEvent(ev);
                          Navigator.of(ctx).pop();
                        },
                        child: Text(l10n.t('기념일 저장', 'Save')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      titleCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final query = _searchCtrl.text.trim().toLowerCase();

    final items = <({CalendarEvent ev, DateTime nextDate, int dDay})>[];
    for (final ev in state.events) {
      if (ev.isDeleted) continue;
      if (ev.anniversaryKind == null && ev.giftHistory.isEmpty) continue;
      final kind = ev.anniversaryKind ?? AnniversaryKind.birthday;
      if (_filterKind != null && kind != _filterKind) continue;
      if (query.isNotEmpty) {
        final historyText = ev.giftHistory
            .map((g) => '${g.itemNote} ${g.placeMealNote ?? ''} ${g.memo ?? ''} ${g.year}')
            .join(' ');
        final hay = '${ev.title} ${ev.locationName ?? ''} ${ev.description ?? ''} $historyText'
            .toLowerCase();
        if (!hay.contains(query)) continue;
      }
      final nextDate = _nextOccurrenceDate(ev, today);
      final dDay = nextDate.difference(today).inDays;
      items.add((ev: ev, nextDate: nextDate, dDay: dDay));
    }

    items.sort((a, b) {
      final aPast = a.dDay < 0;
      final bPast = b.dDay < 0;
      if (aPast != bPast) return aPast ? 1 : -1;
      return a.dDay.compareTo(b.dDay);
    });

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
      children: [
        // 1) 상단 헤더 + 새 기념일 버튼
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              l10n.t('기념일', 'Anniversaries'),
              style: AppTypography.pageTitle,
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  style: AppButtonStyles.toolbarOutlined,
                  onPressed: () => _openQuickCreateAnniversaryDialog(context),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(l10n.t('새 기념일', 'New')),
                ),
                FilledButton.icon(
                  style: AppButtonStyles.toolbarFilled,
                  onPressed: items.isEmpty
                      ? null
                      : () => showAnniversaryShareDialog(
                            context,
                            entries: items
                                .map(
                                  (e) => AnniversaryShareEntry(
                                    event: e.ev,
                                    nextDate: e.nextDate,
                                    dDay: e.dDay,
                                  ),
                                )
                                .toList(),
                            referenceToday: today,
                          ),
                  icon: const Icon(Icons.share_rounded, size: 15),
                  label: Text(l10n.t('공유', 'Share')),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 2) 검색 + 카테고리 필터
        TextField(
          controller: _searchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            hintText: l10n.t('기념일, 식당, 선물 검색...', 'Search anniversary, meal, gift...'),
            suffixIcon: _searchCtrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 16),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() {});
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              visualDensity: VisualDensity.compact,
              label: Text('${l10n.t('전체', 'All')} (${items.length})'),
              selected: _filterKind == null,
              onSelected: (_) => setState(() => _filterKind = null),
            ),
            for (final k in AnniversaryKind.values)
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text('${k.emoji} ${l10n.t(k.labelKo, k.labelEn)}'),
                selected: _filterKind == k,
                onSelected: (_) => setState(() => _filterKind = k),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // 3) 빈 상태 안내
        if (items.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: [
                const Icon(Icons.cake_outlined, size: 34, color: AppColors.primary),
                const SizedBox(height: 8),
                Text(
                  l10n.t('등록된 기념일이 없습니다.', 'No anniversaries yet.'),
                  style: AppTypography.sectionTitle,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.t(
                    '우측 상단 [새 기념일]을 눌러 시작 시기와 D-Day, 매년 어디서 무엇을 먹고 선물했는지 차곡차곡 기록해 보세요.',
                    'Tap [New] above to track D-Day, milestones, meals, and gift memories.',
                  ),
                  textAlign: TextAlign.center,
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: AppButtonStyles.toolbarFilled,
                  onPressed: () => _openQuickCreateAnniversaryDialog(context),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(l10n.t('첫 기념일 등록하기', 'Add First Anniversary')),
                ),
              ],
            ),
          )
        else
          for (final item in items) ...[
            _buildAnniversaryCard(
              context: context,
              notifier: notifier,
              ev: item.ev,
              nextDate: item.nextDate,
              dDay: item.dDay,
              today: today,
              isDark: isDark,
              cardBg: cardBg,
              borderColor: borderColor,
              l10n: l10n,
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _buildAnniversaryCard({
    required BuildContext context,
    required AppStateNotifier notifier,
    required CalendarEvent ev,
    required DateTime nextDate,
    required int dDay,
    required DateTime today,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required AppL10n l10n,
  }) {
    final kind = ev.anniversaryKind ?? AnniversaryKind.birthday;
    final isExpanded = _expandedIds.contains(ev.id);
    final origin = ev.anniversaryOriginDate ?? ev.startDateOnly;
    final milestone = AnniversaryMilestoneCalc.formatMilestoneBadgeKo(origin, today);
    final dDayText = dDay == 0 ? 'D-DAY' : (dDay > 0 ? 'D-$dDay' : 'D+${dDay.abs()}');
    final isSoon = dDay >= 0 && dDay <= 14;
    final latestEntry = ev.giftHistory.isNotEmpty ? ev.giftHistory.first : null;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isSoon ? AppColors.coral.withValues(alpha: 0.55) : borderColor,
          width: isSoon ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 접기/펼치기 헤더 영역
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.card),
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedIds.remove(ev.id);
                } else {
                  _expandedIds.add(ev.id);
                }
              });
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isSoon
                                    ? AppColors.coral
                                    : AppColors.primary.withValues(alpha: isDark ? 0.25 : 0.14),
                                borderRadius: BorderRadius.circular(999.0),
                              ),
                              child: Text(
                                dDayText,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isSoon
                                      ? Colors.white
                                      : (isDark ? Colors.white : AppColors.primary),
                                ),
                              ),
                            ),
                            if (milestone != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.amber.withValues(alpha: isDark ? 0.22 : 0.16),
                                  borderRadius: BorderRadius.circular(999.0),
                                ),
                                child: Text(
                                  milestone,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? AppColors.amber : AppColors.amberDark,
                                  ),
                                ),
                              ),
                            if (ev.isLunar)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.sky.withValues(alpha: isDark ? 0.22 : 0.14),
                                  borderRadius: BorderRadius.circular(999.0),
                                ),
                                child: Text(
                                  l10n.t('음력', 'Lunar'),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : AppColors.sky,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Icon(
                        isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${kind.emoji} ${ev.title}',
                    style: AppTypography.sectionTitle,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${l10n.t('다음 기념일', 'Next')} ${_formatDateDot(nextDate)} · ${l10n.t('시작', 'Since')} ${_formatDateDot(origin)}',
                    style: AppTypography.caption,
                  ),
                  if (!isExpanded && latestEntry != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      latestEntry.formatOneLineKo(),
                      style: AppTypography.caption.copyWith(
                        color: isDark ? AppColors.darkOnSurface : AppColors.lightOnSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 펼쳐졌을 때만 세부 추억·선물·식사 타임라인 + 액션 표시 (200ms 부드러운 모션)
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !isExpanded
                ? const SizedBox.shrink()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Divider(height: 1, color: borderColor),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (ev.giftHistory.isEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  l10n.t(
                                    '아직 기록이 없습니다. 아래 [+ 기록 추가]로 어디서 무엇을 먹고 선물했는지 남겨 보세요.',
                                    'No memories yet. Tap [+ Add Record] below to log meal, place & gift.',
                                  ),
                                  style: AppTypography.caption,
                                ),
                              )
                            else
                              for (final g in ev.giftHistory)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '• ${g.formatOneLineKo()}',
                                              style: AppTypography.body.copyWith(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            if (g.memo != null && g.memo!.trim().isNotEmpty)
                                              Padding(
                                                padding: const EdgeInsets.only(left: 10, top: 2),
                                                child: Text(
                                                  g.memo!,
                                                  style: AppTypography.caption,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                        tooltip: l10n.t('기록 삭제', 'Delete'),
                                        onPressed: () => notifier.deleteGiftHistoryEntry(
                                          eventId: ev.id,
                                          entryId: g.id,
                                        ),
                                        icon: const Icon(Icons.close_rounded, size: 15),
                                      ),
                                    ],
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
                                  label: Text(l10n.t('올해 기록 추가', 'Add Record')),
                                  onPressed: () => showAddGiftHistoryDialog(
                                    context,
                                    eventTitle: ev.title,
                                    initialYear: today.year,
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
                                        defaultKind: kind,
                                      );
                                    },
                                  ),
                                ),
                                ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  avatar: const Icon(Icons.shopping_bag_outlined, size: 15),
                                  label: Text(l10n.t('쇼핑에 선물 추가', 'Add Gift to Shop')),
                                  onPressed: () {
                                    if (!ref.read(appStateProvider).enableShoppingList) {
                                      notifier.setEnableShoppingList(true);
                                    }
                                    notifier.addShoppingItem(
                                      title: '${ev.title} 선물',
                                      groupId: 'shop_online',
                                    );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          l10n.t(
                                            '[${ev.title} 선물]을 쇼핑 리스트에 담았습니다.',
                                            'Added [${ev.title} gift] to Shopping list.',
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  avatar: const Icon(Icons.edit_outlined, size: 15),
                                  label: Text(l10n.t('일정 수정', 'Edit')),
                                  onPressed: () => showEventOrTodoEditor(
                                    context,
                                    initialDate: ev.startDateOnly,
                                    existingEvent: ev,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
