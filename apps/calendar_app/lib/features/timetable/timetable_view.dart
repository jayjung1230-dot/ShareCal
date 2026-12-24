import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/calendar_models.dart';
import '../../domain/models/timetable_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';
import '../calendar/event_editor_dialog.dart';
import 'neis_import_sheet.dart';

enum _MultiChildViewMode { sideBySide, overlay }

const List<int> _kTimetableColorPalette = [
  0xFF2F6F55, // Indigo
  0xFF059669, // Emerald
  0xFF3B6B8C, // Sky
  0xFFD97706, // Amber
  0xFF7D6B5D, // Violet
  0xFFE11D48, // Coral
  0xFF0D9488, // Teal
  0xFFEA580C, // Orange
];

const List<String> _kWeekdayKo = ['월', '화', '수', '목', '금', '토', '일'];
const List<String> _kWeekdayEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class TimetableTabView extends ConsumerStatefulWidget {
  const TimetableTabView({super.key});

  @override
  ConsumerState<TimetableTabView> createState() => _TimetableTabViewState();
}

class _TimetableTabViewState extends ConsumerState<TimetableTabView> {
  static const String _allChildrenKey = '__all_children__';

  String? _selectedProfileId;
  final Map<String, String> _selectedTimetableByProfile = {};
  _MultiChildViewMode _multiChildMode = _MultiChildViewMode.overlay;
  bool _highlightCommonFree = true;
  int _minFreeMinutes = 60;
  Set<String> _excludedOverlayProfileIds = {};
  int _mobileSelectedWeekday = DateTime.now().weekday <= 5 ? DateTime.now().weekday : 1;
  final GlobalKey _captureKey = GlobalKey();
  bool _isSharing = false;

  Future<void> _openNeisGuideDialog(
    BuildContext context, {
    FamilyProfile? targetProfile,
    SchoolTimetable? targetTimetable,
  }) async {
    await showNeisImportSheet(
      context,
      targetProfile: targetProfile,
      targetTimetable: targetTimetable,
    );
  }

