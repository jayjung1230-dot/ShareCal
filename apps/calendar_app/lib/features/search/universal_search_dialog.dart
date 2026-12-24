import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/timetable_models.dart';

enum SearchTargetTab { calendar, todo, shopping, timetable, tracker }

class UniversalSearchSelection {
  final SearchTargetTab tab;
  final DateTime? targetDate;

  const UniversalSearchSelection({required this.tab, this.targetDate});
}

class UniversalSearchHit {
  final SearchTargetTab tab;
  final String title;
  final String subtitle;
  final String badge;
  final Color color;
  final DateTime? targetDate;

  const UniversalSearchHit({
    required this.tab,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.color,
    this.targetDate,
  });
}

/// 100% 온디바이스 통합 검색 엔진 (일정 · 할 일 · 시간표 · 프로젝트 트래커)
List<UniversalSearchHit> runUniversalOnDeviceSearch(AppState state, String rawQuery) {
  final q = rawQuery.trim().toLowerCase();
  if (q.isEmpty) return const [];

  final hits = <UniversalSearchHit>[];

  // 1) 일정 & 기념일·경조사 히스토리 검색
  for (final ev in state.events) {
    if (ev.isDeleted) continue;
    final giftHay = ev.giftHistory
        .map((g) => '${g.year} ${g.itemNote} ${g.memo ?? ''} ${g.amountWon ?? ''}')
        .join(' ');
    final hay = '${ev.title} ${ev.locationName ?? ''} ${ev.description ?? ''} $giftHay'.toLowerCase();
    if (hay.contains(q)) {
      final matchedGift = ev.giftHistory.isNotEmpty &&
          (giftHay.toLowerCase().contains(q) || ev.anniversaryKind != null);
      hits.add(
        UniversalSearchHit(
          tab: SearchTargetTab.calendar,
          title: ev.title,
          subtitle: matchedGift && ev.giftHistory.isNotEmpty
              ? '${ev.giftHistory.first.formatOneLineKo()} · ${ev.startAt.year}.${ev.startAt.month}.${ev.startAt.day}'
              : '${ev.startAt.year}.${ev.startAt.month}.${ev.startAt.day}${ev.locationName != null ? ' · ${ev.locationName}' : ''}',
          badge: matchedGift ? '경조사' : '일정',
          color: matchedGift ? AppColors.coral : AppColors.primary,
          targetDate: ev.startDateOnly,
        ),
      );
    }
  }

  // 2) 할 일 · 자유 메모 검색
  for (final td in state.todos) {
    if (td.isDeleted) continue;
    final hay = '${td.title} ${td.memo ?? ''}'.toLowerCase();
    if (hay.contains(q)) {
      hits.add(
        UniversalSearchHit(
          tab: SearchTargetTab.todo,
          title: td.title,
          subtitle: td.isFreeMemo
              ? ((td.memo != null && td.memo!.trim().isNotEmpty)
                  ? td.memo!.trim().replaceAll('\n', ' ')
                  : '자유 메모')
              : '마감 ${td.dueDate.year}.${td.dueDate.month}.${td.dueDate.day}${td.isCompleted ? ' · 완료됨' : ''}',
          badge: td.isFreeMemo ? '메모' : '할 일',
          color: AppColors.amberDark,
          targetDate: td.isFreeMemo ? null : td.dueDateOnly,
        ),
      );
    }
  }

  // 3) 시간표 (학기명 + 과목/장소/준비물) 검색
  final profileMap = {for (final p in state.timetableProfiles) p.id: p};
  const wdNames = ['월', '화', '수', '목', '금', '토', '일'];
  for (final tt in state.timetables) {
    final pName = profileMap[tt.profileId]?.displayLabel ?? '';
    if ('${tt.title} $pName'.toLowerCase().contains(q)) {
      hits.add(
        UniversalSearchHit(
          tab: SearchTargetTab.timetable,
          title: '${tt.title} ($pName)',
          subtitle: tt.isActive ? '현재 사용 중인 시간표' : '과거 보관 시간표',
          badge: '시간표',
          color: AppColors.violet,
        ),
      );
    }
    for (final e in tt.entries) {
      final hay = '${e.subject} ${e.room ?? ''} ${e.teacher ?? ''} ${e.suppliesNote ?? ''}'.toLowerCase();
      if (hay.contains(q)) {
        hits.add(
          UniversalSearchHit(
            tab: SearchTargetTab.timetable,
            title: '${e.subject} ($pName · ${tt.title})',
            subtitle: '${wdNames[(e.weekday - 1).clamp(0, 6)]}요일 ${formatMinutesOfDay(e.startMinutes)}~${formatMinutesOfDay(e.endMinutes)}${e.suppliesNote != null ? ' · 🎒 ${e.suppliesNote}' : ''}',
            badge: '시간표',
            color: AppColors.violet,
          ),
        );
      }
    }
  }

  // 4) 학습 · 루틴 프로젝트 트래커 검색
  for (final proj in state.trackerProjects) {
    if (proj.title.toLowerCase().contains(q)) {
      hits.add(
        UniversalSearchHit(
          tab: SearchTargetTab.tracker,
          title: proj.title,
          subtitle: '${proj.dDayLabel()} · 달성률 ${(proj.overallProgress() * 100).round()}%${proj.isArchived ? ' · 보관함' : ''}',
          badge: '프로젝트',
          color: AppColors.emerald,
        ),
      );
    }
    for (final item in proj.items) {
      if (item.title.toLowerCase().contains(q)) {
        hits.add(
          UniversalSearchHit(
            tab: SearchTargetTab.tracker,
            title: '${item.title} (${proj.title})',
            subtitle: '${item.scheduleSummaryKo} · ${(item.progressRate() * 100).round()}%',
            badge: '프로젝트',
            color: AppColors.emerald,
          ),
        );
      }
    }
  }

  // 5) 쇼핑 리스트 검색
  final shopGroupMap = {
    for (final g in state.visibleShoppingGroups) g.id: g,
  };
  for (final item in state.visibleShoppingItems) {
    final grp = shopGroupMap[item.groupId];
    final grpLabel = grp != null ? '${grp.emoji} ${grp.name}' : '쇼핑';
    final hay = '${item.title} ${grp?.name ?? ''}'.toLowerCase();
    if (hay.contains(q)) {
      final pricePart = (item.priceWon != null && item.priceWon! > 0)
          ? ' · ₩${item.priceWon}'
          : '';
      hits.add(
        UniversalSearchHit(
          tab: SearchTargetTab.shopping,
          title: item.title,
          subtitle: '$grpLabel$pricePart${item.isChecked ? ' · 구매 완료' : ''}',
          badge: '쇼핑',
          color: const Color(0xFF0D9488),
        ),
      );
    }
  }

  return hits.take(40).toList();
}

