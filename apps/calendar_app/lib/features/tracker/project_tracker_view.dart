import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/profile_models.dart';
import '../../domain/models/project_tracker_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';
import 'pomodoro_timer_panel.dart';
import 'project_achievement_card_dialog.dart';
import 'reverse_planner_sheet.dart';

const List<int> _kTrackerColorPalette = [
  0xFF2F6F55, // Indigo
  0xFF059669, // Emerald
  0xFF3B6B8C, // Sky
  0xFFD97706, // Amber
  0xFF7D6B5D, // Violet
  0xFFE11D48, // Coral
  0xFF0D9488, // Teal
  0xFFEA580C, // Orange
];

const List<String> _kTrackerWeekdayKo = ['월', '화', '수', '목', '금', '토', '일'];
const List<String> _kTrackerWeekdayEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class ProjectTrackerTabView extends ConsumerStatefulWidget {
  const ProjectTrackerTabView({super.key});

  @override
  ConsumerState<ProjectTrackerTabView> createState() => _ProjectTrackerTabViewState();
}

class _ProjectTrackerTabViewState extends ConsumerState<ProjectTrackerTabView> {
  String? _selectedProjectId;
  String? _profileFilterId; // null이면 전체
  bool _showArchived = false;
  late DateTime _windowStart;
  int _windowDays = 7;
  final GlobalKey _captureKey = GlobalKey();
  bool _isSharing = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // 이번 주 월요일 기준 또는 오늘-2일 기준으로 자연스럽게 보이도록 오늘-2일로 시작
    _windowStart = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 2));
  }

  Future<void> _shareAsPng(BuildContext context, TrackerProject project) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    final l10n = AppL10n.of(context);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      final boundary = _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      Uint8List? pngBytes;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 2.2);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        pngBytes = byteData?.buffer.asUint8List();
      }
      final pct = (project.overallProgress() * 100).round();
      final summary = '[ShareCal] ${project.title} (${project.dDayLabel()} · 달성률 $pct%)';
      final shared = await NativePlatformBridge.openNativeShareSheet(summary, imageBytes: pngBytes);
      if (context.mounted && !shared) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.t('프로젝트 요약이 클립보드에 복사되었습니다.', 'Project summary copied.'))),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.t('이미지 공유 중 오류가 발생했습니다.', 'Failed to share image.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _openQuickProfileDialog(
    BuildContext context, {
    FamilyProfile? existing,
  }) async {
    final l10n = AppL10n.of(context);
    final notifier = ref.read(appStateProvider.notifier);
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final subCtrl = TextEditingController(text: existing?.subtitle ?? '');
    var colorVal = existing?.colorValue ??
        _kTrackerColorPalette[
            ref.read(appStateProvider).timetableProfiles.length % _kTrackerColorPalette.length];

    try {
      await showAdaptiveModal<void>(
        context: context,
        maxWidth: 420,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    existing == null
                        ? l10n.t('공용 가족 · 본인 프로필 추가', 'Add Shared Family / Personal Profile')
                        : l10n.t('공용 가족 · 본인 프로필 수정', 'Edit Shared Family / Personal Profile'),
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    autofocus: existing == null,
                    decoration: InputDecoration(labelText: l10n.t('이름 (예: 첫째, 둘째, 나)', 'Name')),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: subCtrl,
                    decoration: InputDecoration(labelText: l10n.t('메모 (예: 고3, 중2, 직장인)', 'Subtitle')),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _kTrackerColorPalette.map((c) {
                      final selected = c == colorVal;
                      return InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => setModalState(() => colorVal = c),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: selected ? Border.all(color: Theme.of(ctx).colorScheme.onSurface, width: 2.2) : null,
                          ),
                          child: selected ? const Icon(Icons.check_rounded, color: Colors.white, size: 14) : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (existing != null)
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: AppColors.coral),
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                              context: ctx,
                              builder: (dCtx) => AlertDialog(
                                title: Text(
                                  l10n.t('프로필 삭제', 'Delete Profile'),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                content: Text(
                                  l10n.t(
                                    '"${existing.displayLabel}" 프로필을 삭제하시겠습니까?\n연결된 시간표는 함께 삭제되며, 기존 프로젝트는 \'개인/공용(미지정)\'으로 안전하게 유지됩니다.',
                                    'Delete "${existing.displayLabel}"?\nLinked timetables will be removed, while projects remain safely under Personal/Shared.',
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(dCtx).pop(false),
                                    child: Text(l10n.t('취소', 'Cancel')),
                                  ),
                                  FilledButton(
                                    style: AppButtonStyles.dangerFilled,
                                    onPressed: () => Navigator.of(dCtx).pop(true),
                                    child: Text(l10n.t('삭제', 'Delete')),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true) {
                              notifier.deleteTimetableProfile(existing.id);
                              if (mounted && _profileFilterId == existing.id) {
                                setState(() => _profileFilterId = null);
                              }
                              if (ctx.mounted) Navigator.of(ctx).pop();
                            }
                          },
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: Text(l10n.t('삭제', 'Delete')),
                        ),
                      const Spacer(),
                      TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.t('취소', 'Cancel'))),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () {
                          final name = nameCtrl.text.trim();
                          if (name.isEmpty) return;
                          final id = notifier.saveTimetableProfile(
                            FamilyProfile(
                              id: existing?.id ?? '',
                              name: name,
                              subtitle: subCtrl.text.trim(),
                              schoolLevel: existing?.schoolLevel ?? SchoolLevel.elementary,
                              colorValue: colorVal,
                              updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                            ),
                          );
                          setState(() => _profileFilterId = id);
                          Navigator.of(ctx).pop();
                        },
                        child: Text(l10n.t('저장', 'Save')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      nameCtrl.dispose();
      subCtrl.dispose();
    }
  }

  Future<void> _openProjectDialog(BuildContext context, {TrackerProject? existing}) async {
    final l10n = AppL10n.of(context);
    final state = ref.read(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    var category = existing?.category ?? TrackerCategory.study;
    var startDate = existing?.startDateOnly ?? today;
    var endDate = existing?.endDateOnly ?? today.add(const Duration(days: 20));
    var targetDate = existing?.targetDate ?? endDate;
    String? profileId = existing?.profileId ?? _profileFilterId;

    try {
      await showAdaptiveModal<void>(
        context: context,
        maxWidth: 500,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    existing == null
                        ? l10n.t('새 학습 · 루틴 프로젝트 만들기', 'New Study / Routine Project')
                        : l10n.t('프로젝트 수정', 'Edit Project'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleCtrl,
                    autofocus: existing == null,
                    decoration: InputDecoration(
                      labelText: l10n.t('프로젝트 이름 (예: 기말고사 대비, 30일 러닝 루틴)', 'Project Title'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(l10n.t('프로젝트 유형', 'Category'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: TrackerCategory.values.map((c) {
                      return ChoiceChip(
                        avatar: Icon(c.icon, size: 15),
                        label: Text(l10n.t(c.labelKo, c.labelEn)),
                        selected: category == c,
                        onSelected: (_) => setModalState(() => category = c),
                      );
                    }).toList(),
                  ),
                  if (state.timetableProfiles.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      borderRadius: AppRadius.dropdownBorder,
                      initialValue: state.timetableProfiles.any((p) => p.id == profileId) ? profileId : null,
                      decoration: InputDecoration(labelText: l10n.t('대상 프로필 (선택)', 'Profile (Optional)')),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(l10n.t('개인 / 공용 (미지정)', 'Personal / Shared')),
                        ),
                        ...state.timetableProfiles.map(
                          (p) => DropdownMenuItem<String?>(
                            value: p.id,
                            child: Text(p.displayLabel),
                          ),
                        ),
                      ],
                      onChanged: (v) => setModalState(() => profileId = v),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: startDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setModalState(() {
                                startDate = picked;
                                if (endDate.isBefore(startDate)) {
                                  endDate = startDate.add(const Duration(days: 14));
                                }
                              });
                            }
                          },
                          icon: const Icon(Icons.date_range_rounded, size: 16),
                          label: Text('${l10n.t('시작', 'Start')}: ${startDate.month}/${startDate.day}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: endDate.isBefore(startDate) ? startDate : endDate,
                              firstDate: startDate,
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setModalState(() {
                                endDate = picked;
                                targetDate = picked;
                              });
                            }
                          },
                          icon: const Icon(Icons.event_available_rounded, size: 16),
                          label: Text('${l10n.t('종료', 'End')}: ${endDate.month}/${endDate.day}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (existing != null) ...[
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: AppColors.coral),
                          onPressed: () {
                            notifier.deleteTrackerProject(existing.id);
                            if (_selectedProjectId == existing.id) {
                              setState(() => _selectedProjectId = null);
                            }
                            Navigator.of(ctx).pop();
                          },
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: Text(l10n.t('삭제', 'Delete')),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            notifier.toggleArchiveTrackerProject(existing.id, !existing.isArchived);
                            Navigator.of(ctx).pop();
                          },
                          icon: Icon(existing.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined, size: 18),
                          label: Text(existing.isArchived ? l10n.t('복원', 'Unarchive') : l10n.t('보관', 'Archive')),
                        ),
                      ],
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(l10n.t('취소', 'Cancel')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () {
                          final title = titleCtrl.text.trim();
                          if (title.isEmpty) return;
                          final savedId = notifier.saveTrackerProject(
                            TrackerProject(
                              id: existing?.id ?? '',
                              profileId: profileId,
                              title: title,
                              category: category,
                              startDate: startDate,
                              endDate: endDate,
                              targetDate: targetDate,
                              items: existing?.items ?? const [],
                              isArchived: existing?.isArchived ?? false,
                              updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                            ),
                          );
                          setState(() {
                            _selectedProjectId = savedId;
                            _windowStart = startDate;
                          });
                          Navigator.of(ctx).pop();
                        },
                        child: Text(l10n.t('저장', 'Save')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    } finally {
      titleCtrl.dispose();
    }
  }

  Future<void> _openTaskItemDialog(
    BuildContext context, {
    required TrackerProject project,
    TrackerTaskItem? existing,
  }) async {
    final l10n = AppL10n.of(context);
    final notifier = ref.read(appStateProvider.notifier);

    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    var startDate = existing?.startDateOnly ?? project.startDateOnly;
    var endDate = existing?.endDateOnly ?? project.endDateOnly;
    var weekdays = Set<int>.from(existing?.repeatWeekdays ?? const {1, 2, 3, 4, 5, 6, 7});
    var colorVal = existing?.colorValue ??
        _kTrackerColorPalette[project.items.length % _kTrackerColorPalette.length];

    try {
      await showAdaptiveModal<void>(
        context: context,
        maxWidth: 500,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    existing == null
                        ? l10n.t('${project.category.itemNounKo} 추가', 'Add Tracked Item')
                        : l10n.t('항목 수정', 'Edit Tracked Item'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleCtrl,
                    autofocus: existing == null,
                    decoration: InputDecoration(
                      labelText: l10n.t('항목 이름 (예: 수학 기출 1회독, 러닝 30분)', 'Item Title'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(l10n.t('진행 기간 (날짜 기준)', 'Active Date Range'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: startDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setModalState(() {
                                startDate = picked;
                                if (endDate.isBefore(startDate)) endDate = startDate;
                              });
                            }
                          },
                          icon: const Icon(Icons.date_range_rounded, size: 16),
                          label: Text('${l10n.t('부터', 'From')}: ${startDate.month}/${startDate.day}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: endDate.isBefore(startDate) ? startDate : endDate,
                              firstDate: startDate,
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setModalState(() => endDate = picked);
                            }
                          },
                          icon: const Icon(Icons.event_rounded, size: 16),
                          label: Text('${l10n.t('까지', 'To')}: ${endDate.month}/${endDate.day}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(l10n.t('반복 요일', 'Repeat Days'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      TextButton(
                        onPressed: () => setModalState(() => weekdays = {1, 2, 3, 4, 5, 6, 7}),
                        child: Text(l10n.t('매일', 'Daily'), style: const TextStyle(fontSize: 12)),
                      ),
                      TextButton(
                        onPressed: () => setModalState(() => weekdays = {1, 2, 3, 4, 5}),
                        child: Text(l10n.t('평일', 'Weekdays'), style: const TextStyle(fontSize: 12)),
                      ),
                      TextButton(
                        onPressed: () => setModalState(() => weekdays = {6, 7}),
                        child: Text(l10n.t('주말', 'Weekend'), style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: List.generate(7, (i) {
                      final wd = i + 1;
                      final selected = weekdays.contains(wd);
                      return FilterChip(
                        selected: selected,
                        showCheckmark: false,
                        label: Text(l10n.t(_kTrackerWeekdayKo[i], _kTrackerWeekdayEn[i])),
                        onSelected: (v) {
                          setModalState(() {
                            if (v) {
                              weekdays.add(wd);
                            } else if (weekdays.length > 1) {
                              weekdays.remove(wd);
                            }
                          });
                        },
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _kTrackerColorPalette.map((c) {
                      final selected = c == colorVal;
                      return InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => setModalState(() => colorVal = c),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: selected ? Border.all(color: Theme.of(ctx).colorScheme.onSurface, width: 2.2) : null,
                          ),
                          child: selected ? const Icon(Icons.check_rounded, color: Colors.white, size: 14) : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (existing != null)
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: AppColors.coral),
                          onPressed: () {
                            notifier.deleteTrackerTaskItem(project.id, existing.id);
                            Navigator.of(ctx).pop();
                          },
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: Text(l10n.t('삭제', 'Delete')),
                        ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(l10n.t('취소', 'Cancel')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () {
                          final title = titleCtrl.text.trim();
                          if (title.isEmpty) return;
                          notifier.upsertTrackerTaskItem(
                            project.id,
                            TrackerTaskItem(
                              id: existing?.id ?? '',
                              title: title,
                              startDate: startDate,
                              endDate: endDate,
                              repeatWeekdays: weekdays,
                              colorValue: colorVal,
                              records: existing?.records ?? const {},
                            ),
                          );
                          Navigator.of(ctx).pop();
                        },
                        child: Text(l10n.t('저장', 'Save')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    } finally {
      titleCtrl.dispose();
    }
  }

  /// 셀 길게 누르기 시 3단계 상태 직접 선택 + 간단 메모 기록 모달
  Future<void> _openCellDetailDialog(
    BuildContext context, {
    required TrackerProject project,
    required TrackerTaskItem item,
    required DateTime date,
  }) async {
    final l10n = AppL10n.of(context);
    final notifier = ref.read(appStateProvider.notifier);
    final record = item.recordOn(date);
    var status = record.status;
    final noteCtrl = TextEditingController(text: record.note ?? '');

    try {
      await showAdaptiveModal<void>(
        context: context,
        maxWidth: 420,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item.title} · ${date.month}/${date.day}(${_kTrackerWeekdayKo[date.weekday - 1]})',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<TrackerCheckStatus>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: TrackerCheckStatus.none,
                        label: Text(l10n.t('미완료', 'None')),
                      ),
                      ButtonSegment(
                        value: TrackerCheckStatus.partial,
                        label: Text(l10n.t('△ 부분', 'Partial')),
                      ),
                      ButtonSegment(
                        value: TrackerCheckStatus.done,
                        label: Text(l10n.t('☑ 완료', 'Done')),
                      ),
                    ],
                    selected: {status},
                    onSelectionChanged: (s) => setModalState(() => status = s.first),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.t('진행 메모 (예: 3단원 완료, 20분만 진행)', 'Progress Note (Optional)'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(l10n.t('취소', 'Cancel')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () {
                          final note = noteCtrl.text.trim();
                          notifier.setTrackerDayRecord(
                            project.id,
                            item.id,
                            date,
                            status: status,
                            note: note,
                            clearNote: note.isEmpty,
                          );
                          Navigator.of(ctx).pop();
                        },
                        child: Text(l10n.t('저장', 'Save')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    } finally {
      noteCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);
    final profiles = state.timetableProfiles;

    final filteredProjects = state.trackerProjects.where((p) {
      if (!_showArchived && p.isArchived) return false;
      if (_profileFilterId != null && p.profileId != _profileFilterId) return false;
      return true;
    }).toList();

    final selectedProject = filteredProjects.where((p) => p.id == _selectedProjectId).firstOrNull ??
        (filteredProjects.isNotEmpty ? filteredProjects.first : null);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 720;
        final showDockedPomodoro = constraints.maxWidth >= 980;

        if (state.trackerProjects.isEmpty) {
          return _buildEmptyState(context, l10n, notifier);
        }

        return Column(
          children: [
            // 상단 툴바
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(isCompact ? 12 : 20, 12, isCompact ? 12 : 20, 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.checklist_rtl_rounded, color: AppColors.primary, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.t('학습 · 루틴 프로젝트 트래커', 'Study & Routine Project Tracker'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      OutlinedButton.icon(
                        style: AppButtonStyles.toolbarOutlined,
                        onPressed: () async {
                          final createdId = await showReversePlannerSheet(
                            context,
                            ref,
                            initialProfileId: _profileFilterId,
                          );
                          if (createdId != null && mounted) {
                            setState(() => _selectedProjectId = createdId);
                          }
                        },
                        icon: const Icon(Icons.auto_graph_rounded, size: 16),
                        label: Text(l10n.t('역산 플래너', 'Reverse Plan')),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.tonalIcon(
                        style: AppButtonStyles.toolbarFilled,
                        onPressed: () => _openProjectDialog(context),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: Text(l10n.t('새 프로젝트', 'New Project')),
                      ),
                      if (selectedProject != null) ...[
                        const SizedBox(width: 6),
                        OutlinedButton.icon(
                          style: AppButtonStyles.toolbarOutlined,
                          onPressed: () => showProjectAchievementCardDialog(context, project: selectedProject),
                          icon: const Icon(Icons.emoji_events_outlined, size: 16),
                          label: Text(l10n.t('성과 카드', 'Report Card')),
                        ),
                        const SizedBox(width: 6),
                        FilledButton.icon(
                          style: AppButtonStyles.toolbarFilled,
                          onPressed: _isSharing ? null : () => _shareAsPng(context, selectedProject),
                          icon: _isSharing
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.share_rounded, size: 15),
                          label: Text(l10n.t('공유', 'Share')),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (filteredProjects.isNotEmpty)
                        SizedBox(
                          width: isCompact ? 240 : 300,
                          child: DropdownButtonFormField<String>(
                            borderRadius: AppRadius.dropdownBorder,
                            key: ValueKey('tracker_proj_dd_${selectedProject?.id}'),
                            initialValue: selectedProject?.id,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: l10n.t('프로젝트 선택 (보관함 포함)', 'Select Project'),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            items: filteredProjects.map((p) {
                              final archTag = p.isArchived ? '[보관] ' : '';
                              return DropdownMenuItem(
                                value: p.id,
                                child: Text(
                                  '$archTag${p.title} (${p.dDayLabel()})',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                ),
                              );
                            }).toList(),
                            onChanged: (id) {
                              if (id != null) setState(() => _selectedProjectId = id);
                            },
                          ),
                        ),
                      if (selectedProject != null)
                        OutlinedButton.icon(
                          style: AppButtonStyles.toolbarOutlined,
                          onPressed: () => _openProjectDialog(context, existing: selectedProject),
                          icon: const Icon(Icons.settings_outlined, size: 16),
                          label: Text(l10n.t('프로젝트 관리', 'Manage')),
                        ),
                      if (_showArchived)
                        FilledButton.tonalIcon(
                          style: AppButtonStyles.toolbarFilled,
                          onPressed: () => setState(() => _showArchived = false),
                          icon: const Icon(Icons.inventory_2_rounded, size: 15),
                          label: Text(l10n.t('보관함 보기', 'Show Archived')),
                        )
                      else
                        OutlinedButton.icon(
                          style: AppButtonStyles.toolbarOutlined,
                          onPressed: () => setState(() => _showArchived = true),
                          icon: const Icon(Icons.inventory_2_outlined, size: 15),
                          label: Text(l10n.t('보관함 보기', 'Show Archived')),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          selected: _profileFilterId == null,
                          label: Text(l10n.t('전체 프로필', 'All Profiles')),
                          onSelected: (_) => setState(() => _profileFilterId = null),
                        ),
                        const SizedBox(width: 6),
                        ...profiles.map(
                          (p) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onLongPress: () => _openQuickProfileDialog(context, existing: p),
                              child: InputChip(
                                selected: _profileFilterId == p.id,
                                showCheckmark: false,
                                avatar: CircleAvatar(radius: 6, backgroundColor: p.color),
                                label: Text(p.displayLabel),
                                onSelected: (_) => setState(() => _profileFilterId = p.id),
                                deleteIcon: const Icon(Icons.edit_outlined, size: 15),
                                deleteButtonTooltipMessage: l10n.t('프로필 수정 · 삭제', 'Edit / Delete Profile'),
                                onDeleted: () => _openQuickProfileDialog(context, existing: p),
                              ),
                            ),
                          ),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                          label: Text(l10n.t('프로필 추가', 'Add Profile')),
                          onPressed: () => _openQuickProfileDialog(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 본문 영역
            Expanded(
              child: selectedProject == null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(l10n.t('해당 조건에 맞는 프로젝트가 없습니다.', 'No matching projects.')),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.icon(
                                onPressed: () => _openProjectDialog(context),
                                icon: const Icon(Icons.add_rounded),
                                label: Text(l10n.t('새 프로젝트 만들기', 'Create Project')),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final createdId = await showReversePlannerSheet(
                                    context,
                                    ref,
                                    initialProfileId: _profileFilterId,
                                  );
                                  if (createdId != null && mounted) {
                                    setState(() => _selectedProjectId = createdId);
                                  }
                                },
                                icon: const Icon(Icons.auto_graph_rounded),
                                label: Text(l10n.t('D-Day 역산 플래너', 'D-Day Reverse Plan')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
                      padding: EdgeInsets.all(isCompact ? 12 : 20),
                      child: showDockedPomodoro
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: RepaintBoundary(
                                    key: _captureKey,
                                    child: Container(
                                      color: Theme.of(context).scaffoldBackgroundColor,
                                      child: _buildProjectMatrixContent(
                                        context,
                                        l10n: l10n,
                                        project: selectedProject,
                                        profiles: profiles,
                                        isCompact: isCompact,
                                        showDockedPomodoro: showDockedPomodoro,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                SizedBox(
                                  width: 332,
                                  child: PomodoroTimerPanel(project: selectedProject),
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                PomodoroMiniBar(
                                  project: selectedProject,
                                  onOpenModal: () => showAdaptiveModal<void>(
                                    context: context,
                                    maxWidth: 460,
                                    builder: (_) => PomodoroTimerPanel(
                                      project: selectedProject,
                                      inModal: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                RepaintBoundary(
                                  key: _captureKey,
                                  child: Container(
                                    color: Theme.of(context).scaffoldBackgroundColor,
                                    child: _buildProjectMatrixContent(
                                      context,
                                      l10n: l10n,
                                      project: selectedProject,
                                      profiles: profiles,
                                      isCompact: isCompact,
                                      showDockedPomodoro: showDockedPomodoro,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context, AppL10n l10n, AppStateNotifier notifier) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(Icons.checklist_rtl_rounded, color: AppColors.primary, size: 34),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.t('학습 · 루틴 프로젝트 매니저', 'Study & Routine Project Manager'),
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.t(
                      '시험 공부, 자격증, 운동, 독서 등 날짜 기준으로 반복 계획을 세우고\n매일의 달성 여부를 3단계(☑ 완료 · △ 부분 · ☐ 미완료)로 관리하세요.',
                      'Plan date-based study or habit routines and track daily progress with 3-state checkboxes (Done / Partial / None).',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13.5, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.45),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _openProjectDialog(context),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(l10n.t('첫 프로젝트 만들기', 'Create First Project')),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        notifier.loadSampleTrackerProjects();
                        setState(() => _selectedProjectId = 'trk_sample_study');
                      },
                      icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
                      label: Text(l10n.t('예시 프로젝트 (기말고사 · 건강루틴) 불러오기', 'Load Sample Projects')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProjectMatrixContent(
    BuildContext context, {
    required AppL10n l10n,
    required TrackerProject project,
    required List<FamilyProfile> profiles,
    required bool isCompact,
    required bool showDockedPomodoro,
  }) {
    final notifier = ref.read(appStateProvider.notifier);
    final pomodoroState = ref.watch(pomodoroProvider);
    final pomodoroCtrl = ref.read(pomodoroProvider.notifier);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final progress = project.overallProgress(referenceDate: today);
    final pct = (progress * 100).round();
    final linkedProfile = profiles.where((p) => p.id == project.profileId).firstOrNull;
    final borderColor = Theme.of(context).colorScheme.outline.withValues(alpha: 0.45);

    final dates = List.generate(
      _windowDays,
      (i) => DateTime(_windowStart.year, _windowStart.month, _windowStart.day + i),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 프로젝트 요약 카드 (D-Day + 전체 달성률 + 항목 추가)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(project.category.icon, size: 14, color: AppColors.primary),
                          const SizedBox(width: 4),
                          Text(
                            l10n.t(project.category.labelKo, project.category.labelEn),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.primary),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.coralSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        project.dDayLabel(referenceDate: today),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.coral),
                      ),
                    ),
                    if (linkedProfile != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: linkedProfile.color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          linkedProfile.displayLabel,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: linkedProfile.color),
                        ),
                      ),
                    Text(
                      '${project.startDateOnly.month}/${project.startDateOnly.day}~${project.endDateOnly.month}/${project.endDateOnly.day}',
                      style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                l10n.t('전체 달성률', 'Overall Progress'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '$pct%',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.primary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 8,
                              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                              color: pct >= 80 ? AppColors.emerald : AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    FilledButton.icon(
                      onPressed: () => _openTaskItemDialog(context, project: project),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: Text(l10n.t('항목 추가', 'Add Item')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 날짜 윈도우 이동 + 범례
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              style: AppButtonStyles.toolbarOutlined,
              onPressed: () => setState(() => _windowStart = _windowStart.subtract(Duration(days: _windowDays))),
              icon: const Icon(Icons.chevron_left_rounded, size: 17),
              label: Text(l10n.t('이전 $_windowDays일', 'Prev $_windowDays d')),
            ),
            FilledButton.tonal(
              style: AppButtonStyles.toolbarFilled,
              onPressed: () => setState(() => _windowStart = today.subtract(const Duration(days: 2))),
              child: Text(l10n.t('오늘', 'Today')),
            ),
            OutlinedButton.icon(
              style: AppButtonStyles.toolbarOutlined,
              onPressed: () => setState(() => _windowStart = _windowStart.add(Duration(days: _windowDays))),
              icon: const Icon(Icons.chevron_right_rounded, size: 17),
              label: Text(l10n.t('다음 $_windowDays일', 'Next $_windowDays d')),
            ),
            if (!isCompact)
              SizedBox(
                height: 36,
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  style: AppButtonStyles.toolbarSegmented,
                  segments: const [
                    ButtonSegment(value: 7, label: Text('7일')),
                    ButtonSegment(value: 14, label: Text('14일')),
                  ],
                  selected: {_windowDays},
                  onSelectionChanged: (s) => setState(() => _windowDays = s.first),
                ),
              ),
            const SizedBox(width: 6),
            Text(
              l10n.t('탭: ☐→☑→△ 순환 · 길게 누르기: 메모', 'Tap: Cycle ☐→☑→△ · Long-press: Note'),
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 매트릭스 테이블 (좌측 고정 세로축 + 우측 가로 스크롤 날짜·요일 축)
        if (project.items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor, width: 1.2),
            ),
            child: Column(
              children: [
                Text(l10n.t('등록된 과목이나 루틴 항목이 없습니다.', 'No items added yet.')),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => _openTaskItemDialog(context, project: project),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n.t('첫 항목 추가하기', 'Add First Item')),
                ),
              ],
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor, width: 1.2),
            ),
            clipBehavior: Clip.antiAlias,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 좌측 고정 세로축 (과목 / 루틴 항목 + 진도 + Streak)
                SizedBox(
                  width: isCompact ? 156 : 230,
                  child: Column(
                    children: [
                      Container(
                        height: 54,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                          border: Border(
                            right: BorderSide(color: borderColor),
                            bottom: BorderSide(color: borderColor),
                          ),
                        ),
                        child: Text(
                          l10n.t(project.category.itemNounKo, 'Items'),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                      ...project.items.map((item) {
                        final ratePct = (item.progressRate(referenceDate: today) * 100).round();
                        final streak = item.currentStreak(referenceDate: today);
                        final isFocusingThis =
                            pomodoroState.activeProjectId == project.id && pomodoroState.activeItemId == item.id;
                        return InkWell(
                          onTap: () => _openTaskItemDialog(context, project: project, existing: item),
                          child: Container(
                            height: 68,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: isFocusingThis ? AppColors.primarySoft.withValues(alpha: 0.45) : null,
                              border: Border(
                                right: BorderSide(color: borderColor),
                                bottom: BorderSide(color: borderColor),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(color: item.color, shape: BoxShape.circle),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: () {
                                        if (isFocusingThis) {
                                          pomodoroCtrl.toggleStartPause();
                                        } else {
                                          pomodoroCtrl.selectItem(
                                            projectId: project.id,
                                            itemId: item.id,
                                            itemTitle: item.title,
                                            autoStart: true,
                                          );
                                        }
                                        if (!showDockedPomodoro) {
                                          showAdaptiveModal<void>(
                                            context: context,
                                            maxWidth: 460,
                                            builder: (_) => PomodoroTimerPanel(
                                              project: project,
                                              inModal: true,
                                            ),
                                          );
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(3),
                                        decoration: BoxDecoration(
                                          color: isFocusingThis
                                              ? AppColors.primary
                                              : AppColors.primarySoft,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          isFocusingThis && pomodoroState.isRunning
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                          size: 14,
                                          color: isFocusingThis ? Colors.white : AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        isFocusingThis && pomodoroState.isRunning
                                            ? '⏱ ${pomodoroState.formattedRemaining}'
                                            : item.scheduleSummaryKo,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: isFocusingThis ? FontWeight.w600 : FontWeight.normal,
                                          color: isFocusingThis
                                              ? AppColors.primary
                                              : Theme.of(context).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '$ratePct%',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: item.color),
                                    ),
                                    if (streak >= 2) ...[
                                      const SizedBox(width: 4),
                                      Text('🔥$streak', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),

                // 우측 가로 스크롤 날짜·요일 체크박스 매트릭스
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 날짜 + 요일 헤더
                        Row(
                          children: dates.map((d) {
                            final isToday = d == today;
                            final isWeekend = d.weekday == 6 || d.weekday == 7;
                            return Container(
                              width: isCompact ? 50 : 58,
                              height: 54,
                              decoration: BoxDecoration(
                                color: isToday
                                    ? AppColors.primary.withValues(alpha: 0.12)
                                    : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                                border: Border(
                                  right: BorderSide(color: borderColor),
                                  bottom: BorderSide(color: borderColor),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '${d.month}/${d.day}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w700,
                                      color: isToday ? AppColors.primary : null,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    l10n.t(_kTrackerWeekdayKo[d.weekday - 1], _kTrackerWeekdayEn[d.weekday - 1]),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: isToday
                                          ? AppColors.primary
                                          : (d.weekday == 7 ? AppColors.coral : (isWeekend ? AppColors.googleBlue : Theme.of(context).colorScheme.onSurfaceVariant)),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                        // 항목별 날짜 체크 셀 행
                        ...project.items.map((item) {
                          return Row(
                            children: dates.map((d) {
                              final scheduled = item.isScheduledOn(d);
                              final rec = item.recordOn(d);
                              final isToday = d == today;
                              final isPastMissed = scheduled && d.isBefore(today) && rec.status == TrackerCheckStatus.none;
                              final hasNote = (rec.note ?? '').isNotEmpty;

                              return Container(
                                width: isCompact ? 50 : 58,
                                height: 68,
                                decoration: BoxDecoration(
                                  color: isToday ? AppColors.primary.withValues(alpha: 0.04) : null,
                                  border: Border(
                                    right: BorderSide(color: borderColor),
                                    bottom: BorderSide(color: borderColor),
                                  ),
                                ),
                                child: !scheduled
                                    ? Center(
                                        child: Text(
                                          '·',
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.45),
                                          ),
                                        ),
                                      )
                                    : InkWell(
                                        onTap: () => notifier.setTrackerDayRecord(project.id, item.id, d),
                                        onLongPress: () => _openCellDetailDialog(
                                          context,
                                          project: project,
                                          item: item,
                                          date: d,
                                        ),
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                _TrackerStatusBox(
                                                  status: rec.status,
                                                  color: item.color,
                                                  isPastMissed: isPastMissed,
                                                ),
                                                if (rec.focusMinutes > 0) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${rec.focusMinutes}m',
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight: FontWeight.w600,
                                                      color: item.color,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            if (hasNote)
                                              Positioned(
                                                top: 6,
                                                right: 6,
                                                child: Container(
                                                  width: 7,
                                                  height: 7,
                                                  decoration: const BoxDecoration(
                                                    color: AppColors.amberDark,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                              );
                            }).toList(),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TrackerStatusBox extends StatelessWidget {
  final TrackerCheckStatus status;
  final Color color;
  final bool isPastMissed;

  const _TrackerStatusBox({
    required this.status,
    required this.color,
    required this.isPastMissed,
  });

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case TrackerCheckStatus.done:
        return Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 19),
        );
      case TrackerCheckStatus.partial:
        return Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: AppColors.amberSoft,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.amberDark, width: 1.5),
          ),
          child: const Center(
            child: Text(
              '△',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.amberDark),
            ),
          ),
        );
      case TrackerCheckStatus.none:
        return Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: isPastMissed ? AppColors.coralSoft.withValues(alpha: 0.45) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isPastMissed ? AppColors.coral : Theme.of(context).colorScheme.outline,
              width: isPastMissed ? 1.6 : 1.2,
            ),
          ),
        );
    }
  }
}
