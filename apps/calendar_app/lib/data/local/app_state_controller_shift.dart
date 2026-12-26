part of 'app_state_controller.dart';

/// 🩺 교대·유연 근무표 & 🎂 기념일 전용 탭 상태 관리 확장
mixin _AppStateShiftMixin on _AppStateBase {
  void setEnableShiftTab(bool value) {
    state = state.copyWith(enableShiftTab: value);
    _saveToDisk();
  }

  void setEnableAnniversaryTab(bool value) {
    state = state.copyWith(enableAnniversaryTab: value);
    _saveToDisk();
  }

  void setEnableSharedCalendarsTab(bool value) {
    state = state.copyWith(enableSharedCalendarsTab: value);
    _saveToDisk();
  }

  /// 첫 실행 온보딩 라이프스타일 1탭 프리셋 적용 ('personal' | 'shift' | 'studentParent' | 'familyAnniversary' | 'all')
  void applyOnboardingLifestylePreset(String presetKey) {
    switch (presetKey) {
      case 'all':
        state = state.copyWith(
          enableTimetableTab: true,
          enableShiftTab: true,
          enableAnniversaryTab: true,
          enableTrackerTab: true,
          enableSharedCalendarsTab: true,
          enableShoppingList: true,
          enableVisitCounter: true,
        );
        break;
      case 'shift':
        state = state.copyWith(
          enableShiftTab: true,
          enableTimetableTab: false,
          enableAnniversaryTab: false,
          enableTrackerTab: false,
          enableSharedCalendarsTab: false,
        );
        break;
      case 'studentParent':
        state = state.copyWith(
          enableTimetableTab: true,
          enableTrackerTab: true,
          enableSharedCalendarsTab: true,
          enableShiftTab: false,
          enableAnniversaryTab: false,
        );
        break;
      case 'familyAnniversary':
        state = state.copyWith(
          enableAnniversaryTab: true,
          enableSharedCalendarsTab: true,
          enableTimetableTab: false,
          enableShiftTab: false,
          enableTrackerTab: false,
        );
        break;
      case 'personal':
      default:
        state = state.copyWith(
          enableSharedCalendarsTab: false,
          enableTimetableTab: false,
          enableShiftTab: false,
          enableAnniversaryTab: false,
          enableTrackerTab: false,
        );
        break;
    }
    _saveToDisk();
  }

  /// 특정 날짜에 근무 도장 적용 (입력 시 선택한 휴게·식사시간 즉시 반영)
  void assignShiftToDate({
    required DateTime date,
    required ShiftTypePreset preset,
    int? breakMinutesOverride,
    String? memo,
  }) {
    final key = ShiftLaborEngine.formatDateKey(date);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final brk = preset.isOff ? 0 : (breakMinutesOverride ?? preset.defaultBreakMinutes);
    final rec = ShiftAssignment(
      dateKey: key,
      presetId: preset.id,
      code: preset.code,
      label: preset.label,
      startMinutes: preset.startMinutes,
      endMinutes: preset.endMinutes,
      breakMinutes: brk.clamp(0, 360),
      colorValue: preset.colorValue,
      isOff: preset.isOff,
      memo: (memo != null && memo.trim().isNotEmpty) ? memo.trim() : null,
      isDeleted: false,
      updatedAtMs: nowMs,
    );
    final next = [
      ...state.shiftAssignments.where((a) => a.dateKey != key),
      rec,
    ];
    state = state.copyWith(shiftAssignments: next);
    _saveToDisk();
  }

  /// 특정 날짜에 사용자 지정 근무시간·휴게시간 직접 입력
  void assignCustomShiftToDate({
    required DateTime date,
    required String code,
    required String label,
    required int startMinutes,
    required int endMinutes,
    required int breakMinutes,
    required int colorValue,
    bool isOff = false,
    String? memo,
  }) {
    final key = ShiftLaborEngine.formatDateKey(date);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rec = ShiftAssignment(
      dateKey: key,
      presetId: 'custom',
      code: code.trim().isEmpty ? '근무' : code.trim(),
      label: label.trim().isEmpty ? '직접 입력' : label.trim(),
      startMinutes: isOff ? 0 : startMinutes,
      endMinutes: isOff ? 0 : endMinutes,
      breakMinutes: isOff ? 0 : breakMinutes.clamp(0, 360),
      colorValue: colorValue,
      isOff: isOff,
      memo: (memo != null && memo.trim().isNotEmpty) ? memo.trim() : null,
      isDeleted: false,
      updatedAtMs: nowMs,
    );
    final next = [
      ...state.shiftAssignments.where((a) => a.dateKey != key),
      rec,
    ];
    state = state.copyWith(shiftAssignments: next);
    _saveToDisk();
  }

  /// 주/월 교대근무 패턴 자동 채우기 (예: D-D-E-E-N-N-OFF-OFF)
  void applyShiftPattern({
    required DateTime startDate,
    required int daysCount,
    required List<ShiftTypePreset> pattern,
    int? breakMinutesOverride,
  }) {
    if (pattern.isEmpty || daysCount <= 0) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final map = {for (final a in state.shiftAssignments) a.dateKey: a};
    final base = DateTime(startDate.year, startDate.month, startDate.day);
    for (int i = 0; i < daysCount; i++) {
      final d = DateTime(base.year, base.month, base.day + i);
      final preset = pattern[i % pattern.length];
      final key = ShiftLaborEngine.formatDateKey(d);
      final brk = preset.isOff ? 0 : (breakMinutesOverride ?? preset.defaultBreakMinutes);
      map[key] = ShiftAssignment(
        dateKey: key,
        presetId: preset.id,
        code: preset.code,
        label: preset.label,
        startMinutes: preset.startMinutes,
        endMinutes: preset.endMinutes,
        breakMinutes: brk.clamp(0, 360),
        colorValue: preset.colorValue,
        isOff: preset.isOff,
        isDeleted: false,
        updatedAtMs: nowMs,
      );
    }
    state = state.copyWith(shiftAssignments: map.values.toList());
    _saveToDisk();
  }

  void clearShiftOnDate(DateTime date) {
    final key = ShiftLaborEngine.formatDateKey(date);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.shiftAssignments.map((a) {
      if (a.dateKey != key) return a;
      return a.copyWith(isDeleted: true, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(shiftAssignments: next);
    _saveToDisk();
  }

  void saveShiftPreset(ShiftTypePreset preset) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final id = preset.id.isEmpty ? 'shift_${_uuid.v4()}' : preset.id;
    final updated = ShiftTypePreset(
      id: id,
      code: preset.code.trim().isEmpty ? '근무' : preset.code.trim(),
      label: preset.label.trim().isEmpty ? preset.code.trim() : preset.label.trim(),
      startMinutes: preset.startMinutes,
      endMinutes: preset.endMinutes,
      defaultBreakMinutes: preset.isOff ? 0 : preset.defaultBreakMinutes.clamp(0, 360),
      colorValue: preset.colorValue,
      isOff: preset.isOff,
      updatedAtMs: nowMs,
    );
    final exists = state.shiftPresets.any((p) => p.id == id);
    final next = exists
        ? state.shiftPresets.map((p) => p.id == id ? updated : p).toList()
        : [...state.shiftPresets, updated];
    state = state.copyWith(shiftPresets: next);
    _saveToDisk();
  }

  void deleteShiftPreset(String presetId) {
    if (state.shiftPresets.length <= 1) return;
    state = state.copyWith(
      shiftPresets: state.shiftPresets.where((p) => p.id != presetId).toList(),
    );
    _saveToDisk();
  }

  void updateShiftPayConfig(ShiftPayConfig config) {
    state = state.copyWith(shiftPayConfig: config);
    _saveToDisk();
  }
}
