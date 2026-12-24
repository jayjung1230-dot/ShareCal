import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/project_tracker_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

enum PomodoroPreset {
  standard25,
  exam50,
  light15,
}

extension PomodoroPresetSpec on PomodoroPreset {
  int get focusMinutes {
    switch (this) {
      case PomodoroPreset.standard25:
        return 25;
      case PomodoroPreset.exam50:
        return 50;
      case PomodoroPreset.light15:
        return 15;
    }
  }

  int get shortBreakMinutes {
    switch (this) {
      case PomodoroPreset.standard25:
        return 5;
      case PomodoroPreset.exam50:
        return 10;
      case PomodoroPreset.light15:
        return 3;
    }
  }

  int get longBreakMinutes => shortBreakMinutes * 3;

  String get labelKo {
    switch (this) {
      case PomodoroPreset.standard25:
        return '25분 기본';
      case PomodoroPreset.exam50:
        return '50분 수능·고3';
      case PomodoroPreset.light15:
        return '15분 루틴';
    }
  }

  String get labelEn {
    switch (this) {
      case PomodoroPreset.standard25:
        return '25m Focus';
      case PomodoroPreset.exam50:
        return '50m Exam';
      case PomodoroPreset.light15:
        return '15m Light';
    }
  }
}

enum PomodoroPhase { focus, shortBreak, longBreak }

class PomodoroState {
  final PomodoroPreset preset;
  final PomodoroPhase phase;
  final int totalSeconds;
  final int remainingSeconds;
  final bool isRunning;
  final int completedSessionsInCycle; // 0..4
  final String? activeProjectId;
  final String? activeItemId;
  final String? activeItemTitle;
  final int? lastCompletedMinutes;

  const PomodoroState({
    this.preset = PomodoroPreset.standard25,
    this.phase = PomodoroPhase.focus,
    this.totalSeconds = 25 * 60,
    this.remainingSeconds = 25 * 60,
    this.isRunning = false,
    this.completedSessionsInCycle = 0,
    this.activeProjectId,
    this.activeItemId,
    this.activeItemTitle,
    this.lastCompletedMinutes,
  });

  double get progress {
    if (totalSeconds <= 0) return 0.0;
    return ((totalSeconds - remainingSeconds) / totalSeconds).clamp(0.0, 1.0);
  }

  int get elapsedMinutes => ((totalSeconds - remainingSeconds) / 60).floor();

