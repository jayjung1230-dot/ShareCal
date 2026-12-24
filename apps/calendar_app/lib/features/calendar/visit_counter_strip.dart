import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/visit_counter_models.dart';
import '../share_and_maps/visit_counter_share_dialog.dart';

/// 달력 상단/하단 0.5초 1탭 방문 카운터 1줄 알약 바 (탭 +1 · 길게 -1)
class VisitCounterStrip extends ConsumerWidget {
  final DateTime targetDate;
  final Widget? leadingSwitcher;
  const VisitCounterStrip({
    super.key,
    required this.targetDate,
    this.leadingSwitcher,
  });

  Future<void> _openAddPlaceDialog(
    BuildContext context,
    AppStateNotifier notifier,
  ) async {
    final nameCtrl = TextEditingController();
    final emojiCtrl = TextEditingController(text: '📍');
    final unitCtrl = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('자주 가는 공간 추가', style: TextStyle(fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '공간 이름 (예: 동네 카페, 빵집, 헬스장)',
                ),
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
                  labelText: '1회 평균 예상 금액 (원 · 선택, 0이면 횟수만)',
                  hintText: '예: 5000',
                  suffixText: '원',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final unit = int.tryParse(unitCtrl.text.replaceAll(',', '').trim()) ?? 0;
                notifier.addVisitPlaceCounter(
                  name: name,
                  emoji: emojiCtrl.text.trim(),
                  estimatedUnitWon: unit,
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('추가'),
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
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(appStateProvider);
    if (!state.enableVisitCounter) return const SizedBox.shrink();
    final notifier = ref.read(appStateProvider.notifier);
    final places = state.visibleVisitCounters;

    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          if (leadingSwitcher != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Center(child: leadingSwitcher!),
            )
          else
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  l10n.t('방문:', 'Visits:'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).hintColor,
                  ),
                ),
              ),
            ),
          ...places.map((VisitPlaceCounter place) {
            final count = place.countOn(targetDate);
            final accent = Color(place.colorValue);
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onLongPress: count > 0
                    ? () {
                        notifier.incrementVisitCounter(
                          place.id,
                          date: targetDate,
                          delta: -1,
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            duration: const Duration(seconds: 2),
                            content: Text('${place.emoji} ${place.name} -1 (총 ${count - 1}회)'),
                          ),
                        );
                      }
                    : null,
                  child: Center(
                    child: ActionChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: count > 0
                          ? accent.withValues(alpha: 0.14)
                          : null,
                      side: BorderSide(
                        color: count > 0
                            ? accent.withValues(alpha: 0.7)
                            : Theme.of(context).dividerColor,
                      ),
                      label: Text(
                        '${place.emoji} ${place.name} $count',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: count > 0 ? accent : null,
                        ),
                      ),
                      onPressed: () {
                        notifier.incrementVisitCounter(
                          place.id,
                          date: targetDate,
                          delta: 1,
                        );
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              duration: const Duration(seconds: 2),
                              content: Text('${place.emoji} ${place.name} +1 (${targetDate.month}/${targetDate.day} 총 ${count + 1}회)'),
                              action: SnackBarAction(
                                label: '되돌리기',
                                onPressed: () => notifier.incrementVisitCounter(
                                  place.id,
                                  date: targetDate,
                                  delta: -1,
                                ),
                              ),
                            ),
                          );
                      },
                    ),
                  ),
                ),
              );
            }),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Center(
              child: ActionChip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                avatar: const Icon(Icons.add_rounded, size: 15, color: AppColors.primary),
                label: Text(
                  l10n.t('공간', 'Place'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                onPressed: () => _openAddPlaceDialog(context, notifier),
              ),
            ),
          ),
          Center(
            child: ActionChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              backgroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              avatar: const Icon(Icons.share_rounded, size: 14, color: Colors.white),
              label: Text(
                l10n.t('공유', 'Share'),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
              ),
              onPressed: () => showVisitCounterShareDialog(
                context,
                counters: places,
                referenceDate: targetDate,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
