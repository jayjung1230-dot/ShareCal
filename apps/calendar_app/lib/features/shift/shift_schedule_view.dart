import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/models/shift_models.dart';
import 'shift_share_card_dialog.dart';

/// 🩺 교대 · 유연 근무표 전용 탭 (Module 12)
/// - 1탭 근무 도장 + 매 입력 시 1탭 식사·휴게시간 선택 (없음/30분/1시간/점심+저녁 1.5h/2시간)
/// - 주/월 교대 패턴 자동 채우기
/// - 근로기준법 제56조 기준 월별 주간·연장·심야·휴일 근무시간 집계 + 선택형 예상 수당 계산
class ShiftScheduleTabView extends ConsumerStatefulWidget {
  const ShiftScheduleTabView({super.key});

  @override
  ConsumerState<ShiftScheduleTabView> createState() => _ShiftScheduleTabViewState();
}

class _ShiftScheduleTabViewState extends ConsumerState<ShiftScheduleTabView> {
  late DateTime _focusedMonth;
  String? _selectedPresetId; // null이면 '상세 편집 모드', 값이 있으면 '1탭 도장 모드'
  int? _selectedBreakOverride; // null = 프리셋 기본값, 0/30/60/90/120 = 사용자 선택

  static const List<(String labelKo, String labelEn, int? minutes)> _breakOptions = [
    ('프리셋 기본', 'Preset', null),
    ('없음', 'None', 0),
    ('30분', '30m', 30),
    ('1시간', '1h', 60),
    ('1.5h (점심+저녁)', '1.5h (2 meals)', 90),
    ('2시간', '2h', 120),
  ];

