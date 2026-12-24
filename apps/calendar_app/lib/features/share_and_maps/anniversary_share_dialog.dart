import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/calendar_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

/// 기념일 공유 항목 요약 DTO (경조사 금액·선물 장부는 프라이버시 보호를 위해 자동 제외)
class AnniversaryShareEntry {
  final CalendarEvent event;
  final DateTime nextDate;
  final int dDay;

  const AnniversaryShareEntry({
    required this.event,
    required this.nextDate,
    required this.dDay,
  });
}

/// 기념일 목록 1장 에디토리얼 카드 (2.5x PNG 이미지 + 텍스트 복사) 공유 모달
Future<void> showAnniversaryShareDialog(
  BuildContext context, {
  required List<AnniversaryShareEntry> entries,
  required DateTime referenceToday,
}) {
  return showAdaptiveModal<void>(
    context: context,
    maxWidth: 520,
    builder: (_) => _AnniversaryShareSheet(
      entries: entries,
      referenceToday: referenceToday,
    ),
  );
}

class _AnniversaryShareSheet extends StatefulWidget {
  final List<AnniversaryShareEntry> entries;
  final DateTime referenceToday;

  const _AnniversaryShareSheet({
    required this.entries,
    required this.referenceToday,
  });

  @override
  State<_AnniversaryShareSheet> createState() => _AnniversaryShareSheetState();
}

class _AnniversaryShareSheetState extends State<_AnniversaryShareSheet> {
  final _cardKey = GlobalKey();
  bool _upcomingOnly = true;
  bool _sharing = false;

  List<AnniversaryShareEntry> get _filteredEntries {
    if (!_upcomingOnly) return widget.entries;
    final upcoming = widget.entries.where((e) => e.dDay >= 0 && e.dDay <= 90).toList();
    return upcoming.isNotEmpty ? upcoming : widget.entries.where((e) => e.dDay >= 0).toList();
  }

  String _dDayText(int dDay) {
    if (dDay == 0) return 'D-Day';
    if (dDay > 0) return 'D-$dDay';
    return 'D+${-dDay}';
  }

  String _milestoneSummary(CalendarEvent ev) {
    final origin = ev.anniversaryOriginDate;
    if (origin == null) return '';
    final years = widget.referenceToday.year - origin.year;
    final days = widget.referenceToday.difference(DateTime(origin.year, origin.month, origin.day)).inDays + 1;
    final parts = <String>[];
    if (years > 0) parts.add('$years주년');
    if (days > 0) parts.add('$days일째');
    return parts.join(' · ');
  }

  String _buildPlainText(List<AnniversaryShareEntry> list) {
    final buf = StringBuffer();
    buf.writeln(_upcomingOnly ? '[다가오는 기념일]' : '[우리의 기념일 목록]');
    if (list.isEmpty) {
      buf.writeln('• 등록된 기념일이 없습니다.');
    } else {
      for (final item in list) {
        final ev = item.event;
        final kind = ev.anniversaryKind ?? AnniversaryKind.birthday;
        final dateStr = DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(item.nextDate);
        final lunarTag = ev.isLunar ? ' [음력]' : '';
        final milestone = _milestoneSummary(ev);
        final mPart = milestone.isNotEmpty ? ' ($milestone)' : '';
        buf.writeln('• [${_dDayText(item.dDay)}] ${kind.emoji} ${ev.title}$mPart — $dateStr$lunarTag');
      }
    }
    buf.write('— ShareCal');
    return buf.toString();
  }

  Future<void> _copyText(BuildContext context, List<AnniversaryShareEntry> list) async {
    final l10n = AppL10n.of(context);
    await Clipboard.setData(ClipboardData(text: _buildPlainText(list)));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.t('기념일 목록이 복사되었습니다.', 'Anniversaries copied.')),
        ),
      );
    }
  }

  Future<void> _sharePng(BuildContext context, List<AnniversaryShareEntry> list) async {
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
      final plainText = _buildPlainText(list);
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
                  'Copied anniversary summary to clipboard.',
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
    final list = _filteredEntries;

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
                    l10n.t('기념일 공유', 'Share Anniversaries'),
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

            // 범위 전환 + 프라이버시 안내
            Wrap(
              spacing: 8,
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
                        value: true,
                        label: Text(l10n.t('다가오는 기념일', 'Upcoming')),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text(l10n.t('전체', 'All')),
                      ),
                    ],
                    selected: {_upcomingOnly},
                    onSelectionChanged: (s) => setState(() => _upcomingOnly = s.first),
                  ),
                ),
                Text(
                  l10n.t('※ 경조사 금액·선물 기록은 자동 숨김', '※ Gift & cash ledger hidden'),
                  style: AppTypography.caption.copyWith(color: Theme.of(context).hintColor),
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
                                  l10n.t('기념일 일정', 'Anniversaries'),
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _upcomingOnly
                                      ? l10n.t('다가오는 기념일', 'Upcoming Anniversaries')
                                      : l10n.t('전체 기념일 목록', 'All Anniversaries'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '총 ${list.length}건',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (list.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: Text(
                                  l10n.t('공유할 기념일이 없습니다.', 'No anniversaries to share.'),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF6B726E),
                                  ),
                                ),
                              ),
                            )
                          else
                            ...list.take(10).map((item) {
                              final ev = item.event;
                              final kind = ev.anniversaryKind ?? AnniversaryKind.birthday;
                              final isImminent = item.dDay >= 0 && item.dDay <= 7;
                              final badgeColor = isImminent ? AppColors.coral : AppColors.primary;
                              final milestone = _milestoneSummary(ev);
                              final dateStr = DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(item.nextDate);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Container(
                                      constraints: const BoxConstraints(minWidth: 56),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: badgeColor.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        _dDayText(item.dDay),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: badgeColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${kind.emoji} ${ev.title}',
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.lightOnSurface,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            '$dateStr${ev.isLunar ? ' · 음력' : ''}${milestone.isNotEmpty ? ' · $milestone' : ''}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: Color(0xFF6B726E),
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          if (list.length > 10)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                '외 ${list.length - 10}건 더 있음',
                                style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B726E)),
                              ),
                            ),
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

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _copyText(context, list),
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: Text(l10n.t('텍스트 복사', 'Copy Text')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _sharing ? null : () => _sharePng(context, list),
                    icon: _sharing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.share_rounded, size: 15),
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
