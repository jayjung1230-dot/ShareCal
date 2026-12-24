import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/models/shift_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

/// 🩺 월별 근무표 1장 카드 (2.5x PNG 이미지 + 카톡/문자 텍스트) 공유 모달
Future<void> showShiftShareCardDialog(
  BuildContext context, {
  required int year,
  required int month,
  required List<ShiftAssignment> assignments,
  required List<ShiftTypePreset> presets,
  required ShiftMonthlySummary summary,
}) {
  return showAdaptiveModal<void>(
    context: context,
    maxWidth: 580,
    builder: (_) => _ShiftShareCardSheet(
      year: year,
      month: month,
      assignments: assignments,
      presets: presets,
      summary: summary,
    ),
  );
}

class _ShiftShareCardSheet extends StatefulWidget {
  final int year;
  final int month;
  final List<ShiftAssignment> assignments;
  final List<ShiftTypePreset> presets;
  final ShiftMonthlySummary summary;

  const _ShiftShareCardSheet({
    required this.year,
    required this.month,
    required this.assignments,
    required this.presets,
    required this.summary,
  });

  @override
  State<_ShiftShareCardSheet> createState() => _ShiftShareCardSheetState();
}

class _ShiftShareCardSheetState extends State<_ShiftShareCardSheet> {
  final _cardKey = GlobalKey();
  bool _includeHoursSummary = true;
  bool _sharing = false;

  String _formatHm(int minutes) {
    final m = minutes.clamp(0, 1439);
    final hh = (m ~/ 60).toString().padLeft(2, '0');
    final mm = (m % 60).toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Future<void> _sharePng(BuildContext context) async {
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
      final plainText = ShiftLaborEngine.buildPlainTextShareSummary(
        year: widget.year,
        month: widget.month,
        assignments: widget.assignments,
        summary: widget.summary,
        includeHoursSummary: _includeHoursSummary,
      );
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
                l10n.t('근무표 텍스트가 클립보드에 복사되었습니다.', 'Shift schedule copied.'),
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
    final assignmentMap = {for (final a in widget.assignments) a.dateKey: a};
    final daysInMonth = DateUtils.getDaysInMonth(widget.year, widget.month);
    final firstWeekday = DateTime(widget.year, widget.month, 1).weekday % 7;
    final totalCells = ((firstWeekday + daysInMonth + 6) ~/ 7) * 7;
    const weekdayLabels = ['일', '월', '화', '수', '목', '금', '토'];

    // 이번 달에 실제 사용된 근무 도장 범례 수집 (없으면 기본 프리셋 표시)
    final prefix =
        '${widget.year.toString().padLeft(4, '0')}-${widget.month.toString().padLeft(2, '0')}-';
    final usedMap = <String, ({String code, String label, int start, int end, int color, bool isOff})>{};
    for (final a in widget.assignments) {
      if (a.isDeleted || !a.dateKey.startsWith(prefix)) continue;
      usedMap.putIfAbsent(
        a.code,
        () => (
          code: a.code,
          label: a.label,
          start: a.startMinutes,
          end: a.endMinutes,
          color: a.colorValue,
          isOff: a.isOff,
        ),
      );
    }
    if (usedMap.isEmpty) {
      for (final p in widget.presets.take(5)) {
        usedMap[p.code] = (
          code: p.code,
          label: p.label,
          start: p.startMinutes,
          end: p.endMinutes,
          color: p.colorValue,
          isOff: p.isOff,
        );
      }
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.share_rounded, color: AppColors.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('월별 근무표 공유 카드', 'Monthly Shift Share Card'),
                    style: AppTypography.sectionTitle,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(l10n.t('근무시간 요약 포함', 'Include Hours Summary')),
                  selected: _includeHoursSummary,
                  onSelected: (v) => setState(() => _includeHoursSummary = v),
                ),
                Text(
                  l10n.t('※ 급여·예상 수당은 자동 숨김', '※ Salary & pay hidden'),
                  style: AppTypography.caption,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 2.5x PNG 캡처 대상 카드 (항상 깔끔한 라이트 인포그래픽 카드)
            RepaintBoundary(
              key: _cardKey,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.lightBorder, width: 1.2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${widget.year}년 ${widget.month}월 근무표',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.lightOnSurface,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '근무 ${widget.summary.workDays}일 · OFF ${widget.summary.offDays}일',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (int w = 0; w < 7; w++)
                          Expanded(
                            child: Center(
                              child: Text(
                                weekdayLabels[w],
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: w == 0
                                      ? AppColors.coral
                                      : (w == 6 ? AppColors.sky : const Color(0xFF475569)),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: totalCells,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        mainAxisSpacing: 4,
                        crossAxisSpacing: 4,
                        childAspectRatio: 0.92,
                      ),
                      itemBuilder: (context, idx) {
                        final dayNum = idx - firstWeekday + 1;
                        if (dayNum < 1 || dayNum > daysInMonth) {
                          return const SizedBox.shrink();
                        }
                        final date = DateTime(widget.year, widget.month, dayNum);
                        final key = ShiftLaborEngine.formatDateKey(date);
                        final shift = assignmentMap[key];
                        final isHoliday = date.weekday == DateTime.sunday ||
                            CalendarLayoutEngine.getKoreanHoliday(date) != null;
                        final isSat = date.weekday == DateTime.saturday;
                        final accent = shift != null ? Color(shift.colorValue) : null;

                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                          decoration: BoxDecoration(
                            color: shift != null
                                ? accent!.withValues(alpha: 0.14)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: shift != null
                                  ? accent!.withValues(alpha: 0.45)
                                  : AppColors.lightBorder,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '$dayNum',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: isHoliday
                                      ? AppColors.coral
                                      : (isSat ? AppColors.sky : AppColors.lightOnSurface),
                                ),
                              ),
                              if (shift != null)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: accent,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      shift.code,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                const SizedBox(height: 14),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    // 범례
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final item in usedMap.values)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: Color(item.color),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                item.isOff
                                    ? '${item.code} ${item.label}'
                                    : '${item.code} ${_formatHm(item.start)}~${_formatHm(item.end)}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF334155),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    if (_includeHoursSummary && widget.summary.workDays > 0) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.lightBorder),
                        ),
                        child: Text(
                          '총 실근무 ${ShiftLaborEngine.formatMinutesHm(widget.summary.totalNetMinutes)}'
                          ' · 주간 ${ShiftLaborEngine.formatMinutesHm(widget.summary.regularDayMinutes)}'
                          '${widget.summary.nightMinutes > 0 ? ' · 심야 ${ShiftLaborEngine.formatMinutesHm(widget.summary.nightMinutes)}' : ''}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    const Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'ShareCal 근무표 공유 카드',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton.icon(
                  style: AppButtonStyles.toolbarOutlined,
                  onPressed: () async {
                    final text = ShiftLaborEngine.buildPlainTextShareSummary(
                      year: widget.year,
                      month: widget.month,
                      assignments: widget.assignments,
                      summary: widget.summary,
                      includeHoursSummary: _includeHoursSummary,
                    );
                    await Clipboard.setData(ClipboardData(text: text));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            l10n.t('근무표 텍스트가 복사되었습니다.', 'Shift text copied.'),
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: Text(l10n.t('텍스트 복사', 'Copy Text')),
                ),
                FilledButton.icon(
                  style: AppButtonStyles.toolbarFilled,
                  onPressed: _sharing ? null : () => _sharePng(context),
                  icon: _sharing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.share_rounded, size: 15),
                  label: Text(l10n.t('이미지 카드 공유', 'Share Image')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
