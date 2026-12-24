import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/swipe_to_delete.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/calendar_engine/clipboard_schedule_detector.dart';
import '../../features/ai_capture/quick_capture_confirm_sheet.dart';
import '../../features/anniversary/anniversary_tab_view.dart';
import '../../features/calendar/event_editor_dialog.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';
import '../../features/calendar/month_calendar_view.dart';
import '../../features/search/universal_search_dialog.dart';
import '../../features/settings/more_and_reports_view.dart';
import '../../features/shared/shared_calendars_view.dart';
import '../../features/shift/shift_schedule_view.dart';
import '../../features/timetable/timetable_view.dart';
import '../../features/tracker/project_tracker_view.dart';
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

class _SearchIntent extends Intent {
  const _SearchIntent();
}

enum _ShellTab { calendar, todo, timetable, shift, anniversary, tracker, shared, more }

/// 실시간 창 너비 기준 Compact(폰 1단) · Medium(태블릿 2단) · Expanded(데스크탑 3단) 유니버설 쉘
class UniversalShell extends ConsumerStatefulWidget {
  const UniversalShell({super.key});

  @override
  ConsumerState<UniversalShell> createState() => _UniversalShellState();
}

class _UniversalShellState extends ConsumerState<UniversalShell>
    with WidgetsBindingObserver {
  _ShellTab _activeTab = _ShellTab.calendar;
  bool _showCompactUndoPill = false;
  Timer? _undoHideTimer;
  String? _clipboardBannerText;
  String? _lastHandledClipboardFingerprint;

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _isDesktopOS =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_isAndroid) {
      NativePlatformBridge.setIncomingShareHandler(_handleIncomingShare);
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final pending = await NativePlatformBridge.getPendingIncomingShare();
        if (pending != null && mounted) {
          _handleIncomingShare(pending);
        } else {
          _checkAndroidClipboard();
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_isAndroid) {
        _checkAndroidClipboard();
      }
      ref.read(appStateProvider.notifier).syncOnAppResume();
    }
  }

  Future<void> _handleIncomingShare(SharedCapturePayload payload) async {
    if (!mounted) return;
    await showQuickCaptureConfirmSheet(context, ref, payload: payload);
  }

  Future<void> _checkAndroidClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim();
      if (text == null || !ClipboardScheduleDetector.looksLikeSchedule(text)) return;
      final fp = ClipboardScheduleDetector.contentFingerprint(text);
      if (fp == _lastHandledClipboardFingerprint) return;
      if (mounted) {
        setState(() => _clipboardBannerText = text);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_isAndroid) {
      NativePlatformBridge.setIncomingShareHandler(null);
    }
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

  Future<void> _openUniversalSearch(BuildContext context) async {
    final result = await showUniversalSearchDialog(context);
    if (result == null || !mounted) return;
    final notifier = ref.read(appStateProvider.notifier);
    if (result.targetDate != null) {
      notifier.selectDate(result.targetDate!);
    }
    switch (result.tab) {
      case SearchTargetTab.calendar:
        setState(() => _activeTab = _ShellTab.calendar);
        break;
      case SearchTargetTab.todo:
        ref.read(todoShowShoppingSegmentProvider.notifier).state = false;
        setState(() => _activeTab = _ShellTab.todo);
        break;
      case SearchTargetTab.shopping:
        if (!ref.read(appStateProvider).enableShoppingList) {
          notifier.setEnableShoppingList(true);
        }
        ref.read(todoShowShoppingSegmentProvider.notifier).state = true;
        setState(() => _activeTab = _ShellTab.todo);
        break;
      case SearchTargetTab.timetable:
        if (!ref.read(appStateProvider).enableTimetableTab) {
          notifier.setEnableTimetableTab(true);
        }
        setState(() => _activeTab = _ShellTab.timetable);
        break;
      case SearchTargetTab.tracker:
        if (!ref.read(appStateProvider).enableTrackerTab) {
          notifier.setEnableTrackerTab(true);
        }
        setState(() => _activeTab = _ShellTab.tracker);
        break;
    }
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
                  child: Icon(Icons.content_paste_go_rounded, color: AppColors.primary),
                ),
                title: Text(l10n.t('텍스트로 빠른 일정 등록', 'Quick Paste to Event'), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(l10n.t('메시지·공지 문구를 붙여넣어 날짜와 시간을 채웁니다', 'Paste message text to fill date and time')),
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

  Widget _buildActivePage(_ShellTab tab, AdaptiveLayoutSpec spec) {
    switch (tab) {
      case _ShellTab.calendar:
        return MonthCalendarView(
          showInlineDetailPanel: spec.detailLayout != CalendarDetailLayout.bottomSheet,
          layoutSpec: spec,
        );
      case _ShellTab.todo:
        return const TodoTabView();
      case _ShellTab.timetable:
        return const TimetableTabView();
      case _ShellTab.shift:
        return const ShiftScheduleTabView();
      case _ShellTab.anniversary:
        return const AnniversaryTabView();
      case _ShellTab.tracker:
        return const ProjectTrackerTabView();
      case _ShellTab.shared:
        return const SharedCalendarsView();
      case _ShellTab.more:
        return const MoreAndReportsView();
    }
  }

  (IconData, String, String) _tabMeta(_ShellTab tab, AppL10n l10n) {
    switch (tab) {
      case _ShellTab.calendar:
        return (Icons.calendar_month_rounded, l10n.t('달력', 'Calendar'), l10n.t('달력', 'Calendar'));
      case _ShellTab.todo:
        return (Icons.check_box_rounded, l10n.t('할 일', 'To-Do'), l10n.t('할 일', 'To-Do'));
      case _ShellTab.timetable:
        return (Icons.view_week_rounded, l10n.t('시간표', 'Timetable'), l10n.t('시간표', 'Timetable'));
      case _ShellTab.shift:
        return (Icons.badge_outlined, l10n.t('근무표', 'Shift'), l10n.t('근무표', 'Shift'));
      case _ShellTab.anniversary:
        return (Icons.cake_outlined, l10n.t('기념일', 'Anniv'), l10n.t('기념일', 'Anniversaries'));
      case _ShellTab.tracker:
        return (Icons.checklist_rtl_rounded, l10n.t('프로젝트', 'Tracker'), l10n.t('프로젝트', 'Projects'));
      case _ShellTab.shared:
        return (Icons.groups_rounded, l10n.t('공동 달력', 'Shared'), l10n.t('공동 달력', 'Shared'));
      case _ShellTab.more:
        return (Icons.bar_chart_rounded, l10n.t('더보기', 'More'), l10n.t('더보기', 'More'));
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
    final tabs = <_ShellTab>[
      _ShellTab.calendar,
      _ShellTab.todo,
      if (state.enableTimetableTab) _ShellTab.timetable,
      if (state.enableShiftTab) _ShellTab.shift,
      if (state.enableAnniversaryTab) _ShellTab.anniversary,
      if (state.enableTrackerTab) _ShellTab.tracker,
      if (state.enableSharedCalendarsTab) _ShellTab.shared,
      _ShellTab.more,
    ];
    final effectiveTab = tabs.contains(_activeTab) ? _activeTab : _ShellTab.calendar;
    final selectedIdx = tabs.indexOf(effectiveTab);

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _UndoIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, control: true): _UndoIntent(),
        SingleActivator(LogicalKeyboardKey.keyV, meta: true): _PasteIntent(),
        SingleActivator(LogicalKeyboardKey.keyV, control: true): _PasteIntent(),
        SingleActivator(LogicalKeyboardKey.keyK, meta: true): _SearchIntent(),
        SingleActivator(LogicalKeyboardKey.keyK, control: true): _SearchIntent(),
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
          _SearchIntent: CallbackAction<_SearchIntent>(
            onInvoke: (_) {
              _openUniversalSearch(context);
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
                                    tabs: tabs,
                                    activeTab: effectiveTab,
                                    tabMeta: (t) => _tabMeta(t, l10n),
                                    onSelect: (t) => setState(() => _activeTab = t),
                                    onOpenSearch: () => _openUniversalSearch(context),
                                  )
                                else if (navKind == AdaptiveNavKind.rail)
                                  LayoutBuilder(
                                    builder: (ctx, railConstraints) => SingleChildScrollView(
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(minHeight: railConstraints.maxHeight),
                                        child: IntrinsicHeight(
                                          child: NavigationRail(
                                            selectedIndex: selectedIdx,
                                            onDestinationSelected: (i) => setState(() => _activeTab = tabs[i]),
                                            labelType: NavigationRailLabelType.all,
                                            leading: Padding(
                                              padding: const EdgeInsets.only(top: 6, bottom: 4),
                                              child: IconButton.filledTonal(
                                                onPressed: () => _openUniversalSearch(context),
                                                tooltip: l10n.t('통합 검색 (⌘K)', 'Universal Search'),
                                                icon: const Icon(Icons.search_rounded, size: 20),
                                              ),
                                            ),
                                            destinations: tabs.map((t) {
                                              final meta = _tabMeta(t, l10n);
                                              return NavigationRailDestination(icon: Icon(meta.$1), label: Text(meta.$2));
                                            }).toList(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                if (navKind != AdaptiveNavKind.bottomBar) const VerticalDivider(width: 1),
                                Expanded(
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 180),
                                    switchInCurve: Curves.easeOutCubic,
                                    switchOutCurve: Curves.easeInCubic,
                                    child: KeyedSubtree(
                                      key: ValueKey(effectiveTab),
                                      child: _buildActivePage(effectiveTab, spec),
                                    ),
                                  ),
                                ),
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
                                    child: const Text('AD', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600)),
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
                                          fontWeight: FontWeight.w600,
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
                      if (_clipboardBannerText != null)
                        Positioned(
                          left: 12,
                          right: 12,
                          top: 10,
                          child: Material(
                            elevation: 6,
                            borderRadius: BorderRadius.circular(16),
                            color: Theme.of(context).colorScheme.primaryContainer,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              child: Row(
                                children: [
                                  const Icon(Icons.content_paste_go_rounded, size: 18, color: AppColors.primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '복사한 일정 감지: ${ClipboardScheduleDetector.previewSnippet(_clipboardBannerText!)}',
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      final text = _clipboardBannerText!;
                                      setState(() {
                                        _lastHandledClipboardFingerprint =
                                            ClipboardScheduleDetector.contentFingerprint(text);
                                        _clipboardBannerText = null;
                                      });
                                      _handleIncomingShare(
                                        SharedCapturePayload(
                                          text: text,
                                          source: 'clipboard',
                                          receivedAtMs: DateTime.now().millisecondsSinceEpoch,
                                        ),
                                      );
                                    },
                                    child: const Text('추출', style: TextStyle(fontWeight: FontWeight.w700)),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      setState(() {
                                        _lastHandledClipboardFingerprint =
                                            ClipboardScheduleDetector.contentFingerprint(_clipboardBannerText!);
                                        _clipboardBannerText = null;
                                      });
                                    },
                                    icon: const Icon(Icons.close_rounded, size: 16),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                floatingActionButton: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (navKind == AdaptiveNavKind.bottomBar) ...[
                      FloatingActionButton.small(
                        heroTag: 'fab_universal_search',
                        onPressed: () => _openUniversalSearch(context),
                        tooltip: l10n.t('통합 검색', 'Universal Search'),
                        child: const Icon(Icons.search_rounded),
                      ),
                      const SizedBox(height: 8),
                    ],
                    FloatingActionButton(
                      heroTag: 'fab_quick_add',
                      onPressed: () => _openQuickAddMenu(context, state.selectedDate),
                      tooltip: l10n.t('일정 · 할 일 · AI 빠른 등록', 'Quick Add Event / To-Do / AI'),
                      child: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                bottomNavigationBar: navKind == AdaptiveNavKind.bottomBar
                    ? _ScrollableBottomTabBar(
                        tabs: tabs,
                        activeTab: effectiveTab,
                        tabMeta: (t) {
                          final meta = _tabMeta(t, l10n);
                          final icon = t == _ShellTab.more ? Icons.more_horiz_rounded : meta.$1;
                          return (icon, meta.$2);
                        },
                        onSelect: (t) => setState(() => _activeTab = t),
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
  final List<_ShellTab> tabs;
  final _ShellTab activeTab;
  final (IconData, String, String) Function(_ShellTab) tabMeta;
  final ValueChanged<_ShellTab> onSelect;
  final VoidCallback onOpenSearch;
  const _DesktopSidebar({
    required this.tabs,
    required this.activeTab,
    required this.tabMeta,
    required this.onSelect,
    required this.onOpenSearch,
  });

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
                const Text('ShareCal', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onOpenSearch,
                icon: const Icon(Icons.search_rounded, size: 17),
                label: Text(l10n.t('통합 검색 (⌘K)', 'Search (⌘K)'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 12),
            ...tabs.map((tab) {
              final meta = tabMeta(tab);
              final active = activeTab == tab;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ListTile(
                  dense: true,
                  selected: active,
                  selectedTileColor: AppColors.primarySoft,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: Icon(meta.$1, color: active ? AppColors.primary : null),
                  title: Text(
                    meta.$3,
                    style: TextStyle(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: active ? AppColors.primary : null,
                    ),
                  ),
                  onTap: () => onSelect(tab),
                ),
              );
            }),
            const Divider(height: 24),
            Text(l10n.t('내 달력', 'My Calendars'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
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

/// 세로보기 전용 하단 탭바: 탭 수가 많아 칸이 넘치면 좌우 스와이프로 부드럽게 이동
class _ScrollableBottomTabBar extends StatelessWidget {
  final List<_ShellTab> tabs;
  final _ShellTab activeTab;
  final (IconData, String) Function(_ShellTab) tabMeta;
  final ValueChanged<_ShellTab> onSelect;

  const _ScrollableBottomTabBar({
    required this.tabs,
    required this.activeTab,
    required this.tabMeta,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surface,
      elevation: 3,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 66,
            child: LayoutBuilder(
              builder: (context, constraints) {
                const minItemWidth = 82.0;
                final needsScroll = tabs.length * minItemWidth > constraints.maxWidth;
                final itemWidth = needsScroll
                    ? minItemWidth
                    : (constraints.maxWidth / tabs.length);

                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: tabs.map((tab) {
                      final meta = tabMeta(tab);
                      final selected = tab == activeTab;
                      return SizedBox(
                        width: itemWidth,
                        height: 66,
                        child: InkWell(
                          onTap: () => onSelect(tab),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                decoration: BoxDecoration(
                                  color: selected ? AppColors.primarySoft : Colors.transparent,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Icon(
                                  meta.$1,
                                  size: 22,
                                  color: selected ? AppColors.primary : colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                meta.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: selected ? FontWeight.w600 : FontWeight.w600,
                                  color: selected ? AppColors.primary : colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
