import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/models/calendar_models.dart';

/// 공용 선물 · 축의금 · 부의금 한 줄 기록 입력 다이얼로그
Future<void> showAddGiftHistoryDialog(
  BuildContext context, {
  required String eventTitle,
  int? initialYear,
  required void Function({
    required int year,
    required GiftDirection direction,
    int? amountWon,
    required String itemNote,
    String? placeMealNote,
    String? memo,
  }) onSave,
}) async {
  final l10n = AppL10n.of(context);
  final nowYear = initialYear ?? DateTime.now().year;
  final yearCtrl = TextEditingController(text: '$nowYear');
  final amountCtrl = TextEditingController();
  final itemCtrl = TextEditingController();
  final placeCtrl = TextEditingController();
  final memoCtrl = TextEditingController();
  var direction = GiftDirection.sent;

  try {
    await showAdaptiveModal<void>(
      context: context,
      maxWidth: 440,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          void addAmount(int delta) {
            final cur = int.tryParse(amountCtrl.text.replaceAll(',', '').trim()) ?? 0;
            final next = (cur + delta).clamp(0, 99999999);
            amountCtrl.text = '$next';
            setModalState(() {});
          }

          return SafeArea(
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
                          l10n.t('선물 · 경조사 기록 추가', 'Add Gift / Occasion Record'),
                          style: AppTypography.sectionTitle,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  Text(
                    eventTitle,
                    style: AppTypography.caption.copyWith(color: AppColors.primary),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      SizedBox(
                        width: 100,
                        child: TextField(
                          controller: yearCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: l10n.t('연도', 'Year'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SegmentedButton<GiftDirection>(
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(
                              value: GiftDirection.sent,
                              label: Text(l10n.t('보냄 (지출)', 'Sent')),
                            ),
                            ButtonSegment(
                              value: GiftDirection.received,
                              label: Text(l10n.t('받음 (수령)', 'Received')),
                            ),
                          ],
                          selected: {direction},
                          onSelectionChanged: (s) =>
                              setModalState(() => direction = s.first),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l10n.t('금액 (원 · 선택)', 'Amount (KRW · Optional)'),
                      hintText: '예: 100000',
                      suffixText: '원',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in const [
                        ('+5만', 50000),
                        ('+10만', 100000),
                        ('+20만', 200000),
                      ])
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(preset.$1),
                          onPressed: () => addAmount(preset.$2),
                        ),
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(l10n.t('지우기', 'Clear')),
                        onPressed: () {
                          amountCtrl.clear();
                          setModalState(() {});
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: itemCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: l10n.t('선물 · 품목 (예: 꽃다발, 축의금, 홍삼)', 'Gift / Item'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: placeCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.t('식사 · 장소 (예: 성수동 스테이크 · 선택)', 'Meal / Place (Optional)'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: memoCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.t('한 줄 메모 (선택)', 'Memo (Optional)'),
                    ),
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
                          final y = int.tryParse(yearCtrl.text.trim()) ?? nowYear;
                          final amt = int.tryParse(
                            amountCtrl.text.replaceAll(',', '').trim(),
                          );
                          final note = itemCtrl.text.trim();
                          final place = placeCtrl.text.trim();
                          if (note.isEmpty && place.isEmpty && (amt == null || amt <= 0)) return;
                          onSave(
                            year: y.clamp(1900, 2100),
                            direction: direction,
                            amountWon: amt,
                            itemNote: note.isEmpty
                                ? (place.isNotEmpty
                                    ? '기념 식사·방문'
                                    : (direction == GiftDirection.sent ? '축의·선물' : '수령'))
                                : note,
                            placeMealNote: place.isEmpty ? null : place,
                            memo: memoCtrl.text.trim(),
                          );
                          Navigator.of(ctx).pop();
                        },
                        child: Text(l10n.t('기록 저장', 'Save')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  } finally {
    yearCtrl.dispose();
    amountCtrl.dispose();
    itemCtrl.dispose();
    placeCtrl.dispose();
    memoCtrl.dispose();
  }
}

/// 더보기 탭: 🎂 다가오는 기념일 TOP 3 + 경조사 보냄/받음 장부 카드
class AnniversaryReportCard extends ConsumerWidget {
  const AnniversaryReportCard({super.key});

  List<AnniversaryLedgerRow> _collectRows(List<CalendarEvent> events) {
    final rows = <AnniversaryLedgerRow>[];
    for (final ev in events) {
      if (ev.isDeleted) continue;
      if (ev.giftHistory.isEmpty) continue;
      final kind = ev.anniversaryKind ?? AnniversaryKind.birthday;
      for (final g in ev.giftHistory) {
        rows.add(
          AnniversaryLedgerRow(
            eventId: ev.id,
            eventTitle: ev.title,
            kind: kind,
            isLunar: ev.isLunar,
            eventDate: ev.startDateOnly,
            entry: g,
          ),
        );
      }
    }
    rows.sort((a, b) {
      final y = b.entry.year.compareTo(a.entry.year);
      return y != 0 ? y : b.entry.updatedAtMs.compareTo(a.entry.updatedAtMs);
    });
    return rows;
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
    final base = ev.startDateOnly;
    if (ev.anniversaryKind == AnniversaryKind.birthday) {
      final thisYear = DateTime(today.year, base.month, base.day);
      if (!thisYear.isBefore(today)) return thisYear;
      return DateTime(today.year + 1, base.month, base.day);
    }
    return base;
  }

  Future<void> _openFullLedgerModal(BuildContext context, WidgetRef ref) async {
    final l10n = AppL10n.of(context);
    final searchCtrl = TextEditingController();
    AnniversaryKind? filterKind;
    try {
      await showAdaptiveModal<void>(
        context: context,
        maxWidth: 540,
        builder: (ctx) => Consumer(
          builder: (ctx, modalRef, _) {
            final state = modalRef.watch(appStateProvider);
            final notifier = modalRef.read(appStateProvider.notifier);
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            final allRows = _collectRows(state.events);

            return StatefulBuilder(
              builder: (ctx, setModalState) {
                final q = searchCtrl.text.trim().toLowerCase();
                final filtered = allRows.where((r) {
                  if (filterKind != null && r.kind != filterKind) return false;
                  if (q.isEmpty) return true;
                  final hay =
                      '${r.eventTitle} ${r.entry.itemNote} ${r.entry.placeMealNote ?? ''} ${r.entry.memo ?? ''} ${r.entry.year}'
                          .toLowerCase();
                  return hay.contains(q);
                }).toList();
                final totals = AnniversaryLedgerStats.computeTotals(filtered);

                return SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.t('기념일 · 경조사 장부', 'Anniversary & Gift Ledger'),
                                style: AppTypography.sectionTitle,
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              icon: const Icon(Icons.close_rounded, size: 20),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: searchCtrl,
                          onChanged: (_) => setModalState(() {}),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search_rounded, size: 19),
                            hintText: l10n.t('이름 · 선물 · 축의금 검색…', 'Search person, gift, year…'),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(l10n.t('전체', 'All')),
                                  selected: filterKind == null,
                                  onSelected: (_) => setModalState(() => filterKind = null),
                                ),
                              ),
                              for (final k in AnniversaryKind.values)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text('${k.emoji} ${l10n.t(k.labelKo, k.labelEn)}'),
                                    selected: filterKind == k,
                                    onSelected: (_) => setModalState(() => filterKind = k),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.darkPrimarySoft.withValues(alpha: 0.4)
                                : AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Wrap(
                            spacing: 14,
                            runSpacing: 6,
                            children: [
                              Text(
                                '${l10n.t('보냄 합계', 'Sent')}: ${formatGiftWonKo(totals.sentTotalWon)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppColors.darkPrimaryLight : AppColors.primary,
                                ),
                              ),
                              Text(
                                '${l10n.t('받음 합계', 'Received')}: ${formatGiftWonKo(totals.receivedTotalWon)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? const Color(0xFF6EE7B7) : AppColors.emerald,
                                ),
                              ),
                              Text(
                                '${totals.entryCount}${l10n.t('건', ' records')}',
                                style: AppTypography.caption.copyWith(
                                  color: Theme.of(ctx).hintColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 340),
                          child: filtered.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 28),
                                  child: Center(
                                    child: Text(
                                      l10n.t(
                                        '일정에서 [기념일·경조사]를 켜고 기록을 남겨 보세요.',
                                        'Enable [Anniversary] on any event to track gifts.',
                                      ),
                                      style: AppTypography.caption.copyWith(
                                        color: Theme.of(ctx).hintColor,
                                      ),
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) => const Divider(height: 1),
                                  itemBuilder: (ctx, i) {
                                    final row = filtered[i];
                                    return ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: CircleAvatar(
                                        radius: 16,
                                        backgroundColor: (row.entry.direction == GiftDirection.sent
                                                ? AppColors.primary
                                                : AppColors.emerald)
                                            .withValues(alpha: 0.14),
                                        child: Text(row.kind.emoji, style: const TextStyle(fontSize: 14)),
                                      ),
                                      title: Text(
                                        row.eventTitle,
                                        style: AppTypography.cardTitle,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        row.entry.formatOneLineKo() +
                                            ((row.entry.memo ?? '').isNotEmpty
                                                ? ' (${row.entry.memo})'
                                                : ''),
                                        style: AppTypography.caption,
                                      ),
                                      trailing: IconButton(
                                        tooltip: l10n.t('기록 삭제', 'Delete record'),
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                          color: AppColors.coral,
                                        ),
                                        onPressed: () => notifier.deleteGiftHistoryEntry(
                                          eventId: row.eventId,
                                          entryId: row.entry.id,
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
              },
            );
          },
        ),
      );
    } finally {
      searchCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = AppL10n.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final anniversaryEvents = state.events
        .where((e) => !e.isDeleted && (e.anniversaryKind != null || e.giftHistory.isNotEmpty))
        .toList();
    final rows = _collectRows(state.events);
    final totals = AnniversaryLedgerStats.computeTotals(rows);

    final upcoming = anniversaryEvents.map((ev) {
      final nextDate = _nextOccurrenceDate(ev, today);
      final diff = nextDate.difference(today).inDays;
      return (ev: ev, nextDate: nextDate, diff: diff);
    }).toList()
      ..sort((a, b) {
        final aFuture = a.diff >= 0;
        final bFuture = b.diff >= 0;
        if (aFuture != bFuture) return aFuture ? -1 : 1;
        return a.diff.abs().compareTo(b.diff.abs());
      });

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.t('기념일 · 경조사 장부', 'Anniversaries & Gift Ledger'),
                    style: AppTypography.sectionTitle,
                  ),
                ),
                OutlinedButton.icon(
                  style: AppButtonStyles.toolbarOutlined,
                  onPressed: () => _openFullLedgerModal(context, ref),
                  icon: const Icon(Icons.menu_book_rounded, size: 15),
                  label: Text(l10n.t('전체 장부', 'Ledger')),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (anniversaryEvents.isEmpty)
              Text(
                l10n.t(
                  '일정에서 [기념일·경조사]를 켜면 생신·경조사 기록이 연도별로 쌓입니다.',
                  'Enable [Anniversary] on any event to keep yearly gift & occasion notes.',
                ),
                style: AppTypography.caption.copyWith(color: Theme.of(context).hintColor),
              )
            else ...[
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  Text(
                    '${l10n.t('보냄', 'Sent')} ${formatGiftWonKo(totals.sentTotalWon)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.darkPrimaryLight : AppColors.primary,
                    ),
                  ),
                  Text(
                    '${l10n.t('받음', 'Received')} ${formatGiftWonKo(totals.receivedTotalWon)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? const Color(0xFF6EE7B7) : AppColors.emerald,
                    ),
                  ),
                  Text(
                    '· ${rows.length}${l10n.t('건 기록', ' records')}',
                    style: AppTypography.caption.copyWith(color: Theme.of(context).hintColor),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...upcoming.take(3).map((item) {
                final kind = item.ev.anniversaryKind ?? AnniversaryKind.birthday;
                final latestGift = item.ev.giftHistory.isNotEmpty
                    ? item.ev.giftHistory.first.formatOneLineKo()
                    : l10n.t('아직 선물 기록 없음', 'No gift record yet');
                final dLabel = item.diff == 0
                    ? 'D-Day'
                    : (item.diff > 0 ? 'D-${item.diff}' : 'D+${-item.diff}');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Text(kind.emoji, style: const TextStyle(fontSize: 16)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item.ev.title}${item.ev.isLunar ? ' (음력)' : ''}',
                                style: AppTypography.cardTitle,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                latestGift,
                                style: AppTypography.caption.copyWith(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.coral.withValues(alpha: isDark ? 0.24 : 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            dLabel,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.coral,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