  Future<void> _shareTimetableAsPng(BuildContext context, String shareSummary) async {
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
      final shared = await NativePlatformBridge.openNativeShareSheet(
        shareSummary,
        imageBytes: pngBytes,
      );
      if (context.mounted && !shared) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.t('시간표 요약이 클립보드에 복사되었습니다.', 'Timetable summary copied to clipboard.'),
            ),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.t('이미지 공유 준비 중 오류가 발생했습니다.', 'Failed to prepare image share.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _openProfileDialog(BuildContext context, {TimetableProfile? existing}) async {
    final l10n = AppL10n.of(context);
    final notifier = ref.read(appStateProvider.notifier);
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final subCtrl = TextEditingController(text: existing?.subtitle ?? '');
    var level = existing?.schoolLevel ?? SchoolLevel.elementary;
    var colorVal = existing?.colorValue ?? _kTimetableColorPalette[ref.read(appStateProvider).timetableProfiles.length % _kTimetableColorPalette.length];

    try {
    await showAdaptiveModal<void>(
      context: context,
      maxWidth: 480,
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
                        ? l10n.t('새 프로필 (자녀 / 본인) 추가', 'Add Profile (Child / Self)')
                        : l10n.t('프로필 수정', 'Edit Profile'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.t('이름 또는 호칭 (예: 첫째, 둘째, 나)', 'Name (e.g. Child 1, Me)'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: subCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.t('학년 · 소속 메모 (예: 고3, 중2, 대학교 2학년)', 'Grade / Note (e.g. HS 3, MS 2, Univ)'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<SchoolLevel>(
                    borderRadius: AppRadius.dropdownBorder,
                    initialValue: level,
                    decoration: InputDecoration(
                      labelText: l10n.t('학교급 표준 시간표 프리셋', 'Korea Standard School Preset'),
                    ),
                    items: SchoolLevel.values
                        .map(
                          (lv) => DropdownMenuItem(
                            value: lv,
                            child: Text(l10n.t(lv.labelKo, lv.labelEn)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => level = v);
                    },
                  ),
                  const SizedBox(height: 14),
                  Text(l10n.t('대표 색상 (겹쳐 보기 구분용)', 'Profile Color (for Family Overlay)'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _kTimetableColorPalette.map((c) {
                      final selected = c == colorVal;
                      return InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => setModalState(() => colorVal = c),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: selected ? Border.all(color: Theme.of(ctx).colorScheme.onSurface, width: 2.5) : null,
                          ),
                          child: selected ? const Icon(Icons.check_rounded, color: Colors.white, size: 16) : null,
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
                            notifier.deleteTimetableProfile(existing.id);
                            if (_selectedProfileId == existing.id) {
                              setState(() => _selectedProfileId = null);
                            }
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
                          final name = nameCtrl.text.trim();
                          if (name.isEmpty) return;
                          final nowMs = DateTime.now().millisecondsSinceEpoch;
                          final profileId = notifier.saveTimetableProfile(
                            TimetableProfile(
                              id: existing?.id ?? '',
                              name: name,
                              subtitle: subCtrl.text.trim(),
                              schoolLevel: level,
                              colorValue: colorVal,
                              updatedAtMs: nowMs,
                            ),
                          );
                          if (existing == null) {
                            final y = DateTime.now().year;
                            final sem = DateTime.now().month <= 7 ? '1학기' : '2학기';
                            final ttId = notifier.saveTimetable(
                              SchoolTimetable(
                                id: '',
                                profileId: profileId,
                                title: '$y년 $sem',
                                termType: TimetableTermType.regular,
                                schoolLevel: level,
                                firstPeriodStartMinutes: level.defaultStartMinutes,
                                periodCount: level.defaultPeriodCount,
                                lunchAfterPeriod: level.defaultLunchAfterPeriod,
                                lunchMinutes: level.defaultLunchMinutes,
                                isActive: true,
                                updatedAtMs: nowMs,
                              ),
                            );
                            setState(() {
                              _selectedProfileId = profileId;
                              _selectedTimetableByProfile[profileId] = ttId;
                            });
                          }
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
      nameCtrl.dispose();
      subCtrl.dispose();
    }
  }

  Future<void> _openCreateOrCloneTimetableDialog(
    BuildContext context, {
    required TimetableProfile profile,
    SchoolTimetable? existing,
    SchoolTimetable? cloneSource,
  }) async {
    final l10n = AppL10n.of(context);
    final notifier = ref.read(appStateProvider.notifier);
    final now = DateTime.now();
    final defaultTitle = existing?.title ??
        (cloneSource != null
            ? '${now.year}년 새 학기 (복제)'
            : '${now.year}년 ${now.month <= 7 ? '1학기' : '2학기'}');
    final titleCtrl = TextEditingController(text: defaultTitle);
    var termType = existing?.termType ?? cloneSource?.termType ?? TimetableTermType.regular;
    var level = existing?.schoolLevel ?? cloneSource?.schoolLevel ?? profile.schoolLevel;
    var startMin = existing?.firstPeriodStartMinutes ?? cloneSource?.firstPeriodStartMinutes ?? level.defaultStartMinutes;
    var periodCount = existing?.periodCount ?? cloneSource?.periodCount ?? level.defaultPeriodCount;
    var lunchAfter = existing?.lunchAfterPeriod ?? cloneSource?.lunchAfterPeriod ?? level.defaultLunchAfterPeriod;
    var lunchMin = existing?.lunchMinutes ?? cloneSource?.lunchMinutes ?? level.defaultLunchMinutes;
    var setActive = existing?.isActive ?? true;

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
                    existing != null
                        ? l10n.t('${profile.displayLabel} · 학기 시간표 수정', 'Edit Timetable · ${profile.displayLabel}')
                        : (cloneSource != null
                            ? l10n.t('이전 시간표 복제하여 새 학기 만들기', 'Clone Timetable to New Term')
                            : l10n.t('${profile.displayLabel} · 새 학기 시간표 만들기', 'New Timetable for ${profile.displayLabel}')),
                    style: AppTypography.sectionTitle,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.t('학기 이름 (예: 2026년 2학기, 여름 계절학기)', 'Term Title (e.g. 2026 Fall, Summer)'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<TimetableTermType>(
                    borderRadius: AppRadius.dropdownBorder,
                    initialValue: termType,
                    decoration: InputDecoration(labelText: l10n.t('학기 구분', 'Term Type')),
                    items: TimetableTermType.values
                        .map(
                          (t) => DropdownMenuItem(
                            value: t,
                            child: Text(l10n.t(t.labelKo, t.labelEn)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => termType = v);
                    },
                  ),
                  if (cloneSource == null) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<SchoolLevel>(
                      borderRadius: AppRadius.dropdownBorder,
                      initialValue: level,
                      decoration: InputDecoration(labelText: l10n.t('학교급 표준 프리셋', 'School Level Preset')),
                      items: SchoolLevel.values
                          .map(
                            (lv) => DropdownMenuItem(
                              value: lv,
                              child: Text(l10n.t(lv.labelKo, lv.labelEn)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setModalState(() {
                            level = v;
                            startMin = v.defaultStartMinutes;
                            periodCount = v.defaultPeriodCount;
                            lunchAfter = v.defaultLunchAfterPeriod;
                            lunchMin = v.defaultLunchMinutes;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showTimePicker(
                                context: ctx,
                                initialTime: TimeOfDay(hour: startMin ~/ 60, minute: startMin % 60),
                              );
                              if (picked != null) {
                                setModalState(() => startMin = picked.hour * 60 + picked.minute);
                              }
                            },
                            icon: const Icon(Icons.schedule_rounded, size: 17),
                            label: Text('${l10n.t('1교시 시작', '1st Period')}: ${formatMinutesOfDay(startMin)}'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 120,
                          child: DropdownButtonFormField<int>(
                            borderRadius: AppRadius.dropdownBorder,
                            initialValue: periodCount,
                            decoration: InputDecoration(labelText: l10n.t('교시 수', 'Periods')),
                            items: List.generate(8, (i) => i + 4)
                                .map((n) => DropdownMenuItem(value: n, child: Text('$n교시')))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModalState(() => periodCount = v);
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: setActive,
                    onChanged: (v) => setModalState(() => setActive = v),
                    title: Text(l10n.t('현재 사용 중인 시간표로 바로 활성화', 'Set as active timetable'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      l10n.t('기존 시간표는 삭제되지 않고 드롭다운에 영구 보관됩니다.', 'Previous timetables remain archived in the dropdown.'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      if (existing != null)
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: AppColors.coral),
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: ctx,
                              builder: (dCtx) => AlertDialog(
                                title: Text(
                                  l10n.t('학기 시간표 삭제', 'Delete Timetable'),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                content: Text(
                                  l10n.t(
                                    '"${existing.title}" 학기 시간표와 등록된 수업을 삭제하시겠습니까?',
                                    'Delete "${existing.title}" and its classes?',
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
                            if (ok == true) {
                              notifier.deleteTimetable(existing.id);
                              if (mounted) {
                                setState(() => _selectedTimetableByProfile.remove(profile.id));
                              }
                              if (ctx.mounted) Navigator.of(ctx).pop();
                            }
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
                          final String newId;
                          if (existing != null) {
                            newId = notifier.saveTimetable(
                              existing.copyWith(
                                title: title,
                                termType: termType,
                                schoolLevel: level,
                                firstPeriodStartMinutes: startMin,
                                periodCount: periodCount,
                                lunchAfterPeriod: lunchAfter,
                                lunchMinutes: lunchMin,
                                isActive: setActive,
                                updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                              ),
                            );
                          } else if (cloneSource != null) {
                            newId = notifier.cloneTimetable(
                              cloneSource.id,
                              newTitle: title,
                              termType: termType,
                              setActive: setActive,
                            );
                          } else {
                            newId = notifier.saveTimetable(
                              SchoolTimetable(
                                id: '',
                                profileId: profile.id,
                                title: title,
                                termType: termType,
                                schoolLevel: level,
                                firstPeriodStartMinutes: startMin,
                                periodCount: periodCount,
                                lunchAfterPeriod: lunchAfter,
                                lunchMinutes: lunchMin,
                                isActive: setActive,
                                updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                              ),
                            );
                          }
                          if (newId.isNotEmpty) {
                            setState(() => _selectedTimetableByProfile[profile.id] = newId);
                          }
                          Navigator.of(ctx).pop();
                        },
                        child: Text(
                          existing != null
                              ? l10n.t('저장', 'Save')
                              : (cloneSource != null ? l10n.t('복제 생성', 'Clone') : l10n.t('생성', 'Create')),
                        ),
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

  Future<void> _openEntryEditorDialog(
    BuildContext context, {
    required SchoolTimetable timetable,
    required TimetableProfile profile,
    TimetableEntry? existing,
    int? initialWeekday,
    int? initialPeriodNumber,
    int? initialStartMinutes,
    int? initialEndMinutes,
    TimetableEntryKind? initialKind,
  }) async {
    final l10n = AppL10n.of(context);
    final notifier = ref.read(appStateProvider.notifier);
    final subjectCtrl = TextEditingController(text: existing?.subject ?? '');
    final roomCtrl = TextEditingController(text: existing?.room ?? '');
    final teacherCtrl = TextEditingController(text: existing?.teacher ?? '');
    final suppliesCtrl = TextEditingController(text: existing?.suppliesNote ?? '');

    var weekday = existing?.weekday ?? initialWeekday ?? 1;
    var kind = existing?.kind ?? initialKind ?? TimetableEntryKind.regularClass;
    var startMin = existing?.startMinutes ?? initialStartMinutes ?? (kind.isExtraActivity ? 15 * 60 : timetable.firstPeriodStartMinutes);
    var endMin = existing?.endMinutes ?? initialEndMinutes ?? (startMin + (kind.isExtraActivity ? 60 : timetable.schoolLevel.periodMinutes));
    var periodNumber = existing?.periodNumber ?? initialPeriodNumber;
    var colorVal = existing?.colorValue ?? profile.colorValue;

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
                        ? l10n.t('수업 · 방과후 · 학원 추가', 'Add Class / Activity')
                        : l10n.t('수업 · 활동 수정', 'Edit Class / Activity'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: TimetableEntryKind.values.map((k) {
                      final selected = kind == k;
                      return ChoiceChip(
                        label: Text(l10n.t(k.labelKo, k.labelEn)),
                        selected: selected,
                        onSelected: (_) => setModalState(() {
                          kind = k;
                          if (k.isExtraActivity) periodNumber = null;
                        }),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: subjectCtrl,
                    autofocus: existing == null,
                    decoration: InputDecoration(
                      labelText: l10n.t('과목 또는 활동명 (예: 수학, 태권도, 코딩 방과후)', 'Subject or Activity'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      SizedBox(
                        width: 110,
                        child: DropdownButtonFormField<int>(
                          borderRadius: AppRadius.dropdownBorder,
                          initialValue: weekday,
                          decoration: InputDecoration(labelText: l10n.t('요일', 'Day')),
                          items: List.generate(5, (i) => i + 1)
                              .map((wd) => DropdownMenuItem(value: wd, child: Text('${_kWeekdayKo[wd - 1]}요일')))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModalState(() => weekday = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: TimeOfDay(hour: startMin ~/ 60, minute: startMin % 60),
                            );
                            if (picked != null) {
                              setModalState(() {
                                startMin = picked.hour * 60 + picked.minute;
                                if (endMin <= startMin) endMin = startMin + 45;
                              });
                            }
                          },
                          child: Text('${l10n.t('시작', 'Start')} ${formatMinutesOfDay(startMin)}'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: TimeOfDay(hour: endMin ~/ 60, minute: endMin % 60),
                            );
                            if (picked != null) {
                              setModalState(() {
                                final m = picked.hour * 60 + picked.minute;
                                if (m > startMin) endMin = m;
                              });
                            }
                          },
                          child: Text('${l10n.t('종료', 'End')} ${formatMinutesOfDay(endMin)}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: roomCtrl,
                          decoration: InputDecoration(labelText: l10n.t('교실 / 장소', 'Room / Location')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: teacherCtrl,
                          decoration: InputDecoration(labelText: l10n.t('선생님 / 교수님', 'Teacher / Prof')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: suppliesCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.t('준비물 · 숙제 메모 (예: 체육복, 리코더, 수학 익힘책)', 'Supplies / Homework Note'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _kTimetableColorPalette.map((c) {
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
                            notifier.deleteTimetableEntry(timetable.id, existing.id);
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
                          final subj = subjectCtrl.text.trim();
                          if (subj.isEmpty) return;
                          notifier.upsertTimetableEntry(
                            timetable.id,
                            TimetableEntry(
                              id: existing?.id ?? '',
                              weekday: weekday,
                              startMinutes: startMin,
                              endMinutes: endMin,
                              periodNumber: kind == TimetableEntryKind.regularClass ? periodNumber : null,
                              subject: subj,
                              teacher: teacherCtrl.text.trim(),
                              room: roomCtrl.text.trim(),
                              suppliesNote: suppliesCtrl.text.trim(),
                              kind: kind,
                              colorValue: colorVal,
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
      subjectCtrl.dispose();
      roomCtrl.dispose();
      teacherCtrl.dispose();
      suppliesCtrl.dispose();
    }
  }

  Future<void> _openEntryActionSheet(
    BuildContext context, {
    required SchoolTimetable timetable,
    required TimetableProfile profile,
    required TimetableEntry entry,
  }) async {
    final l10n = AppL10n.of(context);
    final notifier = ref.read(appStateProvider.notifier);
    final nextDate = TimetableFreeSlotEngine.nextDateForWeekday(entry.weekday);

    await showAdaptiveModal<void>(
      context: context,
      maxWidth: 460,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 36,
                    decoration: BoxDecoration(
                      color: entry.color,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.subject, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        Text(
                          '${profile.displayLabel} · ${_kWeekdayKo[entry.weekday - 1]}요일 ${formatMinutesOfDay(entry.startMinutes)}~${formatMinutesOfDay(entry.endMinutes)}',
                          style: TextStyle(fontSize: 12.5, color: Theme.of(ctx).colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: entry.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      l10n.t(entry.kind.labelKo, entry.kind.labelEn),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: entry.color),
                    ),
                  ),
                ],
              ),
              if ((entry.room ?? '').isNotEmpty || (entry.teacher ?? '').isNotEmpty || (entry.suppliesNote ?? '').isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if ((entry.room ?? '').isNotEmpty)
                        Text('📍 ${l10n.t('장소', 'Room')}: ${entry.room}', style: const TextStyle(fontSize: 13)),
                      if ((entry.teacher ?? '').isNotEmpty)
                        Text('👤 ${l10n.t('담당', 'Teacher')}: ${entry.teacher}', style: const TextStyle(fontSize: 13)),
                      if ((entry.suppliesNote ?? '').isNotEmpty)
                        Text('🎒 ${l10n.t('준비물·메모', 'Supplies')}: ${entry.suppliesNote}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    final todoTitle = (entry.suppliesNote ?? '').isNotEmpty
                        ? '[${profile.name} · ${entry.subject}] ${entry.suppliesNote}'
                        : '[${profile.name} · ${entry.subject}] 준비물 · 숙제 확인';
                    showEventOrTodoEditor(
                      context,
                      initialDate: nextDate,
                      startAsTodo: true,
                      initialTitle: todoTitle,
                      initialDescription: '${_kWeekdayKo[entry.weekday - 1]}요일 ${formatMinutesOfDay(entry.startMinutes)} 수업 준비물/숙제',
                    );
                  },
                  icon: const Icon(Icons.check_box_outlined, size: 18),
                  label: Text(l10n.t('준비물 · 숙제 할 일(To-Do) 1탭 등록', 'Register Supplies / Homework To-Do')),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openEntryEditorDialog(context, timetable: timetable, profile: profile, existing: entry);
                      },
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: Text(l10n.t('수정', 'Edit')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.coral),
                      onPressed: () {
                        notifier.deleteTimetableEntry(timetable.id, entry.id);
                        Navigator.of(ctx).pop();
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      label: Text(l10n.t('삭제', 'Delete')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _bookFamilyEventFromFreeSlot(BuildContext context, CommonFreeSlot slot, List<TimetableProfile> includedProfiles) {
    final state = ref.read(appStateProvider);
    final nextDate = TimetableFreeSlotEngine.nextDateForWeekday(slot.weekday);
    final startMin = slot.startMinutes.clamp(0, 1409);
    final rawEnd = slot.endMinutes > startMin + 120 ? startMin + 120 : slot.endMinutes;
    final endCapMin = rawEnd <= startMin
        ? (startMin + 30).clamp(0, 1439)
        : rawEnd.clamp(0, 1439);
    final sharedCals = state.calendars
        .where((c) => !c.isAutoDeduplicated && c.sourceType == CalendarSourceType.googleShared)
        .toList();
    final familyCal =
        sharedCals.where((c) => c.id == 'cal_shared_family').firstOrNull ??
            sharedCals.firstOrNull;
    final names = includedProfiles.map((p) => p.name).join(' · ');

    showEventOrTodoEditor(
      context,
      initialDate: nextDate,
      initialCalendarId: familyCal?.id,
      initialCategoryId: 'cat_family',
      initialTitle: names.isEmpty ? '가족 모임' : '가족 모임 ($names)',
      initialDescription: '시간표 공통 빈 시간(${_kWeekdayKo[slot.weekday - 1]} ${slot.rangeLabel})에서 바로 등록된 일정',
      initialStartTime: TimeOfDay(hour: startMin ~/ 60, minute: startMin % 60),
      initialEndTime: TimeOfDay(hour: endCapMin ~/ 60, minute: endCapMin % 60),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);
    final profiles = state.timetableProfiles;

    // 선택된 프로필 유효성 보정
    final hasMultiProfiles = profiles.length >= 2;
    String activeProfileKey;
    if (_selectedProfileId == _allChildrenKey && hasMultiProfiles) {
      activeProfileKey = _allChildrenKey;
    } else if (_selectedProfileId != null && profiles.any((p) => p.id == _selectedProfileId)) {
      activeProfileKey = _selectedProfileId!;
    } else if (hasMultiProfiles) {
      activeProfileKey = _allChildrenKey;
    } else if (profiles.isNotEmpty) {
      activeProfileKey = profiles.first.id;
    } else {
      activeProfileKey = '';
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 680;

        if (profiles.isEmpty) {
          return _buildEmptyState(context, l10n, notifier);
        }

        final isAllChildrenMode = activeProfileKey == _allChildrenKey;
        final currentProfile = isAllChildrenMode
            ? null
            : profiles.firstWhere((p) => p.id == activeProfileKey, orElse: () => profiles.first);

        final profileTimetables = currentProfile == null
            ? const <SchoolTimetable>[]
            : state.timetables.where((t) => t.profileId == currentProfile.id).toList();
        SchoolTimetable? selectedTimetable;
        if (currentProfile != null && profileTimetables.isNotEmpty) {
          final savedId = _selectedTimetableByProfile[currentProfile.id];
          selectedTimetable = profileTimetables.where((t) => t.id == savedId).firstOrNull ??
              profileTimetables.where((t) => t.isActive).firstOrNull ??
              profileTimetables.first;
        }

        final shareSummary = isAllChildrenMode
            ? '[ShareCal] 가족 다자녀 통합 시간표 (${profiles.map((p) => p.displayLabel).join(', ')})'
            : '[ShareCal] ${currentProfile?.displayLabel ?? ''} · ${selectedTimetable?.title ?? ''} 시간표';

        return Column(
          children: [
            // 상단 헤더 & 툴바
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
                      const Icon(Icons.view_week_rounded, color: AppColors.primary, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.t('학교 · 가족 시간표', 'School & Family Timetable'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isCompact) ...[
                        if (state.showTimetableOnCalendar)
                          FilledButton.tonalIcon(
                            style: AppButtonStyles.toolbarFilled,
                            onPressed: () => notifier.setShowTimetableOnCalendar(false),
                            icon: const Icon(Icons.calendar_today_rounded, size: 15),
                            label: Text(l10n.t('달력 겹쳐보기', 'Show on Calendar')),
                          )
                        else
                          OutlinedButton.icon(
                            style: AppButtonStyles.toolbarOutlined,
                            onPressed: () => notifier.setShowTimetableOnCalendar(true),
                            icon: const Icon(Icons.calendar_today_outlined, size: 15),
                            label: Text(l10n.t('달력 겹쳐보기', 'Show on Calendar')),
                          ),
                        const SizedBox(width: 6),
                      ],
                      OutlinedButton.icon(
                        style: AppButtonStyles.toolbarOutlined,
                        onPressed: () => _openNeisGuideDialog(
                          context,
                          targetProfile: currentProfile,
                          targetTimetable: selectedTimetable,
                        ),
                        icon: const Icon(Icons.school_outlined, size: 16),
                        label: Text(l10n.t('NEIS 불러오기', 'NEIS Import')),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        style: AppButtonStyles.toolbarFilled,
                        onPressed: _isSharing ? null : () => _shareTimetableAsPng(context, shareSummary),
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
                  ),
                  const SizedBox(height: 10),
                  // 1단계: 프로필 전환 칩 (전체 한눈에 보기 + 자녀/본인 프로필 + 프로필 추가)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        if (hasMultiProfiles)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              selected: isAllChildrenMode,
                              avatar: Icon(
                                Icons.family_restroom_rounded,
                                size: 16,
                                color: isAllChildrenMode ? AppColors.primary : null,
                              ),
                              label: Text(l10n.t('전체 한눈에 보기', 'Family Overview')),
                              onSelected: (_) => setState(() => _selectedProfileId = _allChildrenKey),
                            ),
                          ),
                        ...profiles.map((p) {
                          final selected = activeProfileKey == p.id;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InputChip(
                              selected: selected,
                              avatar: CircleAvatar(
                                radius: 7,
                                backgroundColor: p.color,
                              ),
                              label: Text(p.displayLabel),
                              onSelected: (_) => setState(() => _selectedProfileId = p.id),
                              onDeleted: selected ? () => _openProfileDialog(context, existing: p) : null,
                              deleteIcon: const Icon(Icons.edit_outlined, size: 15),
                              deleteButtonTooltipMessage: l10n.t('프로필 수정', 'Edit Profile'),
                            ),
                          );
                        }),
                        ActionChip(
                          avatar: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                          label: Text(l10n.t('프로필 추가', 'Add Profile')),
                          onPressed: () => _openProfileDialog(context),
                        ),
                        if (isCompact) ...[
                          const SizedBox(width: 6),
                          FilterChip(
                            selected: state.showTimetableOnCalendar,
                            label: Text(l10n.t('달력 겹쳐보기', 'On Calendar'), style: const TextStyle(fontSize: 12)),
                            onSelected: notifier.setShowTimetableOnCalendar,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // 2단계: 개인 모드(학기 아카이브 드롭다운) vs 다자녀 통합 모드(나란히/겹쳐 보기)
                  if (!isAllChildrenMode && currentProfile != null)
                    _buildIndividualSemesterToolbar(
                      context,
                      l10n: l10n,
                      profile: currentProfile,
                      timetables: profileTimetables,
                      selected: selectedTimetable,
                      isCompact: isCompact,
                    )
                  else
                    _buildMultiChildToolbar(context, l10n: l10n, profiles: profiles, isCompact: isCompact),
                ],
              ),
            ),

            // 메인 시간표 본문 (PNG 캡처 영역)
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(isCompact ? 12 : 20),
                child: RepaintBoundary(
                  key: _captureKey,
                  child: Container(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: isAllChildrenMode
                        ? _buildMultiChildBody(context, l10n: l10n, state: state, isCompact: isCompact)
                        : _buildIndividualBody(
                            context,
                            l10n: l10n,
                            profile: currentProfile!,
                            timetable: selectedTimetable,
                            isCompact: isCompact,
                          ),
                  ),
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
                    child: const Icon(Icons.view_week_rounded, color: AppColors.primary, size: 34),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.t('시간표', 'Timetable'),
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.t(
                      '학교·가족 시간표를 만들고 과거 학기를 보관할 수 있습니다.',
                      'Create school and family timetables and archive past semesters.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13.5, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.45),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _openProfileDialog(context),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(l10n.t('첫 프로필 · 시간표 만들기', 'Create First Profile & Timetable')),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        notifier.loadSampleFamilyTimetables();
                        setState(() => _selectedProfileId = _allChildrenKey);
                      },
                      icon: const Icon(Icons.grid_view_rounded, size: 18),
                      label: Text(l10n.t('예시 가족 시간표 (고3 · 중2) 불러오기', 'Load Sample Family Timetables (HS3 · MS2)')),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () => _openNeisGuideDialog(context),
                    icon: const Icon(Icons.school_outlined, size: 17),
                    label: Text(l10n.t('NEIS 학교 시간표 개방 포털 안내 ↗', 'NEIS School Timetable Portal Guide ↗')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIndividualSemesterToolbar(
    BuildContext context, {
    required AppL10n l10n,
    required TimetableProfile profile,
    required List<SchoolTimetable> timetables,
    required SchoolTimetable? selected,
    required bool isCompact,
  }) {
    final notifier = ref.read(appStateProvider.notifier);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: isCompact ? 230 : 280,
          child: DropdownButtonFormField<String>(
            borderRadius: AppRadius.dropdownBorder,
            key: ValueKey('tt_sem_dd_${profile.id}_${selected?.id}'),
            initialValue: selected?.id,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l10n.t('학기 시간표 선택 (과거 보관함)', 'Semester Archive'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            items: timetables.map((tt) {
              final tag = tt.isActive ? '현재' : '보관';
              final term = l10n.t(tt.termType.labelKo, tt.termType.labelEn);
              return DropdownMenuItem<String>(
                value: tt.id,
                child: Text(
                  '[$tag · $term] ${tt.title}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              );
            }).toList(),
            onChanged: (id) {
              if (id != null) {
                setState(() => _selectedTimetableByProfile[profile.id] = id);
              }
            },
          ),
        ),
        FilledButton.tonalIcon(
          style: AppButtonStyles.toolbarFilled,
          onPressed: () => _openCreateOrCloneTimetableDialog(context, profile: profile),
          icon: const Icon(Icons.add_rounded, size: 16),
          label: Text(l10n.t('새 학기', 'New Term')),
        ),
        if (selected != null) ...[
          OutlinedButton.icon(
            style: AppButtonStyles.toolbarOutlined,
            onPressed: () => _openCreateOrCloneTimetableDialog(
              context,
              profile: profile,
              existing: selected,
            ),
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: Text(l10n.t('학기 수정·삭제', 'Edit Term')),
          ),
          OutlinedButton.icon(
            style: AppButtonStyles.toolbarOutlined,
            onPressed: () => _openCreateOrCloneTimetableDialog(context, profile: profile, cloneSource: selected),
            icon: const Icon(Icons.copy_all_rounded, size: 16),
            label: Text(l10n.t('이전 학기 복제', 'Clone')),
          ),
          OutlinedButton.icon(
            style: AppButtonStyles.toolbarOutlined,
            onPressed: () => _openEntryEditorDialog(
              context,
              timetable: selected,
              profile: profile,
              initialKind: TimetableEntryKind.afterSchool,
            ),
            icon: const Icon(Icons.sports_soccer_rounded, size: 16),
            label: Text(l10n.t('방과후·학원 추가', 'Add Activity')),
          ),
          if (!selected.isActive)
            FilledButton(
              style: AppButtonStyles.toolbarFilled,
              onPressed: () => notifier.setActiveTimetable(selected.id),
              child: Text(l10n.t('현재 학기로 활성화', 'Set Active')),
            ),
        ],
      ],
    );
  }

  Widget _buildMultiChildToolbar(
    BuildContext context, {
    required AppL10n l10n,
    required List<TimetableProfile> profiles,
    required bool isCompact,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<_MultiChildViewMode>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: _MultiChildViewMode.sideBySide,
              icon: const Icon(Icons.view_column_rounded, size: 16),
              label: Text(l10n.t('나란히 보기', 'Side by Side')),
            ),
            ButtonSegment(
              value: _MultiChildViewMode.overlay,
              icon: const Icon(Icons.layers_rounded, size: 16),
              label: Text(l10n.t('겹쳐 보기 · 빈 시간', 'Overlay · Free Time')),
            ),
          ],
          selected: {_multiChildMode},
          onSelectionChanged: (s) => setState(() => _multiChildMode = s.first),
        ),
        if (_multiChildMode == _MultiChildViewMode.overlay) ...[
          FilterChip(
            selected: _highlightCommonFree,
            selectedColor: AppColors.emeraldSoft,
            checkmarkColor: AppColors.emerald,
            label: Text(
              l10n.t('✨ 모두 빈 시간 강조', '✨ Highlight Free Time'),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: _highlightCommonFree ? AppColors.emerald : null,
              ),
            ),
            onSelected: (v) => setState(() => _highlightCommonFree = v),
          ),
          DropdownButton<int>(
            borderRadius: AppRadius.dropdownBorder,
            value: _minFreeMinutes,
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 60, child: Text('60분 이상')),
              DropdownMenuItem(value: 90, child: Text('90분 이상')),
              DropdownMenuItem(value: 120, child: Text('2시간 이상')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _minFreeMinutes = v);
            },
          ),
        ],
        // 포함할 자녀 선택 칩
        ...profiles.map((p) {
          final included = !_excludedOverlayProfileIds.contains(p.id);
          return FilterChip(
            selected: included,
            avatar: CircleAvatar(radius: 6, backgroundColor: p.color),
            label: Text(p.name, style: const TextStyle(fontSize: 12)),
            onSelected: (v) {
              setState(() {
                final next = {..._excludedOverlayProfileIds};
                if (v) {
                  next.remove(p.id);
                } else if (profiles.length - next.length > 1) {
                  next.add(p.id);
                }
                _excludedOverlayProfileIds = next;
              });
            },
          );
        }),
      ],
    );
  }

  Widget _buildIndividualBody(
    BuildContext context, {
    required AppL10n l10n,
    required TimetableProfile profile,
    required SchoolTimetable? timetable,
    required bool isCompact,
  }) {
    if (timetable == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            children: [
              Text(l10n.t('등록된 학기 시간표가 없습니다.', 'No timetable yet for this profile.')),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _openCreateOrCloneTimetableDialog(context, profile: profile),
                icon: const Icon(Icons.add_rounded),
                label: Text(l10n.t('새 학기 시간표 만들기', 'Create Timetable')),
              ),
            ],
          ),
        ),
      );
    }

    final slots = timetable.computePeriodSlots();
    final regularEntries = timetable.entries.where((e) => !e.kind.isExtraActivity).toList();
    final extraEntries = timetable.entries.where((e) => e.kind.isExtraActivity).toList();
    final borderColor = Theme.of(context).colorScheme.outline.withValues(alpha: 0.45);

    TimetableEntry? findRegularCell(int weekday, PeriodTimeSlot slot) {
      for (final e in regularEntries) {
        if (e.weekday != weekday) continue;
        if (e.periodNumber == slot.periodNumber) return e;
        if (e.periodNumber == null && e.startMinutes < slot.endMinutes && e.endMinutes > slot.startMinutes) {
          return e;
        }
      }
      return null;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 시간표 메타 배너
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: profile.color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: profile.color.withValues(alpha: 0.25)),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${profile.displayLabel} · ${timetable.title}',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: profile.color),
              ),
              Text(
                '${l10n.t(timetable.schoolLevel.labelKo, timetable.schoolLevel.labelEn)} · 1교시 ${formatMinutesOfDay(timetable.firstPeriodStartMinutes)}',
                style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              if (!timetable.isActive)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.amberSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    l10n.t('과거 보관 시간표 (조회 중)', 'Archived Past Timetable'),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.amberDark),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 주간 정규 시간표 그리드 (월~금)
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // 요일 헤더
              Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: isCompact ? 54 : 78,
                      child: Center(
                        child: Text(l10n.t('교시', 'Per.'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    ...List.generate(5, (i) {
                      final isToday = DateTime.now().weekday == i + 1;
                      return Expanded(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: isToday
                                ? BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(999))
                                : null,
                            child: Text(
                              l10n.t(_kWeekdayKo[i], _kWeekdayEn[i]),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: isToday ? Colors.white : null,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              // 교시 행
              for (final slot in slots) ...[
                Container(
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: borderColor))),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: isCompact ? 54 : 78,
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.22),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('${slot.periodNumber}교시', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Text(
                                formatMinutesOfDay(slot.startMinutes),
                                style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant),
                              ),
                              if (!isCompact)
                                Text(
                                  '~${formatMinutesOfDay(slot.endMinutes)}',
                                  style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                ),
                            ],
                          ),
                        ),
                        ...List.generate(5, (wdIdx) {
                          final wd = wdIdx + 1;
                          final entry = findRegularCell(wd, slot);
                          return Expanded(
                            child: Container(
                              constraints: BoxConstraints(minHeight: isCompact ? 56 : 64),
                              decoration: BoxDecoration(border: Border(left: BorderSide(color: borderColor))),
                              child: InkWell(
                                onTap: () {
                                  if (entry != null) {
                                    _openEntryActionSheet(context, timetable: timetable, profile: profile, entry: entry);
                                  } else {
                                    _openEntryEditorDialog(
                                      context,
                                      timetable: timetable,
                                      profile: profile,
                                      initialWeekday: wd,
                                      initialPeriodNumber: slot.periodNumber,
                                      initialStartMinutes: slot.startMinutes,
                                      initialEndMinutes: slot.endMinutes,
                                      initialKind: TimetableEntryKind.regularClass,
                                    );
                                  }
                                },
                                child: entry == null
                                    ? Center(
                                        child: Icon(
                                          Icons.add_rounded,
                                          size: 14,
                                          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.45),
                                        ),
                                      )
                                    : Container(
                                        margin: const EdgeInsets.all(3),
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: entry.color.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: entry.color.withValues(alpha: 0.35)),
                                        ),
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              entry.subject,
                                              textAlign: TextAlign.center,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: isCompact ? 11.5 : 12.5,
                                                fontWeight: FontWeight.w700,
                                                color: entry.color,
                                              ),
                                            ),
                                            if ((entry.room ?? '').isNotEmpty)
                                              Text(
                                                entry.room!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                                ),
                                              ),
                                            if ((entry.suppliesNote ?? '').isNotEmpty)
                                              const Padding(
                                                padding: EdgeInsets.only(top: 2),
                                                child: Icon(Icons.backpack_outlined, size: 11, color: AppColors.amberDark),
                                              ),
                                          ],
                                        ),
                                      ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                // 점심시간 구분 바
                if (timetable.lunchAfterPeriod > 0 && slot.periodNumber == timetable.lunchAfterPeriod && timetable.lunchMinutes > 0)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.amberSoft.withValues(alpha: 0.55),
                      border: Border(top: BorderSide(color: borderColor)),
                    ),
                    child: Center(
                      child: Text(
                        '🍱 ${l10n.t('점심시간', 'Lunch Break')} (${formatMinutesOfDay(slot.endMinutes)}~${formatMinutesOfDay(slot.endMinutes + timetable.lunchMinutes)})',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.amberDark),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 방과후 · 학원 · 동아리 블록 섹션
        Row(
          children: [
            const Icon(Icons.extension_rounded, size: 18, color: AppColors.primary),
            const SizedBox(width: 6),
            Text(
              l10n.t('방과후 · 학원 · 동아리 활동', 'After-School / Academy / Clubs'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => _openEntryEditorDialog(
                context,
                timetable: timetable,
                profile: profile,
                initialKind: TimetableEntryKind.afterSchool,
              ),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(l10n.t('활동 추가', 'Add')),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (extraEntries.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              l10n.t('방과후 수업이나 학원 일정을 추가하면 다자녀 겹쳐 보기에서 빈 시간이 더 정확히 계산됩니다.', 'Add after-school or academy classes for accurate family free-time calculation.'),
              style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: extraEntries.map((entry) {
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _openEntryActionSheet(context, timetable: timetable, profile: profile, entry: entry),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: entry.color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: entry.color.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: entry.color,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${_kWeekdayKo[entry.weekday - 1]} ${formatMinutesOfDay(entry.startMinutes)}~${formatMinutesOfDay(entry.endMinutes)}',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            l10n.t(entry.kind.labelKo, entry.kind.labelEn),
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: entry.color),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(entry.subject, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      if ((entry.room ?? '').isNotEmpty || (entry.suppliesNote ?? '').isNotEmpty)
                        Text(
                          [if ((entry.room ?? '').isNotEmpty) entry.room!, if ((entry.suppliesNote ?? '').isNotEmpty) '🎒 ${entry.suppliesNote!}'].join(' · '),
                          style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildMultiChildBody(
    BuildContext context, {
    required AppL10n l10n,
    required AppState state,
    required bool isCompact,
  }) {
    final includedProfiles = state.timetableProfiles
        .where((p) => !_excludedOverlayProfileIds.contains(p.id))
        .toList();
    final activeMap = <String, SchoolTimetable>{};
    for (final tt in state.activeTimetables) {
      activeMap[tt.profileId] = tt;
    }
    final includedTimetables = includedProfiles
        .map((p) => activeMap[p.id])
        .whereType<SchoolTimetable>()
        .toList();

    if (_multiChildMode == _MultiChildViewMode.overlay) {
      return _buildFamilyOverlayView(
        context,
        l10n: l10n,
        profiles: includedProfiles,
        activeMap: activeMap,
        timetables: includedTimetables,
        isCompact: isCompact,
      );
    }

    return _buildSideBySideView(
      context,
      l10n: l10n,
      profiles: includedProfiles,
      activeMap: activeMap,
      isCompact: isCompact,
    );
  }

  /// 다자녀 [나란히 보기] (오늘 하교·픽업 요약 + 모바일 요일별 병렬 / 태블릿·데스크탑 주간 병렬)
  Widget _buildSideBySideView(
    BuildContext context, {
    required AppL10n l10n,
    required List<TimetableProfile> profiles,
    required Map<String, SchoolTimetable> activeMap,
    required bool isCompact,
  }) {
    final todayWd = DateTime.now().weekday <= 5 ? DateTime.now().weekday : 1;
    final borderColor = Theme.of(context).colorScheme.outline.withValues(alpha: 0.45);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 오늘의 하교 · 방과후 · 준비물 요약 카드
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.directions_walk_rounded, color: AppColors.primary, size: 19),
                    const SizedBox(width: 6),
                    Text(
                      l10n.t('${_kWeekdayKo[todayWd - 1]}요일 하교 · 학원 · 준비물 요약', '${_kWeekdayEn[todayWd - 1]} Dismissal & Supplies Summary'),
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: profiles.map((p) {
                    final tt = activeMap[p.id];
                    final dayEntries = (tt?.entries.where((e) => e.weekday == todayWd).toList() ?? [])
                      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
                    final regular = dayEntries.where((e) => !e.kind.isExtraActivity).toList();
                    final extra = dayEntries.where((e) => e.kind.isExtraActivity).toList();
                    final dismissal = regular.isNotEmpty ? formatMinutesOfDay(regular.last.endMinutes) : '-';
                    final supplies = dayEntries
                        .map((e) => e.suppliesNote)
                        .whereType<String>()
                        .where((s) => s.isNotEmpty)
                        .toList();

                    return Container(
                      width: isCompact ? double.infinity : 260,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.color.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.color.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.displayLabel, style: TextStyle(fontWeight: FontWeight.w700, color: p.color)),
                          const SizedBox(height: 4),
                          Text(
                            '🏫 정규 하교: $dismissal${extra.isNotEmpty ? ' · 이후 ${extra.map((e) => '${e.subject}(${formatMinutesOfDay(e.startMinutes)})').join(', ')}' : ''}',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          if (supplies.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text('🎒 준비물: ${supplies.join(', ')}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.amberDark)),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        if (isCompact) ...[
          // 스마트폰: 월~금 요일 선택 + 자녀별 병렬 타임라인 컬럼
          Row(
            children: List.generate(5, (i) {
              final wd = i + 1;
              final selected = _mobileSelectedWeekday == wd;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: ChoiceChip(
                    selected: selected,
                    showCheckmark: false,
                    label: Center(child: Text(_kWeekdayKo[i], style: const TextStyle(fontWeight: FontWeight.w700))),
                    onSelected: (_) => setState(() => _mobileSelectedWeekday = wd),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: profiles.map((p) {
              final tt = activeMap[p.id];
              final entries = (tt?.entries.where((e) => e.weekday == _mobileSelectedWeekday).toList() ?? [])
                ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor, width: 1.2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(radius: 5, backgroundColor: p.color),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(p.displayLabel, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.color), overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                      const Divider(height: 14),
                      if (entries.isEmpty)
                        Text(l10n.t('일정 없음', 'No classes'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant))
                      else
                        ...entries.map((e) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: tt != null ? () => _openEntryActionSheet(context, timetable: tt, profile: p, entry: e) : null,
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: p.color.withValues(alpha: e.kind.isExtraActivity ? 0.16 : 0.08),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: p.color.withValues(alpha: 0.3)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${formatMinutesOfDay(e.startMinutes)}~${formatMinutesOfDay(e.endMinutes)}',
                                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: p.color),
                                      ),
                                      Text(e.subject, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                ),
                              ),
                            )),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ] else ...[
          // 태블릿·데스크탑: 자녀별 주간 시간표 카드를 나란히 배치
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: profiles.map((p) {
              final tt = activeMap[p.id];
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(radius: 6, backgroundColor: p.color),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${p.displayLabel} · ${tt?.title ?? ''}',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.color),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 18),
                          for (int wd = 1; wd <= 5; wd++) ...[
                            Builder(
                              builder: (ctx) {
                                final dayEntries = (tt?.entries.where((e) => e.weekday == wd).toList() ?? [])
                                  ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: 28,
                                        child: Text(_kWeekdayKo[wd - 1], style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                      ),
                                      Expanded(
                                        child: dayEntries.isEmpty
                                            ? Text('-', style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant))
                                            : Wrap(
                                                spacing: 5,
                                                runSpacing: 5,
                                                children: dayEntries.map((e) {
                                                  return InkWell(
                                                    borderRadius: BorderRadius.circular(8),
                                                    onTap: tt != null ? () => _openEntryActionSheet(context, timetable: tt, profile: p, entry: e) : null,
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                      decoration: BoxDecoration(
                                                        color: p.color.withValues(alpha: e.kind.isExtraActivity ? 0.18 : 0.09),
                                                        borderRadius: BorderRadius.circular(8),
                                                        border: Border.all(color: p.color.withValues(alpha: 0.3)),
                                                      ),
                                                      child: Text(
                                                        '${e.subject} ${formatMinutesOfDay(e.startMinutes)}',
                                                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.color),
                                                      ),
                                                    ),
                                                  );
                                                }).toList(),
                                              ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }

  /// 다자녀 [겹쳐 보기 · 가족 공통 빈 시간 찾기]
  Widget _buildFamilyOverlayView(
    BuildContext context, {
    required AppL10n l10n,
    required List<TimetableProfile> profiles,
    required Map<String, SchoolTimetable> activeMap,
    required List<SchoolTimetable> timetables,
    required bool isCompact,
  }) {
    final freeSlots = TimetableFreeSlotEngine.findCommonFreeSlots(
      timetables: timetables,
      dayStartMin: 9 * 60,
      dayEndMin: 20 * 60,
      minDurationMin: _minFreeMinutes,
    );
    final borderColor = Theme.of(context).colorScheme.outline.withValues(alpha: 0.45);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 가족 공통 빈 시간 추천 카드 (1탭 [+ 가족 모임 잡기])
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.emeraldSoft.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.emerald.withValues(alpha: 0.45), width: 1.2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.event_available_rounded, color: AppColors.emerald, size: 19),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l10n.t(
                        '가족 모두 빈 시간 (${profiles.map((p) => p.name).join(' · ')} 기준 · 09:00~20:00)',
                        'Common Free Time (${profiles.map((p) => p.name).join(', ')})',
                      ),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.emerald),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (freeSlots.isEmpty)
                Text(
                  l10n.t('선택한 조건($_minFreeMinutes분 이상)에 맞는 공통 빈 시간이 없습니다.', 'No common free slots found.'),
                  style: const TextStyle(fontSize: 12.5),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: freeSlots.map((slot) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.emerald.withValues(alpha: 0.5)),
                      ),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_kWeekdayKo[slot.weekday - 1]}요일 ${slot.rangeLabel}',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                              Text(
                                '✨ 모두 빈 시간 (${slot.durationLabelKo})',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.emerald),
                              ),
                            ],
                          ),
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.emeraldSoft,
                              foregroundColor: AppColors.emerald,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => _bookFamilyEventFromFreeSlot(context, slot, profiles),
                            child: Text(l10n.t('+ 가족 모임 잡기', '+ Book Family Event'), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 통합 중첩(오버레이) 월~금 주간 그리드
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // 범례 헤더
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(l10n.t('월~금 통합 중첩 시간표', 'Mon–Fri Family Overlay'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                    ...profiles.map((p) => Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(width: 10, height: 10, decoration: BoxDecoration(color: p.color, shape: BoxShape.circle)),
                            const SizedBox(width: 4),
                            Text(p.displayLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ],
                        )),
                    if (_highlightCommonFree)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: AppColors.emeraldSoft,
                              border: Border.all(color: AppColors.emerald, width: 1.5),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(l10n.t('모두 빈 시간', 'Common Free'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.emerald)),
                        ],
                      ),
                  ],
                ),
              ),

              // 월~금 5개 요일별 통합 타임라인 카드 (모바일: 세로 스택, 태블릿/데스크탑: 5열)
              if (isCompact)
                Column(
                  children: List.generate(5, (i) {
                    final wd = i + 1;
                    return _buildOverlayDayColumn(
                      context,
                      l10n: l10n,
                      weekday: wd,
                      profiles: profiles,
                      activeMap: activeMap,
                      dayFreeSlots: freeSlots.where((s) => s.weekday == wd).toList(),
                      borderColor: borderColor,
                      isHorizontalStack: true,
                    );
                  }),
                )
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: List.generate(5, (i) {
                      final wd = i + 1;
                      return Expanded(
                        child: _buildOverlayDayColumn(
                          context,
                          l10n: l10n,
                          weekday: wd,
                          profiles: profiles,
                          activeMap: activeMap,
                          dayFreeSlots: freeSlots.where((s) => s.weekday == wd).toList(),
                          borderColor: borderColor,
                          isHorizontalStack: false,
                        ),
                      );
                    }),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOverlayDayColumn(
    BuildContext context, {
    required AppL10n l10n,
    required int weekday,
    required List<TimetableProfile> profiles,
    required Map<String, SchoolTimetable> activeMap,
    required List<CommonFreeSlot> dayFreeSlots,
    required Color borderColor,
    required bool isHorizontalStack,
  }) {
    final items = <_OverlayTimelineItem>[];
    for (final p in profiles) {
      final tt = activeMap[p.id];
      if (tt == null) continue;
      for (final e in tt.entries.where((e) => e.weekday == weekday)) {
        items.add(_OverlayTimelineItem.busy(profile: p, timetable: tt, entry: e));
      }
    }
    if (_highlightCommonFree) {
      for (final slot in dayFreeSlots) {
        items.add(_OverlayTimelineItem.free(freeSlot: slot));
      }
    }
    items.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

    return Container(
      decoration: BoxDecoration(
        border: isHorizontalStack
            ? Border(top: BorderSide(color: borderColor))
            : Border(
                top: BorderSide(color: borderColor),
                left: weekday > 1 ? BorderSide(color: borderColor) : BorderSide.none,
              ),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${_kWeekdayKo[weekday - 1]}요일',
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              if (dayFreeSlots.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.emeraldSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '빈 ${dayFreeSlots.length}',
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.emerald),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text(l10n.t('일정 없음', 'No classes'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant))
          else
            ...items.map((item) {
              if (item.freeSlot != null) {
                final slot = item.freeSlot!;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _bookFamilyEventFromFreeSlot(context, slot, profiles),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.emeraldSoft.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.emerald, width: 1.3),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '✨ 모두 빈 시간 (${slot.durationLabelKo})',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.emerald),
                          ),
                          Text(
                            '${slot.rangeLabel} · 탭하여 가족 모임 잡기',
                            style: TextStyle(fontSize: 10.5, color: Theme.of(context).colorScheme.onSurface),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              final p = item.profile!;
              final e = item.entry!;
              return Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _openEntryActionSheet(context, timetable: item.timetable!, profile: p, entry: e),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: p.color.withValues(alpha: e.kind.isExtraActivity ? 0.16 : 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border(left: BorderSide(color: p.color, width: 3.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              p.name,
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: p.color),
                            ),
                            const Spacer(),
                            Text(
                              '${formatMinutesOfDay(e.startMinutes)}~${formatMinutesOfDay(e.endMinutes)}',
                              style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                        Text(
                          e.subject,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _OverlayTimelineItem {
  final TimetableProfile? profile;
  final SchoolTimetable? timetable;
  final TimetableEntry? entry;
  final CommonFreeSlot? freeSlot;

  const _OverlayTimelineItem.busy({
    required TimetableProfile this.profile,
    required SchoolTimetable this.timetable,
    required TimetableEntry this.entry,
  }) : freeSlot = null;

  const _OverlayTimelineItem.free({required CommonFreeSlot this.freeSlot})
      : profile = null,
        timetable = null,
        entry = null;

  int get startMinutes => entry?.startMinutes ?? freeSlot!.startMinutes;
}
