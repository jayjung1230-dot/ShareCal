part of 'app_state_controller.dart';

/// 학교·가족 시간표(Timetable) 프로필 및 학기 아카이브 관리 확장
mixin _AppStateTimetableMixin on _AppStateBase {
  // ---------------------------------------------------------------------------
  // 학교·가족 시간표 (Timetable) 프로필 & 학기 아카이브 관리
  // ---------------------------------------------------------------------------

  String saveTimetableProfile(TimetableProfile profile) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final id = profile.id.isEmpty ? 'ttp_${_uuid.v4()}' : profile.id;
    final updated = TimetableProfile(
      id: id,
      name: profile.name.trim(),
      subtitle: profile.subtitle.trim(),
      schoolLevel: profile.schoolLevel,
      colorValue: profile.colorValue,
      updatedAtMs: nowMs,
    );
    final idx = state.timetableProfiles.indexWhere((p) => p.id == id);
    final next = [...state.timetableProfiles];
    if (idx >= 0) {
      next[idx] = updated;
    } else {
      next.add(updated);
    }
    state = state.copyWith(timetableProfiles: next);
    _saveToDisk();
    return id;
  }

  void deleteTimetableProfile(String profileId) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final detachedProjects = state.trackerProjects.map((p) {
      if (p.profileId != profileId) return p;
      return p.copyWith(clearProfileId: true, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(
      timetableProfiles: state.timetableProfiles.where((p) => p.id != profileId).toList(),
      timetables: state.timetables.where((t) => t.profileId != profileId).toList(),
      trackerProjects: detachedProjects,
    );
    _saveToDisk();
  }

  String saveTimetable(SchoolTimetable timetable) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final id = timetable.id.isEmpty ? 'tt_${_uuid.v4()}' : timetable.id;
    final saved = SchoolTimetable(
      id: id,
      profileId: timetable.profileId,
      title: timetable.title.trim(),
      termType: timetable.termType,
      schoolLevel: timetable.schoolLevel,
      firstPeriodStartMinutes: timetable.firstPeriodStartMinutes,
      periodCount: timetable.periodCount,
      lunchAfterPeriod: timetable.lunchAfterPeriod,
      lunchMinutes: timetable.lunchMinutes,
      startDate: timetable.startDate,
      endDate: timetable.endDate,
      entries: timetable.entries,
      isActive: timetable.isActive,
      updatedAtMs: nowMs,
    );
    final next = state.timetables.map((t) {
      if (saved.isActive && t.profileId == saved.profileId && t.id != id && t.isActive) {
        return t.copyWith(isActive: false);
      }
      return t;
    }).toList();
    final idx = next.indexWhere((t) => t.id == id);
    if (idx >= 0) {
      next[idx] = saved;
    } else {
      next.insert(0, saved);
    }
    state = state.copyWith(timetables: next);
    _saveToDisk();
    return id;
  }

  void setActiveTimetable(String timetableId) {
    final target = state.timetables.where((t) => t.id == timetableId).firstOrNull;
    if (target == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.timetables.map((t) {
      if (t.profileId != target.profileId) return t;
      return t.copyWith(isActive: t.id == timetableId, updatedAtMs: t.id == timetableId ? nowMs : t.updatedAtMs);
    }).toList();
    state = state.copyWith(timetables: next);
    _saveToDisk();
  }

  String cloneTimetable(
    String sourceTimetableId, {
    required String newTitle,
    required TimetableTermType termType,
    DateTime? startDate,
    DateTime? endDate,
    bool setActive = true,
  }) {
    final source = state.timetables.where((t) => t.id == sourceTimetableId).firstOrNull;
    if (source == null) return '';
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final clonedEntries = source.entries
        .map(
          (e) => TimetableEntry(
            id: 'tte_${_uuid.v4()}',
            weekday: e.weekday,
            startMinutes: e.startMinutes,
            endMinutes: e.endMinutes,
            periodNumber: e.periodNumber,
            subject: e.subject,
            teacher: e.teacher,
            room: e.room,
            suppliesNote: e.suppliesNote,
            kind: e.kind,
            colorValue: e.colorValue,
          ),
        )
        .toList();
    final cloned = SchoolTimetable(
      id: 'tt_${_uuid.v4()}',
      profileId: source.profileId,
      title: newTitle.trim(),
      termType: termType,
      schoolLevel: source.schoolLevel,
      firstPeriodStartMinutes: source.firstPeriodStartMinutes,
      periodCount: source.periodCount,
      lunchAfterPeriod: source.lunchAfterPeriod,
      lunchMinutes: source.lunchMinutes,
      startDate: startDate,
      endDate: endDate,
      entries: clonedEntries,
      isActive: setActive,
      updatedAtMs: nowMs,
    );
    return saveTimetable(cloned);
  }

  void deleteTimetable(String timetableId) {
    final removed = state.timetables.where((t) => t.id == timetableId).firstOrNull;
    var next = state.timetables.where((t) => t.id != timetableId).toList();
    if (removed != null && removed.isActive) {
      final siblingIdx = next.indexWhere((t) => t.profileId == removed.profileId);
      if (siblingIdx >= 0) {
        next[siblingIdx] = next[siblingIdx].copyWith(isActive: true);
      }
    }
    state = state.copyWith(timetables: next);
    _saveToDisk();
  }

  void upsertTimetableEntry(String timetableId, TimetableEntry entry) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final entryId = entry.id.isEmpty ? 'tte_${_uuid.v4()}' : entry.id;
    final normalized = TimetableEntry(
      id: entryId,
      weekday: entry.weekday,
      startMinutes: entry.startMinutes,
      endMinutes: entry.endMinutes,
      periodNumber: entry.periodNumber,
      subject: entry.subject.trim(),
      teacher: entry.teacher?.trim().isEmpty == true ? null : entry.teacher?.trim(),
      room: entry.room?.trim().isEmpty == true ? null : entry.room?.trim(),
      suppliesNote: entry.suppliesNote?.trim().isEmpty == true ? null : entry.suppliesNote?.trim(),
      kind: entry.kind,
      colorValue: entry.colorValue,
    );
    final next = state.timetables.map((tt) {
      if (tt.id != timetableId) return tt;
      final list = [...tt.entries];
      final idx = list.indexWhere((e) => e.id == entryId);
      if (idx >= 0) {
        list[idx] = normalized;
      } else {
        list.add(normalized);
      }
      list.sort((a, b) {
        final w = a.weekday.compareTo(b.weekday);
        return w != 0 ? w : a.startMinutes.compareTo(b.startMinutes);
      });
      return tt.copyWith(entries: list, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(timetables: next);
    _saveToDisk();
  }

  void deleteTimetableEntry(String timetableId, String entryId) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.timetables.map((tt) {
      if (tt.id != timetableId) return tt;
      return tt.copyWith(
        entries: tt.entries.where((e) => e.id != entryId).toList(),
        updatedAtMs: nowMs,
      );
    }).toList();
    state = state.copyWith(timetables: next);
    _saveToDisk();
  }

  void setEnableTimetableTab(bool value) {
    state = state.copyWith(enableTimetableTab: value);
    _saveToDisk();
  }

  void setShowTimetableOnCalendar(bool value) {
    state = state.copyWith(showTimetableOnCalendar: value);
    _saveToDisk();
  }

  /// 사용자가 원할 때 1탭으로 체험할 수 있는 다자녀(고3 · 중2) 예시 시간표 + 과거 학기 아카이브
  void loadSampleFamilyTimetables() {
    final sample = SampleDataFactory.buildSampleFamilyTimetables();
    final sampleProfileIds = sample.profiles.map((p) => p.id).toSet();
    final sampleTimetableIds = sample.timetables.map((t) => t.id).toSet();
    final existingProfiles = state.timetableProfiles.where((p) => !sampleProfileIds.contains(p.id)).toList();
    final existingTimetables = state.timetables.where((t) => !sampleTimetableIds.contains(t.id)).toList();
    state = state.copyWith(
      timetableProfiles: [...existingProfiles, ...sample.profiles],
      timetables: [...existingTimetables, ...sample.timetables],
    );
    _saveToDisk();
  }

}
