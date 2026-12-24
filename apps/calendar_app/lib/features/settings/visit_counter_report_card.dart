import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/shopping_models.dart';
import '../../domain/models/visit_counter_models.dart';
import '../share_and_maps/visit_counter_share_dialog.dart';

/// 자주 가는 공간 주간 · 월간 · 연간 방문 통계 & 가로 바 / 추이 그래프 리포트 카드
class VisitCounterReportCard extends ConsumerStatefulWidget {
  const VisitCounterReportCard({super.key});

  @override
  ConsumerState<VisitCounterReportCard> createState() =>
      _VisitCounterReportCardState();
}

class _VisitCounterReportCardState
    extends ConsumerState<VisitCounterReportCard> {
  VisitStatsPeriod _period = VisitStatsPeriod.month;
  bool _showTrendGraph = false; // false = 가로 바 그래프, true = 기간 추이 세로 막대 그래프

  Future<void> _openEditPlaceDialog(
    BuildContext context,
    AppStateNotifier notifier,
    VisitPlaceCounter place,
  ) async {
    final nameCtrl = TextEditingController(text: place.name);
    final emojiCtrl = TextEditingController(text: place.emoji);
    final unitCtrl = TextEditingController(
      text: place.estimatedUnitWon > 0 ? '${place.estimatedUnitWon}' : '',
    );
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${place.emoji} ${place.name} 설정', style: const TextStyle(fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '공간 이름'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: emojiCtrl,
                decoration: const InputDecoration(labelText: '아이콘 이모지'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: unitCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '1회 평균 예상 금액 (원 · 0이면 횟수만)',
                  suffixText: '원',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                notifier.deleteVisitPlaceCounter(place.id);
                Navigator.of(ctx).pop();
              },
              style: TextButton.styleFrom(foregroundColor: AppColors.coral),
              child: const Text('삭제'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () {
                final unit = int.tryParse(unitCtrl.text.replaceAll(',', '').trim()) ?? 0;
                notifier.updateVisitPlaceCounter(
                  id: place.id,
                  name: nameCtrl.text.trim(),
                  emoji: emojiCtrl.text.trim(),
                  estimatedUnitWon: unit,
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('저장'),
            ),
          ],
        ),
      );
    } finally {
      nameCtrl.dispose();
      emojiCtrl.dispose();
      unitCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(appStateProvider);
    if (!state.enableVisitCounter) return const SizedBox.shrink();
    final notifier = ref.read(appStateProvider.notifier);

    final report = VisitCounterStatsEngine.compute(
      counters: state.visibleVisitCounters,
      period: _period,
      referenceDate: DateTime.now(),
    );

    final maxPlaceCount = report.placeStats.fold<int>(
      1,
      (m, s) => s.count > m ? s.count : m,
    );
    final maxBucketCount = report.trendBuckets.fold<int>(
      1,
      (m, b) => b.count > m ? b.count : m,
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l10n.t('방문 횟수 · 추정 소비 통계', 'Visit Counter & Est. Spending'),
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        height: 36,
                        child: SegmentedButton<VisitStatsPeriod>(
                          showSelectedIcon: false,
                          style: AppButtonStyles.toolbarSegmented,
                          segments: const [
                            ButtonSegment(value: VisitStatsPeriod.week, label: Text('주간')),
                            ButtonSegment(value: VisitStatsPeriod.month, label: Text('월간')),
                            ButtonSegment(value: VisitStatsPeriod.year, label: Text('연간')),
                          ],
                          selected: {_period},
                          onSelectionChanged: (s) => setState(() => _period = s.first),
                        ),
                      ),
                      OutlinedButton.icon(
                        style: AppButtonStyles.toolbarOutlined.copyWith(
                          backgroundColor: _showTrendGraph
                              ? WidgetStatePropertyAll(AppColors.primarySoft)
                              : null,
                        ),
                        onPressed: () => setState(() => _showTrendGraph = !_showTrendGraph),
                        icon: Icon(
                          _showTrendGraph
                              ? Icons.bar_chart_rounded
                              : Icons.align_horizontal_left_rounded,
                          size: 16,
                        ),
                        label: Text(_showTrendGraph ? '추이 그래프' : '가로 바'),
                      ),
                      FilledButton.icon(
                        style: AppButtonStyles.toolbarFilled,
                        onPressed: () => showVisitCounterShareDialog(
                          context,
                          counters: state.visibleVisitCounters,
                          initialPeriod: _period,
                        ),
                        icon: const Icon(Icons.share_rounded, size: 15),
                        label: Text(l10n.t('공유', 'Share')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 기간 요약 배너
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primarySoft.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${report.periodLabel} · 총 ${report.totalVisits}회 방문',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                  if (report.totalEstimatedWon > 0)
                    Text(
                      '추정 약 ${formatWonSimple(report.totalEstimatedWon)}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 그래프 모드 A: 기간 추이 세로 막대 그래프 (주: 월~일 / 월: 1~5주 / 연: 1~12월)
            if (_showTrendGraph) ...[
              SizedBox(
                height: 150,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: report.trendBuckets.map((bucket) {
                    final ratio = maxBucketCount == 0 ? 0.0 : bucket.count / maxBucketCount;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (bucket.count > 0)
                              Text(
                                '${bucket.count}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                            const SizedBox(height: 3),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              height: (ratio * 96).clamp(bucket.count > 0 ? 8.0 : 3.0, 96.0),
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: bucket.count > 0
                                    ? AppColors.primary
                                    : Theme.of(context).dividerColor,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              bucket.label,
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),
            ],

            // 그래프 모드 B (기본 · 추이 그래프 하단 요약 겸용): 항목별 가로 바 그래프
            ...report.placeStats.map((stat) {
              final accent = Color(stat.place.colorValue);
              final ratio = maxPlaceCount == 0 ? 0.0 : stat.count / maxPlaceCount;
              final diff = stat.diffFromPrev;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${stat.place.emoji} ${stat.place.name}'
                            '${stat.place.estimatedUnitWon > 0 ? ' (평균 ${formatWonSimple(stat.place.estimatedUnitWon)})' : ''}',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          '${stat.count}회'
                          '${stat.estimatedWon > 0 ? ' · 약 ${formatWonSimple(stat.estimatedWon)}' : ''}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                        if (diff != 0)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Text(
                              diff > 0 ? '▲$diff' : '▼${-diff}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: diff > 0 ? AppColors.coral : AppColors.emerald,
                              ),
                            ),
                          ),
                        IconButton(
                          tooltip: '편집',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          padding: EdgeInsets.zero,
                          onPressed: () =>
                              _openEditPlaceDialog(context, notifier, stat.place),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio.clamp(0.0, 1.0),
                        minHeight: 7,
                        color: accent,
                        backgroundColor: accent.withValues(alpha: 0.14),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
