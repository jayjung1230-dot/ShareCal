import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/calendar_engine/reverse_planner_engine.dart';
import '../../domain/models/project_tracker_models.dart';

/// D-Day 역산 플래너 모달 시트 — 생성된 프로젝트 ID를 반환 (취소 시 null)
Future<String?> showReversePlannerSheet(
  BuildContext context,
  WidgetRef ref, {
  String? initialTitle,
  DateTime? initialTargetDate,
  String? initialProfileId,
}) async {
  return showAdaptiveModal<String?>(
    context: context,
    maxWidth: 560,
    builder: (ctx) => _ReversePlannerSheetBody(
      initialTitle: initialTitle,
      initialTargetDate: initialTargetDate,
      initialProfileId: initialProfileId,
    ),
  );
}

class _ReversePlannerSheetBody extends ConsumerStatefulWidget {
  final String? initialTitle;
  final DateTime? initialTargetDate;
  final String? initialProfileId;

  const _ReversePlannerSheetBody({
    this.initialTitle,
    this.initialTargetDate,
    this.initialProfileId,
  });

  @override
  ConsumerState<_ReversePlannerSheetBody> createState() =>
      _ReversePlannerSheetBodyState();
}

class _ReversePlannerSheetBodyState
    extends ConsumerState<_ReversePlannerSheetBody> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _prefixCtrl;
  late final TextEditingController _customItemsCtrl;

  late DateTime _targetDate;
  TrackerCategory _category = TrackerCategory.study;
  String? _profileId;
  bool _useCustomList = false;
  int _totalUnits = 10;
  int _bufferDays = 1;
  bool _respectBusySchedule = true;
  final Set<int> _excludedWeekdays = {};

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _titleCtrl = TextEditingController(text: widget.initialTitle ?? '');
    _prefixCtrl = TextEditingController(text: '단원');
    _customItemsCtrl = TextEditingController();
    _targetDate = widget.initialTargetDate != null
        ? DateTime(
            widget.initialTargetDate!.year,
            widget.initialTargetDate!.month,
            widget.initialTargetDate!.day,
          )
        : today.add(const Duration(days: 14));
    _profileId = widget.initialProfileId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _prefixCtrl.dispose();
    _customItemsCtrl.dispose();
    super.dispose();
  }

  ReversePlanDraft _buildDraft(AppState state) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final customList = _useCustomList
        ? _customItemsCtrl.text
            .split(RegExp(r'[\n,]'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    final input = ReversePlanInput(
      title: _titleCtrl.text.trim().isEmpty ? 'D-Day 역산 플랜' : _titleCtrl.text.trim(),
      targetDate: _targetDate,
      startDate: today,
      category: _category,
      profileId: _profileId,
      unitPrefix: _prefixCtrl.text.trim(),
      totalUnits: _totalUnits,
      customItems: customList,
      bufferDays: _bufferDays,
      excludedWeekdays: Set<int>.from(_excludedWeekdays),
      respectBusySchedule: _respectBusySchedule,
      colorValue: AppColors.primary.toARGB32(),
    );

    return ReversePlannerEngine.generateDraft(
      input: input,
      existingEvents: state.visibleEvents,
      activeTimetables: state.activeTimetables,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(appStateProvider);
    final draft = _buildDraft(state);
    const weekdayLabels = ['월', '화', '수', '목', '금', '토', '일'];
    final activeSlots = draft.days.where((d) => d.assignedTitles.isNotEmpty).toList();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_graph_rounded, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('D-Day 역산 플래너', 'D-Day Reverse Planner'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              l10n.t(
                '목표일까지 남은 기간과 기존 일정·시간표 바쁨도를 분석해 분량을 자동 배분합니다.',
                'Automatically distributes tasks across remaining days based on your busy schedule.',
              ),
              style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
            ),
            const SizedBox(height: 14),

            // 1) 목표 제목 & D-Day 선택
            TextField(
              controller: _titleCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l10n.t('목표 이름 (예: 중간고사 수학, 발표 준비)', 'Goal Title'),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _targetDate,
                        firstDate: DateTime.now().subtract(const Duration(days: 7)),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null && mounted) {
                        setState(() => _targetDate = picked);
                      }
                    },
                    icon: const Icon(Icons.flag_rounded, size: 16),
                    label: Text(
                      'D-Day: ${_targetDate.year}.${_targetDate.month}.${_targetDate.day}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  borderRadius: AppRadius.dropdownBorder,
                  value: _bufferDays,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('버퍼 없음')),
                    DropdownMenuItem(value: 1, child: Text('D-1 예비일')),
                    DropdownMenuItem(value: 2, child: Text('D-2 예비일')),
                    DropdownMenuItem(value: 3, child: Text('D-3 예비일')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _bufferDays = v);
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 2) 유형 + 프로필
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: TrackerCategory.values.map((c) {
                return ChoiceChip(
                  avatar: Icon(c.icon, size: 15),
                  label: Text(l10n.t(c.labelKo, c.labelEn)),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                );
              }).toList(),
            ),
            if (state.timetableProfiles.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                borderRadius: AppRadius.dropdownBorder,
                key: ValueKey('rev_prof_${_profileId ?? 'all'}'),
                initialValue: state.timetableProfiles.any((p) => p.id == _profileId)
                    ? _profileId
                    : null,
                decoration: InputDecoration(
                  labelText: l10n.t('대상 프로필 (시간표 바쁨도 연동)', 'Profile'),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.t('전체 / 개인', 'All / Personal')),
                  ),
                  ...state.timetableProfiles.map(
                    (p) => DropdownMenuItem<String?>(
                      value: p.id,
                      child: Text(p.displayLabel),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _profileId = v),
              ),
            ],
            const SizedBox(height: 12),

            // 3) 분량 입력 모드 (수량 vs 직접 목록)
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text(l10n.t('수량 자동 분할', 'Auto Split')),
                  icon: const Icon(Icons.format_list_numbered_rounded, size: 16),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(l10n.t('항목 직접 입력', 'Custom List')),
                  icon: const Icon(Icons.edit_note_rounded, size: 16),
                ),
              ],
              selected: {_useCustomList},
              onSelectionChanged: (s) => setState(() => _useCustomList = s.first),
            ),
            const SizedBox(height: 10),
            if (!_useCustomList)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _prefixCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: l10n.t('단위 이름 (예: 단원, 강)', 'Unit Prefix'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton.outlined(
                        style: AppButtonStyles.toolbarIcon,
                        onPressed: _totalUnits > 1
                            ? () => setState(() => _totalUnits--)
                            : null,
                        icon: const Icon(Icons.remove_rounded, size: 16),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '$_totalUnits개',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      IconButton.outlined(
                        style: AppButtonStyles.toolbarIcon,
                        onPressed: _totalUnits < 60
                            ? () => setState(() => _totalUnits++)
                            : null,
                        icon: const Icon(Icons.add_rounded, size: 16),
                      ),
                    ],
                  ),
                ],
              )
            else
              TextField(
                controller: _customItemsCtrl,
                maxLines: 3,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: l10n.t('항목 목록 (쉼표 또는 줄바꿈 구분)', 'Items (comma or newline)'),
                  hintText: '자료조사, 목차 구성, 초안 작성, 슬라이드 제작, 리허설',
                ),
              ),

            const SizedBox(height: 12),
            // 4) 휴식 요일 제외 & 바쁨도 반영
            Text(
              l10n.t('쉬는 요일 제외 (선택)', 'Exclude Rest Days'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: List.generate(7, (idx) {
                final wd = idx + 1;
                final excluded = _excludedWeekdays.contains(wd);
                return FilterChip(
                  label: Text(weekdayLabels[idx]),
                  selected: excluded,
                  onSelected: (v) {
                    setState(() {
                      if (v) {
                        _excludedWeekdays.add(wd);
                      } else {
                        _excludedWeekdays.remove(wd);
                      }
                    });
                  },
                );
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                l10n.t('기존 일정·시간표 바쁨도 반영', 'Weight by Existing Schedule'),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                l10n.t('일정이 적은 날에 더 많은 분량을 자동 배정합니다.', 'Assigns more tasks to freer days.'),
                style: const TextStyle(fontSize: 11.5),
              ),
              value: _respectBusySchedule,
              onChanged: (v) => setState(() => _respectBusySchedule = v),
            ),

            // 5) 경고 배너 (빡빡함/폴백)
            if (draft.overloadWarning != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.amberSoft.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.amber.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: AppColors.amber, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        draft.overloadWarning!,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),

            // 6) 배분 미리보기
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '배분 미리보기 · 총 ${draft.totalItemCount}개 (${activeSlots.length}일 배치)',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                  ),
                  const SizedBox(height: 8),
                  ...activeSlots.take(8).map((slot) {
                    final wdStr = weekdayLabels[slot.date.weekday - 1];
                    final badgeColor = slot.busyScore <= 2
                        ? AppColors.emerald
                        : (slot.busyScore <= 5 ? AppColors.amber : AppColors.coral);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 72,
                            child: Text(
                              '${slot.date.month}/${slot.date.day}($wdStr)',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              slot.busyLevelKo,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: badgeColor,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              slot.assignedTitles.join(', '),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  if (activeSlots.length > 8)
                    Text(
                      '... 외 ${activeSlots.length - 8}일 더 배정됨',
                      style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.t('취소', 'Cancel')),
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      final notifier = ref.read(appStateProvider.notifier);
                      final nowMs = DateTime.now().millisecondsSinceEpoch;
                      final project = draft.toTrackerProject(
                        id: '',
                        updatedAtMs: nowMs,
                      );
                      final createdId = notifier.saveTrackerProject(project);
                      if (!state.enableTrackerTab) {
                        notifier.setEnableTrackerTab(true);
                      }
                      Navigator.of(context).pop(createdId);
                    },
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(l10n.t('역산 플랜 생성 (${draft.totalItemCount}개)', 'Create Plan')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
