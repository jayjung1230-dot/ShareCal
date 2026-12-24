import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/shopping_models.dart';
import '../../domain/models/visit_counter_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

/// 방문 횟수 · 추정 소비 요약 1장 카드 (2.5x PNG 이미지 + 텍스트 복사) 공유 모달
Future<void> showVisitCounterShareDialog(
  BuildContext context, {
  required List<VisitPlaceCounter> counters,
  VisitStatsPeriod initialPeriod = VisitStatsPeriod.month,
  DateTime? referenceDate,
}) {
  return showAdaptiveModal<void>(
    context: context,
    maxWidth: 520,
    builder: (_) => _VisitCounterShareSheet(
      counters: counters,
      initialPeriod: initialPeriod,
      referenceDate: referenceDate ?? DateTime.now(),
    ),
  );
}

class _VisitCounterShareSheet extends StatefulWidget {
  final List<VisitPlaceCounter> counters;
  final VisitStatsPeriod initialPeriod;
  final DateTime referenceDate;

  const _VisitCounterShareSheet({
    required this.counters,
    required this.initialPeriod,
    required this.referenceDate,
  });

  @override
  State<_VisitCounterShareSheet> createState() => _VisitCounterShareSheetState();
}

class _VisitCounterShareSheetState extends State<_VisitCounterShareSheet> {
  final _cardKey = GlobalKey();
  late VisitStatsPeriod _period;
  bool _includeEstimatedWon = false;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _period = widget.initialPeriod;
  }

  VisitPeriodReport get _report => VisitCounterStatsEngine.compute(
        counters: widget.counters,
        period: _period,
        referenceDate: widget.referenceDate,
      );

  String _buildPlainText(VisitPeriodReport report) {
    return VisitCounterStatsEngine.buildPlainTextShareSummary(
      report: report,
      includeEstimatedWon: _includeEstimatedWon,
      formatWon: formatWonSimple,
    );
  }

  Future<void> _copyText(BuildContext context, VisitPeriodReport report) async {
    final l10n = AppL10n.of(context);
    await Clipboard.setData(ClipboardData(text: _buildPlainText(report)));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.t('방문 횟수 요약이 복사되었습니다.', 'Visit summary copied.')),
        ),
      );
    }
  }

  Future<void> _sharePng(BuildContext context, VisitPeriodReport report) async {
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
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        pngBytes = byteData?.buffer.asUint8List();
      }
      final plainText = _buildPlainText(report);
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
                l10n.t(
                  '공유 시트를 열 수 없어 텍스트를 클립보드에 복사했습니다.',
                  'Copied summary text to clipboard.',
                ),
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
    final report = _report;
    final visited = report.placeStats.where((s) => s.count > 0).toList();
    final maxCount = visited.fold<int>(1, (m, s) => s.count > m ? s.count : m);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.share_rounded, size: 19, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('방문 횟수 공유', 'Share Visit Summary'),
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 기간 전환 + 추정 금액 포함 토글
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  height: 36,
                  child: SegmentedButton<VisitStatsPeriod>(
                    showSelectedIcon: false,
                    style: AppButtonStyles.toolbarSegmented,
                    segments: [
                      ButtonSegment(
                        value: VisitStatsPeriod.week,
                        label: Text(l10n.t('주간', 'Week')),
                      ),
                      ButtonSegment(
                        value: VisitStatsPeriod.month,
                        label: Text(l10n.t('월간', 'Month')),
                      ),
                      ButtonSegment(
                        value: VisitStatsPeriod.year,
                        label: Text(l10n.t('연간', 'Year')),
                      ),
                    ],
                    selected: {_period},
                    onSelectionChanged: (s) => setState(() => _period = s.first),
                  ),
                ),
                OutlinedButton.icon(
                  style: AppButtonStyles.toolbarOutlined.copyWith(
                    backgroundColor: _includeEstimatedWon
                        ? WidgetStatePropertyAll(AppColors.primarySoft)
                        : null,
                  ),
                  onPressed: () =>
                      setState(() => _includeEstimatedWon = !_includeEstimatedWon),
                  icon: Icon(
                    _includeEstimatedWon
                        ? Icons.check_circle_outline_rounded
                        : Icons.payments_outlined,
                    size: 16,
                  ),
                  label: Text(l10n.t('추정 금액 포함', 'Include Est. Spend')),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 2.5x PNG 캡처용 에디토리얼 카드 미리보기
            RepaintBoundary(
              key: _cardKey,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.lightBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.lightBorder, width: 1.2),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      color: AppColors.primary,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.t('방문 기록', 'Visit Summary'),
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  report.periodLabel,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '총 ${report.totalVisits}회',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (_includeEstimatedWon && report.totalEstimatedWon > 0)
                                Text(
                                  '약 ${formatWonSimple(report.totalEstimatedWon)}',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (visited.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: Text(
                                  l10n.t(
                                    '이 기간에 기록된 방문 횟수가 없습니다.',
                                    'No visits recorded for this period.',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF6B726E),
                                  ),
                                ),
                              ),
                            )
                          else
                            ...visited.map((stat) {
                              final accent = Color(stat.place.colorValue);
                              final ratio = (stat.count / maxCount).clamp(0.0, 1.0);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${stat.place.emoji} ${stat.place.name}',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.lightOnSurface,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Text(
                                          '${stat.count}회'
                                          '${_includeEstimatedWon && stat.estimatedWon > 0 ? ' · 약 ${formatWonSimple(stat.estimatedWon)}' : ''}',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: LinearProgressIndicator(
                                        value: ratio,
                                        minHeight: 7,
                                        color: accent,
                                        backgroundColor: accent.withValues(alpha: 0.14),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          const SizedBox(height: 4),
                          const Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'ShareCal',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF6B726E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 하단 공유 액션 버튼
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _copyText(context, report),
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: Text(l10n.t('텍스트 복사', 'Copy Text')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _sharing ? null : () => _sharePng(context, report),
                    icon: _sharing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.share_rounded, size: 17),
                    label: Text(l10n.t('카드로 공유', 'Share Card')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