Future<UniversalSearchSelection?> showUniversalSearchDialog(BuildContext context) {
  return showAdaptiveModal<UniversalSearchSelection>(
    context: context,
    maxWidth: 560,
    builder: (_) => const _UniversalSearchSheet(),
  );
}

class _UniversalSearchSheet extends ConsumerStatefulWidget {
  const _UniversalSearchSheet();

  @override
  ConsumerState<_UniversalSearchSheet> createState() => _UniversalSearchSheetState();
}

class _UniversalSearchSheetState extends ConsumerState<_UniversalSearchSheet> {
  final _ctrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final l10n = AppL10n.of(context);
    final hits = runUniversalOnDeviceSearch(state, _query);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.search_rounded, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('통합 검색 (일정 · 할 일 · 시간표 · 프로젝트)', 'Universal Search'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ctrl,
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                hintText: l10n.t('예: 수학, 기말고사, 병원, 준비물, 1학기...', 'Search events, to-dos, classes, projects...'),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _ctrl.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.clear_rounded, size: 18),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 380),
              child: _query.trim().isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        l10n.t(
                          '100% 기기 내부에서 일정·할 일·시간표·프로젝트를 즉시 검색합니다.',
                          '100% on-device search across events, to-dos, timetables, and projects.',
                        ),
                        style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : hits.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Text(
                            l10n.t('"$_query"에 대한 검색 결과가 없습니다.', 'No results for "$_query".'),
                            style: TextStyle(fontSize: 13.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: hits.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (ctx, idx) {
                            final hit = hits[idx];
                            return ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              leading: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: hit.color.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  hit.badge,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: hit.color),
                                ),
                              ),
                              title: Text(hit.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                              subtitle: Text(hit.subtitle, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 13),
                              onTap: () => Navigator.of(ctx).pop(
                                UniversalSearchSelection(tab: hit.tab, targetDate: hit.targetDate),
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
