import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/swipe_to_delete.dart';
import '../../data/local/app_state_controller.dart';
import '../../features/calendar/event_editor_dialog.dart';
import '../../features/calendar/month_calendar_view.dart';
import '../../features/settings/more_and_reports_view.dart';
import '../../features/todo/todo_view.dart';
import 'adaptive_layout.dart';

class _UndoIntent extends Intent {
  const _UndoIntent();
}

class _PasteIntent extends Intent {
  const _PasteIntent();
}

class _CancelModeIntent extends Intent {
  const _CancelModeIntent();
}

/// 실시간 창 너비 기준 Compact(폰 1단) · Medium(태블릿 2단) · Expanded(데스크탑 3단) 유니버설 쉘
class UniversalShell extends ConsumerStatefulWidget {
  const UniversalShell({super.key});

  @override
  ConsumerState<UniversalShell> createState() => _UniversalShellState();
}

class _UniversalShellState extends ConsumerState<UniversalShell> {
  int _tabIndex = 0;
  bool _showCompactUndoPill = false;
  Timer? _undoHideTimer;

  bool get _isDesktopOS =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  @override
  void dispose() {
    _undoHideTimer?.cancel();
    super.dispose();
  }

  void _triggerCompactUndoPill() {
    _undoHideTimer?.cancel();
    setState(() => _showCompactUndoPill = true);
    _undoHideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) {
        setState(() => _showCompactUndoPill = false);
      }
    });
  }

  void _openQuickAddMenu(BuildContext context, DateTime selectedDate) {
    final l10n = AppL10n.of(context);
    showAdaptiveModal<void>(
      context: context,
      maxWidth: 460,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.primarySoft,
                  child: Icon(Icons.auto_awesome_rounded, color: AppColors.primary),
                ),
                title: Text(l10n.t('AI 메시지 · SNS 텍스트 자동 추출', 'AI Message & SNS Extractor'), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(l10n.t('카톡 · 문자 · LINE · 인스타 DM 내용을 붙여넣어 자동 분류', 'Paste SMS, KakaoTalk, LINE, or DM text to auto-fill')),
                onTap: () {
                  Navigator.of(ctx).pop();
                  showEventOrTodoEditor(context, initialDate: selectedDate, startWithAiInput: true);
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.skySoft,
                  child: Icon(Icons.event_rounded, color: AppColors.sky),
                ),
                title: Text(l10n.t('새 일정 입력', 'New Event'), style: const TextStyle(fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  showEventOrTodoEditor(context, initialDate: selectedDate);
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.amberSoft,
                  child: Icon(Icons.check_box_rounded, color: AppColors.amberDark),
                ),
                title: Text(l10n.t('새 마감일 할 일 (To-Do + 미리 알림)', 'New Due To-Do (+ Reminders)'), style: const TextStyle(fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  showEventOrTodoEditor(context, initialDate: selectedDate, startAsTodo: true);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActivePage(AdaptiveLayoutSpec spec) {
    switch (_tabIndex) {
      case 0:
        return MonthCalendarView(
          showInlineDetailPanel: spec.detailLayout != CalendarDetailLayout.bottomSheet,
          layoutSpec: spec,
        );
      case 1:
        return const TodoTabView();
      case 2:
        return _SharedSpacesOverview();
      default:
        return const MoreAndReportsView();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);

    // 변경 발생 시 하단 정중앙에 컴팩트한 [↺ Undo · 되돌리기] 캡슐만 노출
    ref.listen<String?>(
      appStateProvider.select((s) => s.lastUndoBannerMessage),
      (prev, next) {
        if (next == null || next == prev) return;
        _triggerCompactUndoPill();
        notifier.clearUndoBanner();
      },
    );

    final showMobileFreeAd = !_isDesktopOS && !state.isPro;

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _UndoIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, control: true): _UndoIntent(),
        SingleActivator(LogicalKeyboardKey.keyV, meta: true): _PasteIntent(),
        SingleActivator(LogicalKeyboardKey.keyV, control: true): _PasteIntent(),
        SingleActivator(LogicalKeyboardKey.escape): _CancelModeIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _UndoIntent: CallbackAction<_UndoIntent>(
            onInvoke: (_) {
              final ok = notifier.undoLatest();
              if (ok && mounted) {
                setState(() => _showCompactUndoPill = false);
              }
              return null;
            },
          ),
          _PasteIntent: CallbackAction<_PasteIntent>(
            onInvoke: (_) {
              if (state.copiedItem != null) {
                notifier.pasteCopiedItemToDate(state.selectedDate);
              }
              return null;
            },
          ),
          _CancelModeIntent: CallbackAction<_CancelModeIntent>(
            onInvoke: (_) {
              if (state.copiedItem != null) notifier.clearCopiedItem();
              if (state.pendingMoveItem != null) notifier.cancelPendingMove();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final spec = AdaptiveLayoutSpec.from(
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                displayFeatures: MediaQuery.of(context).displayFeatures,
              );
              final navKind = spec.navigationKind;

              return Scaffold(
                body: SafeArea(
                  child: Stack(
                    children: [
                      Column(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                if (navKind == AdaptiveNavKind.sidebar)
                                  _DesktopSidebar(
                                    selectedIndex: _tabIndex,
                                    onSelect: (i) => setState(() => _tabIndex = i),
                                  )
                                else if (navKind == AdaptiveNavKind.rail)
                                  NavigationRail(
                                    selectedIndex: _tabIndex,
                                    onDestinationSelected: (i) => setState(() => _tabIndex = i),
                                    labelType: NavigationRailLabelType.all,
                                    destinations: [
                                      NavigationRailDestination(icon: const Icon(Icons.calendar_month_rounded), label: Text(l10n.t('달력', 'Calendar'))),
                                      NavigationRailDestination(icon: const Icon(Icons.check_box_rounded), label: Text(l10n.t('할 일', 'To-Do'))),
                                      NavigationRailDestination(icon: const Icon(Icons.groups_rounded), label: Text(l10n.t('공동 달력', 'Shared'))),
                                      NavigationRailDestination(icon: const Icon(Icons.bar_chart_rounded), label: Text(l10n.t('더보기', 'More'))),
                                    ],
                                  ),
                                if (navKind != AdaptiveNavKind.bottomBar) const VerticalDivider(width: 1),
                                Expanded(child: _buildActivePage(spec)),
                              ],
                            ),
                          ),
                          // 모바일 무료 버전에만 표시되는 얇은 미니 배너 (데스크탑은 무광고)
                          if (showMobileFreeAd)
                            Container(
                              width: double.infinity,
                              height: 44,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                                border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.grey.withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text('AD', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      l10n.t(
                                        '모바일 무료 미니 배너  |  프로 구독 시 광고 제거 & AI 무제한',
                                        'Mobile Free Banner  |  Upgrade to Pro for Ad-Free & Unlimited AI',
                                      ),
                                      style: const TextStyle(fontSize: 12),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),

                      // 하단 가운데 정렬 컴팩트 Undo · 되돌리기 캡슐 버튼
                      if (_showCompactUndoPill && state.undoHistory.isNotEmpty)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: showMobileFreeAd ? 58 : 18,
                          child: Center(
                            child: Material(
                              color: const Color(0xFF1E293B),
                              elevation: 6,
                              shadowColor: Colors.black38,
                              borderRadius: BorderRadius.circular(999),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () {
                                  notifier.undoLatest();
                                  setState(() => _showCompactUndoPill = false);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.undo_rounded, color: Colors.white, size: 18),
                                      const SizedBox(width: 8),
                                      Text(
                                        l10n.t('Undo · 되돌리기', 'Undo'),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                floatingActionButton: FloatingActionButton(
                  onPressed: () => _openQuickAddMenu(context, state.selectedDate),
                  tooltip: l10n.t('일정 · 할 일 · AI 빠른 등록', 'Quick Add Event / To-Do / AI'),
                  child: const Icon(Icons.add_rounded),
                ),
                bottomNavigationBar: navKind == AdaptiveNavKind.bottomBar
                    ? NavigationBar(
                        selectedIndex: _tabIndex,
                        onDestinationSelected: (i) => setState(() => _tabIndex = i),
                        destinations: [
                          NavigationDestination(icon: const Icon(Icons.calendar_month_rounded), label: l10n.t('달력', 'Calendar')),
                          NavigationDestination(icon: const Icon(Icons.check_box_rounded), label: l10n.t('할 일', 'To-Do')),
                          NavigationDestination(icon: const Icon(Icons.groups_rounded), label: l10n.t('공동 달력', 'Shared')),
                          NavigationDestination(icon: const Icon(Icons.more_horiz_rounded), label: l10n.t('더보기', 'More')),
                        ],
                      )
                    : null,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DesktopSidebar extends ConsumerWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  const _DesktopSidebar({required this.selectedIndex, required this.onSelect});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);

    return SizedBox(
      width: 248,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/images/app_icon.png',
                    width: 28,
                    height: 28,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 10),
                const Text('ShareCal', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              ],
            ),
            const SizedBox(height: 16),
            ...[
              (0, Icons.calendar_month_rounded, l10n.t('통합 달력', 'Calendar')),
              (1, Icons.check_box_rounded, l10n.t('마감일 할 일 (To-Do)', 'Due To-Dos')),
              (2, Icons.groups_rounded, l10n.t('가족 · 팀 공동 달력', 'Shared Calendars')),
              (3, Icons.bar_chart_rounded, l10n.t('리포트 · 복원함 · 설정', 'Reports & Settings')),
            ].map((item) {
              final active = selectedIndex == item.$1;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ListTile(
                  dense: true,
                  selected: active,
                  selectedTileColor: AppColors.primarySoft,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: Icon(item.$2, color: active ? AppColors.primary : null),
                  title: Text(
                    item.$3,
                    style: TextStyle(
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: active ? AppColors.primary : null,
                    ),
                  ),
                  onTap: () => onSelect(item.$1),
                ),
              );
            }),
            const Divider(height: 24),
            Text(l10n.t('내 달력 (중복 자동 방지)', 'My Calendars (Auto-Dedupe)'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(
                children: ([...state.calendars]..sort((a, b) => compareHangulThenAlpha(a.name, b.name))).map((c) {
                  return CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: c.color,
                    value: c.isVisible && !c.isAutoDeduplicated,
                    title: Text(
                      c.name,
                      style: TextStyle(
                        fontSize: 12,
                        color: c.isAutoDeduplicated ? Colors.grey : null,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    onChanged: (_) => notifier.toggleCalendarVisibility(c.id),
                  );
                }).toList(),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                '데스크탑 무광고 모드\n⌘Z / Ctrl+Z 즉시 실행 취소',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SharedSpacesOverview extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = AppL10n.of(context);
    final spec = AdaptiveLayoutSpec.of(context);
    final sharedCals = state.calendars
        .where((c) => c.sourceType.name == 'googleShared')
        .toList();

    Widget buildCalCard(dynamic cal) {
      final count = state.events.where((e) => !e.isDeleted && e.calendarId == cal.id).length;
      final todoCount = state.todos.where((t) => !t.isDeleted && t.calendarId == cal.id).length;
      return Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: cal.color.withValues(alpha: 0.16),
            child: Icon(Icons.groups_rounded, color: cal.color),
          ),
          title: Text(cal.name, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(
            l10n.t(
              '공유 일정 $count건 · 공동 할 일 $todoCount건 (Google 공유 캘린더 연동)',
              '$count shared events · $todoCount shared to-dos (Google Shared Calendar)',
            ),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.t('가족 · 커플 · 팀 공동 달력', 'Family · Couple · Team Shared Calendars'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 세로 모드에서는 1열 풀폭(글자 넘침 방지), 가로 모드 & 본문 780dp 이상에서만 2열 동적 높이 배치
          final useTwoColumns =
              spec.orientation == Orientation.landscape &&
              constraints.maxWidth >= 780 &&
              sharedCals.length > 1;
          final maxContainerWidth = spec.isLarge ? 1040.0 : 880.0;

          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxContainerWidth),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (!state.isGoogleLinked)
                    Container(
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.amberSoft,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.amber),
                      ),
                      child: Text(
                        l10n.t(
                          '현재 로컬 전용 모드입니다. Google 계정을 연결하면 Google 공유 캘린더 기반으로 가족·커플·팀원과 일정 및 공동 할 일을 서버 없이 실시간 동기화할 수 있습니다.',
                          'Currently in local-only mode. Link your Google account to sync shared family, couple, or team calendars in real time with zero developer servers.',
                        ),
                        style: const TextStyle(color: AppColors.amberDark, fontWeight: FontWeight.w600),
                      ),
                    ),
                  if (useTwoColumns)
                    LayoutBuilder(
                      builder: (context, inner) {
                        final colWidth = (inner.maxWidth - 12) / 2;
                        return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: sharedCals
                              .map((cal) => SizedBox(width: colWidth, child: buildCalCard(cal)))
                              .toList(),
                        );
                      },
                    )
                  else
                    ...sharedCals.map(
                      (cal) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: buildCalCard(cal),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