  static const List<int> _presetPalette = [
    0xFF3B6B8C,
    0xFFC28B2C,
    0xFF3B6B8C,
    0xFF3E8064,
    0xFFD4653F,
    0xFF14B8A6,
    0xFF7D6B5D,
    0xFF94A3B8,
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month, 1);
  }

  String _formatHm(int minutes) {
    final m = minutes.clamp(0, 1439);
    final hh = (m ~/ 60).toString().padLeft(2, '0');
    final mm = (m % 60).toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _formatBreakShort(int minutes) {
    if (minutes <= 0) return '휴게0';
    if (minutes % 60 == 0) return '-${minutes ~/ 60}h';
    if (minutes == 90) return '-1.5h';
    return '-${minutes}m';
  }

  String _formatWon(int won) {
    final s = won.abs().toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return '${won < 0 ? '-' : ''}$buf원';
  }

  bool _isKoreanHolidayOrSunday(DateTime d) {
    if (d.weekday == DateTime.sunday) return true;
    return CalendarLayoutEngine.getKoreanHoliday(d) != null;
  }

  Future<void> _openPayConfigDialog(BuildContext context, ShiftPayConfig current) async {
    final l10n = AppL10n.of(context);
    var payType = current.payType;
    var includeWeeklyHolidayPay = current.includeWeeklyHolidayPay;
    var isOverFiveEmployees = current.isOverFiveEmployees;
    final salaryCtrl = TextEditingController(
      text: current.monthlySalaryWon > 0 ? '${current.monthlySalaryWon}' : '',
    );
    final stdHoursCtrl = TextEditingController(text: '${current.monthlyStandardHours}');
    final hourlyCtrl = TextEditingController(
      text: current.hourlyWageInputWon > 0 ? '${current.hourlyWageInputWon}' : '',
    );
    try {
      await showAdaptiveModal<void>(
        context: context,
        maxWidth: 460,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.t('예상 급여 · 수당 설정', 'Salary & Wage Config'),
                          style: AppTypography.sectionTitle,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  Text(
                    l10n.t(
                      '금액을 비워두면 근무 일수·시간만 집계하며, 입력 시 월급제(풀타임) 또는 시급제(파트타임) 기준으로 자동 계산합니다.',
                      'Leave blank to track hours only, or choose Monthly (Full-Time) or Hourly (Part-Time).',
                    ),
                    style: AppTypography.caption,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ShiftPayType>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: ShiftPayType.monthly,
                          label: Text(l10n.t('월급제 (풀타임)', 'Monthly (Full-Time)')),
                        ),
                        ButtonSegment(
                          value: ShiftPayType.hourly,
                          label: Text(l10n.t('시급제 (파트타임)', 'Hourly (Part-Time)')),
                        ),
                      ],
                      selected: {payType},
                      onSelectionChanged: (s) => setModalState(() => payType = s.first),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (payType == ShiftPayType.monthly) ...[
                    TextField(
                      controller: salaryCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: l10n.t('월급 · 통상임금 (원 · 선택)', 'Monthly Salary (KRW)'),
                        hintText: '예: 3000000',
                        suffixText: '원',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: stdHoursCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: l10n.t('월 기준 소정근로시간 (기본 209시간)', 'Monthly Standard Hours (Default 209)'),
                        hintText: '209',
                        suffixText: l10n.t('시간', 'h'),
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: hourlyCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: l10n.t('시급 (원 · 선택)', 'Hourly Wage (KRW)'),
                        hintText: '예: 10500',
                        suffixText: '원',
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        l10n.t('주휴수당 자동 계산 (주 15시간 이상)', 'Include Weekly Holiday Pay (15h+/wk)'),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      subtitle: Text(
                        l10n.t('월~일 기준 15시간 이상 근무한 주마다 비례 산출', 'Pro-rated per Mon–Sun week with 15h+ net hours'),
                        style: AppTypography.caption,
                      ),
                      value: includeWeeklyHolidayPay,
                      onChanged: (v) => setModalState(() => includeWeeklyHolidayPay = v),
                    ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      l10n.t('5인 이상 사업장 (연장·심야·휴일 가산 적용)', '5+ Employees (Overtime/Night/Holiday Premium)'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    subtitle: Text(
                      l10n.t('5인 미만 사업장은 끄면 가산수당 없이 기본급·주휴수당만 계산됩니다.', 'Turn off for <5 employees (no statutory 1.5x premium).'),
                      style: AppTypography.caption,
                    ),
                    value: isOverFiveEmployees,
                    onChanged: (v) => setModalState(() => isOverFiveEmployees = v),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () {
                          ref.read(appStateProvider.notifier).updateShiftPayConfig(
                                const ShiftPayConfig(),
                              );
                          Navigator.of(ctx).pop();
                        },
                        child: Text(l10n.t('초기화', 'Reset')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () {
                          final sal = int.tryParse(salaryCtrl.text.replaceAll(',', '').trim()) ?? 0;
                          final hrs = int.tryParse(stdHoursCtrl.text.trim()) ?? 209;
                          final hrWage = int.tryParse(hourlyCtrl.text.replaceAll(',', '').trim()) ?? 0;
                          ref.read(appStateProvider.notifier).updateShiftPayConfig(
                                ShiftPayConfig(
                                  payType: payType,
                                  monthlySalaryWon: sal.clamp(0, 999999999),
                                  monthlyStandardHours: hrs.clamp(40, 400),
                                  hourlyWageInputWon: hrWage.clamp(0, 10000000),
                                  includeWeeklyHolidayPay: includeWeeklyHolidayPay,
                                  isOverFiveEmployees: isOverFiveEmployees,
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
          ),
        ),
      );
    } finally {
      salaryCtrl.dispose();
      stdHoursCtrl.dispose();
      hourlyCtrl.dispose();
    }
  }

  Future<void> _openPresetEditorDialog(
    BuildContext context, {
    ShiftTypePreset? existing,
  }) async {
    final l10n = AppL10n.of(context);
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final labelCtrl = TextEditingController(text: existing?.label ?? '');
    var startTime = existing != null
        ? TimeOfDay(hour: existing.startMinutes ~/ 60, minute: existing.startMinutes % 60)
        : const TimeOfDay(hour: 9, minute: 0);
    var endTime = existing != null
        ? TimeOfDay(hour: existing.endMinutes ~/ 60, minute: existing.endMinutes % 60)
        : const TimeOfDay(hour: 18, minute: 0);
    var defaultBreak = existing?.defaultBreakMinutes ?? 60;
    var colorValue = existing?.colorValue ?? _presetPalette.first;
    var isOff = existing?.isOff ?? false;

    try {
      await showAdaptiveModal<void>(
        context: context,
        maxWidth: 440,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          existing == null
                              ? l10n.t('새 근무 도장 추가', 'New Shift Stamp')
                              : l10n.t('근무 도장 수정', 'Edit Shift Stamp'),
                          style: AppTypography.sectionTitle,
                        ),
                      ),
                      if (existing != null && ref.read(appStateProvider).shiftPresets.length > 1)
                        IconButton(
                          tooltip: l10n.t('도장 삭제', 'Delete Stamp'),
                          onPressed: () {
                            ref.read(appStateProvider.notifier).deleteShiftPreset(existing.id);
                            if (_selectedPresetId == existing.id) {
                              setState(() => _selectedPresetId = null);
                            }
                            Navigator.of(ctx).pop();
                          },
                          icon: const Icon(Icons.delete_outline_rounded, color: AppColors.coral, size: 20),
                        ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SizedBox(
                        width: 100,
                        child: TextField(
                          controller: codeCtrl,
                          decoration: InputDecoration(
                            labelText: l10n.t('약어', 'Code'),
                            hintText: 'D / E / N',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: labelCtrl,
                          decoration: InputDecoration(
                            labelText: l10n.t('근무명', 'Label'),
                            hintText: '예: 주간, 당직, 반차',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(l10n.t('휴무(OFF) 도장으로 설정', 'Mark as Day Off (OFF)')),
                    value: isOff,
                    onChanged: (v) => setModalState(() => isOff = v),
                  ),
                  if (!isOff) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          style: AppButtonStyles.toolbarOutlined,
                          onPressed: () async {
                            final t = await showTimePicker(context: ctx, initialTime: startTime);
                            if (t != null) setModalState(() => startTime = t);
                          },
                          icon: const Icon(Icons.login_rounded, size: 15),
                          label: Text('${l10n.t('출근', 'In')} ${_formatHm(startTime.hour * 60 + startTime.minute)}'),
                        ),
                        OutlinedButton.icon(
                          style: AppButtonStyles.toolbarOutlined,
                          onPressed: () async {
                            final t = await showTimePicker(context: ctx, initialTime: endTime);
                            if (t != null) setModalState(() => endTime = t);
                          },
                          icon: const Icon(Icons.logout_rounded, size: 15),
                          label: Text('${l10n.t('퇴근', 'Out')} ${_formatHm(endTime.hour * 60 + endTime.minute)}'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(l10n.t('기본 식사·휴게시간', 'Default Meal / Break'), style: AppTypography.cardTitle),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final mins in const [0, 30, 60, 90, 120])
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(mins == 0 ? '없음' : (mins == 90 ? '1.5h' : '$mins분')),
                            selected: defaultBreak == mins,
                            onSelected: (_) => setModalState(() => defaultBreak = mins),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(l10n.t('도장 색상', 'Color'), style: AppTypography.cardTitle),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in _presetPalette)
                        InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => setModalState(() => colorValue = c),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: Color(c),
                              shape: BoxShape.circle,
                              border: colorValue == c
                                  ? Border.all(
                                      color: Theme.of(ctx).colorScheme.onSurface,
                                      width: 2.5,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                    ],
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
                          final code = codeCtrl.text.trim();
                          if (code.isEmpty) return;
                          ref.read(appStateProvider.notifier).saveShiftPreset(
                                ShiftTypePreset(
                                  id: existing?.id ?? '',
                                  code: code,
                                  label: labelCtrl.text.trim().isEmpty ? code : labelCtrl.text.trim(),
                                  startMinutes: isOff ? 0 : startTime.hour * 60 + startTime.minute,
                                  endMinutes: isOff ? 0 : endTime.hour * 60 + endTime.minute,
                                  defaultBreakMinutes: isOff ? 0 : defaultBreak,
                                  colorValue: colorValue,
                                  isOff: isOff,
                                  updatedAtMs: DateTime.now().millisecondsSinceEpoch,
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
          ),
        ),
      );
    } finally {
      codeCtrl.dispose();
      labelCtrl.dispose();
    }
  }

  Future<void> _openDayDetailSheet(
    BuildContext context,
    DateTime date,
    ShiftAssignment? existing,
    List<ShiftTypePreset> presets,
  ) async {
    final l10n = AppL10n.of(context);
    final memoCtrl = TextEditingController(text: existing?.memo ?? '');
    var code = existing?.code ?? '근무';
    var label = existing?.label ?? '직접 입력';
    var startTime = existing != null && !existing.isOff
        ? TimeOfDay(hour: existing.startMinutes ~/ 60, minute: existing.startMinutes % 60)
        : const TimeOfDay(hour: 9, minute: 0);
    var endTime = existing != null && !existing.isOff
        ? TimeOfDay(hour: existing.endMinutes ~/ 60, minute: existing.endMinutes % 60)
        : const TimeOfDay(hour: 18, minute: 0);
    var breakMinutes = existing?.breakMinutes ?? (_selectedBreakOverride ?? 60);
    var colorValue = existing?.colorValue ?? 0xFF3B6B8C;
    var isOff = existing?.isOff ?? false;

    try {
      await showAdaptiveModal<void>(
        context: context,
        maxWidth: 460,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
            final startMins = startTime.hour * 60 + startTime.minute;
            final endMins = endTime.hour * 60 + endTime.minute;
            final preview = ShiftAssignment(
              dateKey: ShiftLaborEngine.formatDateKey(date),
              presetId: 'preview',
              code: code,
              label: label,
              startMinutes: startMins,
              endMinutes: endMins,
              breakMinutes: isOff ? 0 : breakMinutes,
              colorValue: colorValue,
              isOff: isOff,
              updatedAtMs: 0,
            );
            final nightMins = ShiftLaborEngine.computeNightMinutes(preview);

            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')} ${l10n.t('근무 입력', 'Shift Entry')}',
                            style: AppTypography.sectionTitle,
                          ),
                        ),
                        if (existing != null)
                          IconButton(
                            tooltip: l10n.t('이 날짜 근무 삭제', 'Clear Shift'),
                            onPressed: () {
                              ref.read(appStateProvider.notifier).clearShiftOnDate(date);
                              Navigator.of(ctx).pop();
                            },
                            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.coral, size: 20),
                          ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(l10n.t('1탭 프리셋 적용', 'Quick Preset'), style: AppTypography.cardTitle),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in presets)
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            avatar: CircleAvatar(radius: 5, backgroundColor: Color(p.colorValue)),
                            label: Text('${p.code} ${p.label}'),
                            selected: code == p.code && isOff == p.isOff,
                            onSelected: (_) => setModalState(() {
                              code = p.code;
                              label = p.label;
                              isOff = p.isOff;
                              colorValue = p.colorValue;
                              if (!p.isOff) {
                                startTime = TimeOfDay(
                                  hour: p.startMinutes ~/ 60,
                                  minute: p.startMinutes % 60,
                                );
                                endTime = TimeOfDay(
                                  hour: p.endMinutes ~/ 60,
                                  minute: p.endMinutes % 60,
                                );
                                breakMinutes = _selectedBreakOverride ?? p.defaultBreakMinutes;
                              } else {
                                breakMinutes = 0;
                              }
                            }),
                          ),
                      ],
                    ),
                    if (!isOff) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            style: AppButtonStyles.toolbarOutlined,
                            onPressed: () async {
                              final t = await showTimePicker(context: ctx, initialTime: startTime);
                              if (t != null) setModalState(() => startTime = t);
                            },
                            icon: const Icon(Icons.login_rounded, size: 15),
                            label: Text('${l10n.t('출근', 'Start')} ${_formatHm(startMins)}'),
                          ),
                          OutlinedButton.icon(
                            style: AppButtonStyles.toolbarOutlined,
                            onPressed: () async {
                              final t = await showTimePicker(context: ctx, initialTime: endTime);
                              if (t != null) setModalState(() => endTime = t);
                            },
                            icon: const Icon(Icons.logout_rounded, size: 15),
                            label: Text('${l10n.t('퇴근', 'End')} ${_formatHm(endMins)}'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.t('식사 · 휴게시간 선택', 'Meal / Break Deduction'),
                        style: AppTypography.cardTitle,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final opt in const [
                            ('없음', 0),
                            ('30분', 30),
                            ('1시간', 60),
                            ('1.5h (점심+저녁)', 90),
                            ('2시간', 120),
                          ])
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(opt.$1),
                              selected: breakMinutes == opt.$2,
                              onSelected: (_) => setModalState(() => breakMinutes = opt.$2),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Theme.of(ctx).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(AppRadius.button),
                        ),
                        child: Text(
                          '실근무 ${ShiftLaborEngine.formatMinutesHm(preview.netWorkMinutes)}'
                          '${nightMins > 0 ? ' · 심야 ${ShiftLaborEngine.formatMinutesHm(nightMins)}' : ''}'
                          '${preview.netWorkMinutes > 480 ? ' · 연장 ${ShiftLaborEngine.formatMinutesHm(preview.netWorkMinutes - 480)}' : ''}',
                          style: AppTypography.caption.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: memoCtrl,
                      decoration: InputDecoration(
                        labelText: l10n.t('메모 (예: 대타, 야근 식대, 인수인계 · 선택)', 'Memo (Optional)'),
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
                            ref.read(appStateProvider.notifier).assignCustomShiftToDate(
                                  date: date,
                                  code: code,
                                  label: label,
                                  startMinutes: startMins,
                                  endMinutes: endMins,
                                  breakMinutes: isOff ? 0 : breakMinutes,
                                  colorValue: colorValue,
                                  isOff: isOff,
                                  memo: memoCtrl.text.trim(),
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
      memoCtrl.dispose();
    }
  }

  Future<void> _openPatternFillDialog(
    BuildContext context,
    List<ShiftTypePreset> presets,
  ) async {
    final l10n = AppL10n.of(context);
    var startDate = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    var daysCount = DateUtils.getDaysInMonth(_focusedMonth.year, _focusedMonth.month);
    final pattern = <ShiftTypePreset>[];
    int? patternBreak = _selectedBreakOverride;

    await showAdaptiveModal<void>(
      context: context,
      maxWidth: 480,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.t('교대 패턴 자동 채우기', 'Auto-Fill Shift Pattern'),
                        style: AppTypography.sectionTitle,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                Text(
                  l10n.t(
                    '아래 도장을 순서대로 눌러 패턴을 만든 뒤(예: D-D-E-E-N-N-OFF-OFF) 기간에 일괄 적용하세요.',
                    'Tap stamps in order to build a repeating cycle, then apply across a week or month.',
                  ),
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in presets)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: CircleAvatar(radius: 5, backgroundColor: Color(p.colorValue)),
                        label: Text('+ ${p.code}'),
                        onPressed: () {
                          if (pattern.length < 28) {
                            setModalState(() => pattern.add(p));
                          }
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                  child: pattern.isEmpty
                      ? Text(
                          l10n.t('아직 패턴이 비어 있습니다. 위 도장을 눌러 순서대로 추가하세요.', 'Pattern is empty.'),
                          style: AppTypography.caption,
                        )
                      : Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (int i = 0; i < pattern.length; i++)
                              InputChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(pattern[i].code, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                onDeleted: () => setModalState(() => pattern.removeAt(i)),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      style: AppButtonStyles.toolbarOutlined,
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: startDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setModalState(() => startDate = DateTime(picked.year, picked.month, picked.day));
                        }
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 14),
                      label: Text('${l10n.t('시작', 'Start')} ${startDate.month}/${startDate.day}'),
                    ),
                    for (final dOpt in [
                      ('1주 (7일)', 7),
                      ('2주 (14일)', 14),
                      ('1개월 (${DateUtils.getDaysInMonth(_focusedMonth.year, _focusedMonth.month)}일)', DateUtils.getDaysInMonth(_focusedMonth.year, _focusedMonth.month)),
                    ])
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(dOpt.$1),
                        selected: daysCount == dOpt.$2,
                        onSelected: (_) => setModalState(() => daysCount = dOpt.$2),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(l10n.t('패턴 식사·휴게시간', 'Break for Pattern'), style: AppTypography.cardTitle),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final opt in _breakOptions)
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(l10n.t(opt.$1, opt.$2)),
                        selected: patternBreak == opt.$3,
                        onSelected: (_) => setModalState(() => patternBreak = opt.$3),
                      ),
                  ],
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
                      onPressed: pattern.isEmpty
                          ? null
                          : () {
                              ref.read(appStateProvider.notifier).applyShiftPattern(
                                    startDate: startDate,
                                    daysCount: daysCount,
                                    pattern: pattern,
                                    breakMinutesOverride: patternBreak,
                                  );
                              Navigator.of(ctx).pop();
                            },
                      child: Text(l10n.t('일괄 채우기', 'Apply Pattern')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final presets = state.shiftPresets;
    final visibleAssignments = state.visibleShiftAssignments;
    final assignmentMap = {for (final a in visibleAssignments) a.dateKey: a};

    final activePreset = _selectedPresetId == null
        ? null
        : presets.cast<ShiftTypePreset?>().firstWhere(
              (p) => p?.id == _selectedPresetId,
              orElse: () => null,
            );

    final summary = ShiftLaborEngine.computeMonthlySummary(
      year: _focusedMonth.year,
      month: _focusedMonth.month,
      assignments: visibleAssignments,
      payConfig: state.shiftPayConfig,
      isHolidayChecker: _isKoreanHolidayOrSunday,
    );

    final daysInMonth = DateUtils.getDaysInMonth(_focusedMonth.year, _focusedMonth.month);
    final firstWeekday = DateTime(_focusedMonth.year, _focusedMonth.month, 1).weekday % 7; // Sun=0
    final totalCells = ((firstWeekday + daysInMonth + 6) ~/ 7) * 7;
    final today = DateTime.now();

    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    const weekdayLabels = ['일', '월', '화', '수', '목', '금', '토'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
      children: [
        // 1) 상단 월 이동 + 패턴/급여 툴바
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  style: AppButtonStyles.toolbarIcon,
                  onPressed: () => setState(() {
                    _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1, 1);
                  }),
                  icon: const Icon(Icons.chevron_left_rounded, size: 20),
                ),
                const SizedBox(width: 6),
                Text(
                  '${_focusedMonth.year}년 ${_focusedMonth.month}월',
                  style: AppTypography.pageTitle,
                ),
                const SizedBox(width: 6),
                IconButton(
                  style: AppButtonStyles.toolbarIcon,
                  onPressed: () => setState(() {
                    _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 1);
                  }),
                  icon: const Icon(Icons.chevron_right_rounded, size: 20),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  style: AppButtonStyles.toolbarOutlined,
                  onPressed: () => _openPatternFillDialog(context, presets),
                  icon: const Icon(Icons.repeat_rounded, size: 15),
                  label: Text(l10n.t('패턴 채우기', 'Pattern')),
                ),
                OutlinedButton.icon(
                  style: AppButtonStyles.toolbarOutlined,
                  onPressed: () => _openPayConfigDialog(context, state.shiftPayConfig),
                  icon: const Icon(Icons.payments_outlined, size: 15),
                  label: Text(l10n.t('급여 설정', 'Pay')),
                ),
                FilledButton.icon(
                  style: AppButtonStyles.toolbarFilled,
                  onPressed: () => showShiftShareCardDialog(
                    context,
                    year: _focusedMonth.year,
                    month: _focusedMonth.month,
                    assignments: visibleAssignments,
                    presets: presets,
                    summary: summary,
                  ),
                  icon: const Icon(Icons.share_rounded, size: 15),
                  label: Text(l10n.t('공유', 'Share')),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 2) 1탭 근무 도장 + 매 입력 시 식사·휴게시간 선택 바
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      activePreset == null
                          ? l10n.t('근무 도장을 고르면 날짜 1탭으로 즉시 찍힙니다 (길게 누르면 수정)', 'Pick a stamp to 1-tap fill days (long-press to edit)')
                          : l10n.t('도장 모드 ON: 날짜를 누르면 [${activePreset.code} ${activePreset.label}] 적용', 'Stamp ON: tap any day to apply [${activePreset.code}]'),
                      style: AppTypography.caption.copyWith(
                        color: activePreset != null ? AppColors.primary : null,
                        fontWeight: activePreset != null ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.edit_note_rounded, size: 15),
                    label: Text(l10n.t('상세 입력', 'Detail')),
                    selected: _selectedPresetId == null,
                    onSelected: (_) => setState(() => _selectedPresetId = null),
                  ),
                  for (final p in presets)
                    GestureDetector(
                      onLongPress: () => _openPresetEditorDialog(context, existing: p),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        avatar: CircleAvatar(radius: 5, backgroundColor: Color(p.colorValue)),
                        label: Text('${p.code} ${p.label}'),
                        selected: _selectedPresetId == p.id,
                        onSelected: (sel) => setState(() {
                          _selectedPresetId = sel ? p.id : null;
                        }),
                      ),
                    ),
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.add_rounded, size: 15),
                    label: Text(l10n.t('도장 추가', 'Add')),
                    onPressed: () => _openPresetEditorDialog(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(l10n.t('식사 · 휴게시간', 'Meal / Break'), style: AppTypography.cardTitle),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l10n.t('(입력 시 바로 공제)', '(deducted per entry)'),
                      style: AppTypography.caption,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final opt in _breakOptions)
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(l10n.t(opt.$1, opt.$2)),
                      selected: _selectedBreakOverride == opt.$3,
                      onSelected: (_) => setState(() => _selectedBreakOverride = opt.$3),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2-1) 이번 달 근무가 비어 있을 때만 표시되는 1탭 샘플 체험 가이드
        if (summary.workDays == 0 && summary.offDays == 0 && presets.length >= 3) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.07),
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l10n.t('이번 달 근무표가 비어 있습니다. 샘플로 바로 체험해 볼까요?', 'Try a 1-week sample shift pattern?'),
                  style: AppTypography.caption.copyWith(fontWeight: FontWeight.w700),
                ),
                FilledButton.icon(
                  style: AppButtonStyles.toolbarFilled,
                  onPressed: () {
                    if (presets.isEmpty) return;
                    final d = presets[0];
                    final e = presets.length > 1 ? presets[1] : d;
                    final n = presets.length > 2 ? presets[2] : e;
                    final off = presets.where((p) => p.isOff).firstOrNull ?? presets.last;
                    notifier.applyShiftPattern(
                      startDate: DateTime(_focusedMonth.year, _focusedMonth.month, 1),
                      daysCount: 7,
                      pattern: [d, d, e, e, n, off, off],
                    );
                  },
                  icon: const Icon(Icons.view_week_outlined, size: 15),
                  label: Text(l10n.t('3교대 샘플 1주 채우기', 'Fill 1-Week Sample')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 3) 월별 7열 근무표 달력 그리드
        Container(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  for (int w = 0; w < 7; w++)
                    Expanded(
                      child: Center(
                        child: Text(
                          weekdayLabels[w],
                          style: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.w700,
                            color: w == 0
                                ? AppColors.coral
                                : (w == 6 ? AppColors.sky : null),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              LayoutBuilder(
                builder: (context, gridConstraints) {
                  final cellExtent = gridConstraints.maxWidth >= 720 ? 84.0 : 68.0;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: totalCells,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                      mainAxisExtent: cellExtent,
                    ),
                itemBuilder: (context, idx) {
                  final dayNum = idx - firstWeekday + 1;
                  if (dayNum < 1 || dayNum > daysInMonth) {
                    return const SizedBox.shrink();
                  }
                  final date = DateTime(_focusedMonth.year, _focusedMonth.month, dayNum);
                  final key = ShiftLaborEngine.formatDateKey(date);
                  final shift = assignmentMap[key];
                  final isToday = date.year == today.year &&
                      date.month == today.month &&
                      date.day == today.day;
                  final isHoliday = _isKoreanHolidayOrSunday(date);
                  final isSat = date.weekday == DateTime.saturday;
                  final accent = shift != null ? Color(shift.colorValue) : null;

                  return InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                    onTap: () {
                      if (activePreset != null) {
                        notifier.assignShiftToDate(
                          date: date,
                          preset: activePreset,
                          breakMinutesOverride: _selectedBreakOverride,
                        );
                      } else {
                        _openDayDetailSheet(context, date, shift, presets);
                      }
                    },
                    onLongPress: () => _openDayDetailSheet(context, date, shift, presets),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                      decoration: BoxDecoration(
                        color: shift != null
                            ? accent!.withValues(alpha: isDark ? 0.24 : 0.14)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.button),
                        border: Border.all(
                          color: isToday
                              ? AppColors.primary
                              : (shift != null
                                  ? accent!.withValues(alpha: 0.5)
                                  : borderColor.withValues(alpha: 0.5)),
                          width: isToday ? 1.8 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$dayNum',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isToday ? FontWeight.w600 : FontWeight.w600,
                              color: isHoliday
                                  ? AppColors.coral
                                  : (isSat ? AppColors.sky : null),
                            ),
                          ),
                          if (shift != null) ...[
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  shift.code,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                shift.isOff ? '휴무' : _formatBreakShort(shift.breakMinutes),
                                style: TextStyle(
                                  fontSize: 9,
                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ] else
                            const SizedBox(height: 18),
                        ],
                      ),
                    ),
                  );
                },
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4) 근로기준법 제56조 기준 월별 근무시간 & 예상 수당 요약 카드
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_focusedMonth.month}${l10n.t('월 근무 요약', ' Shift Summary')}',
                      style: AppTypography.sectionTitle,
                    ),
                  ),
                  Text(
                    '${l10n.t('근무', 'Work')} ${summary.workDays}일 · OFF ${summary.offDays}일',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MetricTile(
                    label: l10n.t('총 실근무', 'Total Net'),
                    value: ShiftLaborEngine.formatMinutesHm(summary.totalNetMinutes),
                    accent: AppColors.primary,
                    isDark: isDark,
                  ),
                  _MetricTile(
                    label: l10n.t('주간 소정', 'Regular Day'),
                    value: ShiftLaborEngine.formatMinutesHm(summary.regularDayMinutes),
                    accent: AppColors.sky,
                    isDark: isDark,
                  ),
                  _MetricTile(
                    label: l10n.t('연장 (>8h · 1.5x)', 'Overtime (1.5x)'),
                    value: ShiftLaborEngine.formatMinutesHm(summary.overtimeMinutes),
                    accent: AppColors.amberDark,
                    isDark: isDark,
                  ),
                  _MetricTile(
                    label: l10n.t('심야 (22~06 · +0.5x)', 'Night (+0.5x)'),
                    value: ShiftLaborEngine.formatMinutesHm(summary.nightMinutes),
                    accent: const Color(0xFF3B6B8C),
                    isDark: isDark,
                  ),
                  _MetricTile(
                    label: l10n.t('휴일 근로', 'Holiday'),
                    value: ShiftLaborEngine.formatMinutesHm(summary.holidayMinutes),
                    accent: AppColors.coral,
                    isDark: isDark,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (state.shiftPayConfig.isConfigured) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: isDark ? 0.2 : 0.08),
                    borderRadius: BorderRadius.circular(AppRadius.button),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (state.shiftPayConfig.payType == ShiftPayType.hourly) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Text(
                              l10n.t('이번 달 예상 총 급여 (시급제)', 'Est. Monthly Total (Hourly)'),
                              style: AppTypography.cardTitle,
                            ),
                            Text(
                              _formatWon(summary.estimatedTotalPayWon),
                              style: AppTypography.sectionTitle.copyWith(color: AppColors.primary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '시급 ${_formatWon(summary.hourlyWageWon)} · 기본급 ${_formatWon(summary.basePayWon)}'
                          '${state.shiftPayConfig.includeWeeklyHolidayPay ? ' · 주휴수당(${summary.weeklyHolidayEligibleWeeks}주) ${_formatWon(summary.weeklyHolidayPayWon)}' : ''}'
                          '${state.shiftPayConfig.isOverFiveEmployees ? ' · 가산 ${_formatWon(summary.estimatedExtraPayWon)}' : ' · 5인 미만(가산 없음)'}',
                          style: AppTypography.caption,
                        ),
                      ] else ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Text(
                              l10n.t('예상 추가 가산수당 (월급제)', 'Est. Extra Allowance (Monthly)'),
                              style: AppTypography.cardTitle,
                            ),
                            Text(
                              _formatWon(summary.estimatedExtraPayWon),
                              style: AppTypography.sectionTitle.copyWith(color: AppColors.primary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${l10n.t('통상시급', 'Hourly')} ${_formatWon(summary.hourlyWageWon)} '
                          '(${_formatWon(state.shiftPayConfig.monthlySalaryWon)} ÷ ${state.shiftPayConfig.monthlyStandardHours}h)'
                          '${state.shiftPayConfig.isOverFiveEmployees ? '' : ' · 5인 미만'}',
                          style: AppTypography.caption,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 6),
              ] else ...[
                TextButton.icon(
                  onPressed: () => _openPayConfigDialog(context, state.shiftPayConfig),
                  icon: const Icon(Icons.calculate_outlined, size: 16),
                  label: Text(l10n.t('월급 · 시급 입력하고 예상 급여/수당 계산하기 (선택)', 'Set monthly or hourly pay to estimate wages (optional)')),
                ),
              ],
              Text(
                l10n.t(
                  '* 근로기준법 제56조 기준 단순 참고용 계산이며, 5인 미만 사업장·포괄임금제·취업규칙에 따라 실제 수당과 다를 수 있습니다.',
                  '* Reference estimate under Korean Labor Standards Act Art. 56; actual payroll may vary by contract.',
                ),
                style: AppTypography.caption.copyWith(fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  final bool isDark;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.accent,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 100),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : accent,
            ),
          ),
        ],
      ),
    );
  }
}