  String get formattedRemaining {
    final m = (remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (remainingSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  PomodoroState copyWith({
    PomodoroPreset? preset,
    PomodoroPhase? phase,
    int? totalSeconds,
    int? remainingSeconds,
    bool? isRunning,
    int? completedSessionsInCycle,
    String? activeProjectId,
    String? activeItemId,
    String? activeItemTitle,
    int? lastCompletedMinutes,
    bool clearLastCompleted = false,
  }) {
    return PomodoroState(
      preset: preset ?? this.preset,
      phase: phase ?? this.phase,
      totalSeconds: totalSeconds ?? this.totalSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      isRunning: isRunning ?? this.isRunning,
      completedSessionsInCycle: completedSessionsInCycle ?? this.completedSessionsInCycle,
      activeProjectId: activeProjectId ?? this.activeProjectId,
      activeItemId: activeItemId ?? this.activeItemId,
      activeItemTitle: activeItemTitle ?? this.activeItemTitle,
      lastCompletedMinutes: clearLastCompleted ? null : (lastCompletedMinutes ?? this.lastCompletedMinutes),
    );
  }
}

class PomodoroController extends StateNotifier<PomodoroState> {
  final Ref _ref;
  Timer? _timer;

  PomodoroController(this._ref) : super(const PomodoroState());

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  int _secondsFor(PomodoroPreset preset, PomodoroPhase phase) {
    switch (phase) {
      case PomodoroPhase.focus:
        return preset.focusMinutes * 60;
      case PomodoroPhase.shortBreak:
        return preset.shortBreakMinutes * 60;
      case PomodoroPhase.longBreak:
        return preset.longBreakMinutes * 60;
    }
  }

  void selectItem({
    required String projectId,
    required String itemId,
    required String itemTitle,
    bool autoStart = false,
  }) {
    final isSame = state.activeProjectId == projectId && state.activeItemId == itemId;
    if (!isSame) {
      _timer?.cancel();
      final sec = _secondsFor(state.preset, PomodoroPhase.focus);
      state = state.copyWith(
        phase: PomodoroPhase.focus,
        totalSeconds: sec,
        remainingSeconds: sec,
        isRunning: false,
        activeProjectId: projectId,
        activeItemId: itemId,
        activeItemTitle: itemTitle,
        clearLastCompleted: true,
      );
    } else {
      state = state.copyWith(activeItemTitle: itemTitle);
    }
    if (autoStart && !state.isRunning) {
      start();
    }
  }

  void selectPreset(PomodoroPreset preset) {
    _timer?.cancel();
    final sec = _secondsFor(preset, PomodoroPhase.focus);
    state = state.copyWith(
      preset: preset,
      phase: PomodoroPhase.focus,
      totalSeconds: sec,
      remainingSeconds: sec,
      isRunning: false,
      clearLastCompleted: true,
    );
  }

  void toggleStartPause() {
    if (state.isRunning) {
      pause();
    } else {
      start();
    }
  }

  void start() {
    if (state.isRunning) return;
    state = state.copyWith(isRunning: true, clearLastCompleted: true);
    _syncWidgetWithPomodoro();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void pause() {
    _timer?.cancel();
    state = state.copyWith(isRunning: false);
    _syncWidgetWithPomodoro();
  }

  void reset() {
    _timer?.cancel();
    final sec = _secondsFor(state.preset, state.phase);
    state = state.copyWith(
      totalSeconds: sec,
      remainingSeconds: sec,
      isRunning: false,
      clearLastCompleted: true,
    );
    _syncWidgetWithPomodoro();
  }

  void skipPhase() {
    _timer?.cancel();
    if (state.phase == PomodoroPhase.focus) {
      final nextPhase = state.completedSessionsInCycle >= 3
          ? PomodoroPhase.longBreak
          : PomodoroPhase.shortBreak;
      final sec = _secondsFor(state.preset, nextPhase);
      state = state.copyWith(
        phase: nextPhase,
        totalSeconds: sec,
        remainingSeconds: sec,
        isRunning: false,
      );
    } else {
      final sec = _secondsFor(state.preset, PomodoroPhase.focus);
      state = state.copyWith(
        phase: PomodoroPhase.focus,
        totalSeconds: sec,
        remainingSeconds: sec,
        isRunning: false,
        completedSessionsInCycle:
            state.phase == PomodoroPhase.longBreak ? 0 : state.completedSessionsInCycle,
      );
    }
  }

  void _tick() {
    if (state.remainingSeconds > 1) {
      state = state.copyWith(remainingSeconds: state.remainingSeconds - 1);
      if (state.remainingSeconds % 5 == 0) {
        _syncWidgetWithPomodoro();
      }
      return;
    }
    _onPhaseComplete();
  }

  void _syncWidgetWithPomodoro() {
    final appState = _ref.read(appStateProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayEvents = appState.visibleEvents
        .where((e) => !e.startDateOnly.isAfter(today) && !e.endDateOnly.isBefore(today))
        .toList();
    final activeTodos = appState.visibleTodos
        .where((t) => !t.isCompleted && !t.dueDateOnly.isAfter(today))
        .toList();
    final lines = <String>[
      ...todayEvents.take(4).map((e) {
        final t = e.isAllDay
            ? '종일'
            : '${e.startAt.hour.toString().padLeft(2, '0')}:${e.startAt.minute.toString().padLeft(2, '0')}';
        return '📅 [$t] ${e.title}';
      }),
      ...activeTodos.take(3).map((t) => '☑ ${t.title}'),
    ];
    final phaseIcon = state.phase == PomodoroPhase.focus ? '⏱' : '☕';
    final label = state.activeItemTitle ?? (state.phase == PomodoroPhase.focus ? '포모도로 집중' : '휴식');
    final pomoStatus = state.isRunning
        ? '$phaseIcon $label · ${state.formattedRemaining} 진행 중'
        : (state.remainingSeconds < state.totalSeconds
            ? '$phaseIcon $label · ${state.formattedRemaining} 일시정지'
            : '');

    NativePlatformBridge.updateHomeWidgetSnapshot(
      title: 'ShareCal · ${today.month}/${today.day}',
      summary: '오늘 일정 ${todayEvents.length}건 · 할 일 ${activeTodos.length}건',
      lines: lines.isEmpty ? const ['오늘 예정된 일정과 할 일이 없습니다.'] : lines,
      pomodoroStatus: pomoStatus,
      pomodoroRemaining: state.isRunning ? state.formattedRemaining : '',
      pomodoroRunning: state.isRunning,
    );
  }

  void _onPhaseComplete() {
    _timer?.cancel();
    if (state.phase == PomodoroPhase.focus) {
      final doneMin = state.preset.focusMinutes;
      if (state.activeProjectId != null && state.activeItemId != null) {
        _ref.read(appStateProvider.notifier).recordTrackerFocusSession(
              state.activeProjectId!,
              state.activeItemId!,
              DateTime.now(),
              addedMinutes: doneMin,
            );
      }
      final nextCount = (state.completedSessionsInCycle + 1).clamp(0, 4);
      final nextPhase = nextCount >= 4 ? PomodoroPhase.longBreak : PomodoroPhase.shortBreak;
      final nextSec = _secondsFor(state.preset, nextPhase);

      NativePlatformBridge.scheduleLocalNotification(
        id: 'pomodoro_done_${DateTime.now().millisecondsSinceEpoch}',
        title: '포모도로 집중 완료! ($doneMin분)',
        body: '${state.activeItemTitle ?? '학습 세션'} 완료 — 잠시 휴식하고 달성 여부를 체크해 보세요.',
        delaySeconds: 0.5,
      );

      state = state.copyWith(
        phase: nextPhase,
        totalSeconds: nextSec,
        remainingSeconds: nextSec,
        isRunning: false,
        completedSessionsInCycle: nextCount,
        lastCompletedMinutes: doneMin,
      );
    } else {
      final nextSec = _secondsFor(state.preset, PomodoroPhase.focus);
      NativePlatformBridge.scheduleLocalNotification(
        id: 'pomodoro_break_done_${DateTime.now().millisecondsSinceEpoch}',
        title: '휴식 종료 · 다음 집중 시작',
        body: '${state.activeItemTitle ?? '프로젝트'} 다음 세션을 시작할 준비가 되었습니다.',
        delaySeconds: 0.5,
      );
      state = state.copyWith(
        phase: PomodoroPhase.focus,
        totalSeconds: nextSec,
        remainingSeconds: nextSec,
        isRunning: false,
        completedSessionsInCycle:
            state.phase == PomodoroPhase.longBreak ? 0 : state.completedSessionsInCycle,
      );
    }
  }

  /// 세션 완료 후(또는 진행 중 조기 완료 시) 오늘 날짜 체크박스 자동 반영
  void markTodayStatus(TrackerCheckStatus status) {
    final projId = state.activeProjectId;
    final itemId = state.activeItemId;
    if (projId == null || itemId == null) return;
    final extraMin = state.phase == PomodoroPhase.focus && state.lastCompletedMinutes == null
        ? state.elapsedMinutes
        : 0;
    _ref.read(appStateProvider.notifier).recordTrackerFocusSession(
          projId,
          itemId,
          DateTime.now(),
          addedMinutes: extraMin,
          markStatus: status,
        );
    if (extraMin > 0) {
      reset();
    } else {
      state = state.copyWith(clearLastCompleted: true);
    }
  }
}

final pomodoroProvider = StateNotifierProvider<PomodoroController, PomodoroState>(
  (ref) => PomodoroController(ref),
);

/// 태블릿·데스크탑 우측 도킹 패널 및 모바일 모달 공용 포모도로 집중 타이머 카드
class PomodoroTimerPanel extends ConsumerWidget {
  final TrackerProject project;
  final bool inModal;

  const PomodoroTimerPanel({
    super.key,
    required this.project,
    this.inModal = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pState = ref.watch(pomodoroProvider);
    final controller = ref.read(pomodoroProvider.notifier);
    final l10n = AppL10n.of(context);
    final isBreak = pState.phase != PomodoroPhase.focus;
    final ringColor = isBreak ? AppColors.emerald : AppColors.primary;
    final todayTotalMin = project.totalFocusMinutesOn();

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              isBreak ? Icons.coffee_rounded : Icons.timer_rounded,
              color: ringColor,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.t('포모도로 집중 타이머', 'Pomodoro Focus Timer'),
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
              ),
            ),
            if (inModal)
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
          ],
        ),
        const SizedBox(height: 8),
        // 연결된 프로젝트 항목 배지
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: ringColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: ringColor.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Icon(project.category.icon, size: 15, color: ringColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  pState.activeItemTitle ??
                      l10n.t('좌측 항목의 ▶ 버튼을 눌러 집중할 항목을 선택하세요', 'Tap ▶ on an item to focus'),
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ringColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 프리셋 칩 (25분 기본 / 50분 수능·고3 / 15분 루틴)
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: PomodoroPreset.values.map((preset) {
            return ChoiceChip(
              selected: pState.preset == preset,
              showCheckmark: false,
              label: Text(l10n.t(preset.labelKo, preset.labelEn), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              onSelected: (_) => controller.selectPreset(preset),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),

        // 원형 프로그레스 링 + 카운트다운
        Center(
          child: SizedBox(
            width: 176,
            height: 176,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 176,
                  height: 176,
                  child: CircularProgressIndicator(
                    value: pState.progress,
                    strokeWidth: 10,
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    color: ringColor,
                    strokeCap: StrokeCap.round,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isBreak
                          ? l10n.t(pState.phase == PomodoroPhase.longBreak ? '긴 휴식' : '휴식 시간', 'Break')
                          : l10n.t('집중 시간', 'Focus'),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ringColor),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pState.formattedRemaining,
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 6),
                    // 4세션 인디케이터 점
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(4, (i) {
                        final filled = i < pState.completedSessionsInCycle;
                        return Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: filled ? ringColor : Colors.transparent,
                            border: Border.all(color: ringColor, width: 1.5),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 컨트롤 버튼
        Row(
          children: [
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: ringColor),
                onPressed: () {
                  if (pState.activeItemId == null && project.items.isNotEmpty) {
                    final first = project.items.first;
                    controller.selectItem(
                      projectId: project.id,
                      itemId: first.id,
                      itemTitle: first.title,
                      autoStart: true,
                    );
                  } else {
                    controller.toggleStartPause();
                  }
                },
                icon: Icon(pState.isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 20),
                label: Text(
                  pState.isRunning ? l10n.t('일시정지', 'Pause') : l10n.t('집중 시작', 'Start'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.outlined(
              style: AppButtonStyles.toolbarIcon,
              onPressed: controller.reset,
              tooltip: l10n.t('초기화', 'Reset'),
              icon: const Icon(Icons.replay_rounded, size: 18),
            ),
            const SizedBox(width: 4),
            IconButton.outlined(
              style: AppButtonStyles.toolbarIcon,
              onPressed: controller.skipPhase,
              tooltip: l10n.t('휴식/집중 전환', 'Switch Phase'),
              icon: const Icon(Icons.skip_next_rounded, size: 18),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 오늘 누적 집중 & 1탭 매트릭스 자동 체크 영역
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.emeraldSoft.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.emerald.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.local_fire_department_rounded, size: 16, color: AppColors.emerald),
                  const SizedBox(width: 4),
                  Text(
                    '${l10n.t('오늘 누적 집중', 'Today Focus')}: ${formatFocusMinutesKo(todayTotalMin)}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.emerald),
                  ),
                ],
              ),
              if (pState.lastCompletedMinutes != null) ...[
                const SizedBox(height: 4),
                Text(
                  l10n.t(
                    '방금 ${pState.lastCompletedMinutes}분 집중이 자동 기록되었습니다! 오늘 달성 상태를 선택하세요.',
                    '${pState.lastCompletedMinutes}m logged! Mark today\'s progress:',
                  ),
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ],
              if (pState.activeItemId != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primarySoft,
                          foregroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        onPressed: () {
                          controller.markTodayStatus(TrackerCheckStatus.done);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.t('오늘 완료(☑)로 기록되었습니다!', 'Marked Done (☑) for today!'))),
                          );
                        },
                        child: Text(l10n.t('☑ 오늘 완료', '☑ Done'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.amberSoft,
                          foregroundColor: AppColors.amberDark,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        onPressed: () {
                          controller.markTodayStatus(TrackerCheckStatus.partial);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.t('오늘 부분 달성(△)으로 기록되었습니다!', 'Marked Partial (△) for today!'))),
                          );
                        },
                        child: Text(l10n.t('△ 부분 달성', '△ Partial'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );

    if (inModal) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: content,
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: content,
      ),
    );
  }
}

/// 모바일/좁은 화면용 상단 미니 포모도로 바 (탭 시 집중 타이머 모달 열기)
class PomodoroMiniBar extends ConsumerWidget {
  final TrackerProject project;
  final VoidCallback onOpenModal;

  const PomodoroMiniBar({
    super.key,
    required this.project,
    required this.onOpenModal,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pState = ref.watch(pomodoroProvider);
    final controller = ref.read(pomodoroProvider.notifier);
    final l10n = AppL10n.of(context);
    final isBreak = pState.phase != PomodoroPhase.focus;
    final color = isBreak ? AppColors.emerald : AppColors.primary;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onOpenModal,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35), width: 1.2),
        ),
        child: Row(
          children: [
            Icon(isBreak ? Icons.coffee_rounded : Icons.timer_rounded, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pState.activeItemTitle ?? l10n.t('포모도로 집중 타이머', 'Pomodoro Focus Timer'),
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${pState.formattedRemaining} · ${l10n.t('오늘 누적', 'Today')} ${formatFocusMinutesKo(project.totalFocusMinutesOn())}',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () {
                if (pState.activeItemId == null && project.items.isNotEmpty) {
                  final first = project.items.first;
                  controller.selectItem(
                    projectId: project.id,
                    itemId: first.id,
                    itemTitle: first.title,
                    autoStart: true,
                  );
                } else {
                  controller.toggleStartPause();
                }
              },
              icon: Icon(pState.isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 16),
              label: Text(pState.isRunning ? l10n.t('정지', 'Pause') : l10n.t('시작', 'Start'), style: const TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.open_in_full_rounded, size: 16),
          ],
        ),
      ),
    );
  }
}
