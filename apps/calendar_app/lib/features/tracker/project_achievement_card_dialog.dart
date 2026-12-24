import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/project_tracker_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

/// 프로젝트 완료·중간 점검 성과 카드(PNG 공유 지원) 다이얼로그
Future<void> showProjectAchievementCardDialog(
  BuildContext context, {
  required TrackerProject project,
}) {
  return showAdaptiveModal<void>(
    context: context,
    maxWidth: 460,
    builder: (_) => _ProjectAchievementCardSheet(project: project),
  );
}

class _ProjectAchievementCardSheet extends StatefulWidget {
  final TrackerProject project;
  const _ProjectAchievementCardSheet({required this.project});

  @override
  State<_ProjectAchievementCardSheet> createState() => _ProjectAchievementCardSheetState();
}

class _ProjectAchievementCardSheetState extends State<_ProjectAchievementCardSheet> {
  final _cardKey = GlobalKey();
  bool _sharing = false;

  int _totalProjectFocusMinutes(TrackerProject proj) {
    int total = 0;
    for (final item in proj.items) {
      for (final rec in item.records.values) {
        total += rec.focusMinutes;
      }
    }
    return total;
  }

  int _bestStreak(TrackerProject proj, DateTime today) {
    int best = 0;
    for (final item in proj.items) {
      final s = item.currentStreak(referenceDate: today);
      if (s > best) best = s;
    }
    return best;
  }

  Future<void> _sharePng(BuildContext context, int pct, int totalMin, int streak) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final l10n = AppL10n.of(context);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      Uint8List? pngBytes;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 2.5);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        pngBytes = byteData?.buffer.asUint8List();
      }
      final summary =
          '[ShareCal 성과 리포트] ${widget.project.title}\n달성률 $pct% · 총 집중 ${formatFocusMinutesKo(totalMin)} · 최장 연속 $streak일';
      final ok = await NativePlatformBridge.openNativeShareSheet(summary, imageBytes: pngBytes);
      if (context.mounted && !ok) {
        await Clipboard.setData(ClipboardData(text: summary));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.t('성과 요약이 클립보드에 복사되었습니다.', 'Achievement summary copied.'))),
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
    final proj = widget.project;
    final today = DateTime.now();
    final overall = proj.overallProgress(referenceDate: today);
    final pct = (overall * 100).round();
    final totalMin = _totalProjectFocusMinutes(proj);
    final bestStreak = _bestStreak(proj, today);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.emoji_events_rounded, color: AppColors.amberDark),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('프로젝트 성과 카드', 'Project Achievement Card'),
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 12),
            RepaintBoundary(
              key: _cardKey,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.45), width: 1.5),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 상단 에디토리얼 딥 세이지 솔리드 헤더
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      color: AppColors.primary,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  l10n.t(proj.category.labelKo, proj.category.labelEn),
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                proj.dDayLabel(referenceDate: today),
                                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            proj.title,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${proj.startDateOnly.year}.${proj.startDateOnly.month}.${proj.startDateOnly.day} ~ ${proj.endDateOnly.month}.${proj.endDateOnly.day}',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _StatBox(
                                value: '$pct%',
                                label: l10n.t('전체 달성률', 'Progress'),
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 8),
                              _StatBox(
                                value: formatFocusMinutesKo(totalMin),
                                label: l10n.t('누적 집중', 'Focus Time'),
                                color: AppColors.emerald,
                              ),
                              const SizedBox(width: 8),
                              _StatBox(
                                value: '$bestStreak일',
                                label: l10n.t('최장 연속', 'Best Streak'),
                                color: AppColors.amberDark,
                              ),
                            ],
                          ),
                          if (proj.items.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            ...proj.items.take(5).map((item) {
                              final rate = item.progressRate(referenceDate: today);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.title,
                                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Text(
                                          '${(rate * 100).round()}%',
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: item.color),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: LinearProgressIndicator(
                                        value: rate,
                                        minHeight: 6,
                                        color: item.color,
                                        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'ShareCal · 나의 꾸준한 기록',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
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
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _sharing ? null : () => _sharePng(context, pct, totalMin, bestStreak),
                icon: _sharing
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.share_rounded, size: 18),
                label: Text(l10n.t('카톡 · 인스타 스토리 PNG 카드 공유', 'Share Achievement Card PNG')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _StatBox({
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
