part of 'app_state_controller.dart';

/// 학습·루틴 프로젝트 트래커 및 뽀모도로 기록 관리 확장
mixin _AppStateTrackerMixin on _AppStateBase {
  // ---------------------------------------------------------------------------
  // 학습 · 루틴 프로젝트 매니지먼트 (날짜 기준 3단계 체크 트래커)
  // ---------------------------------------------------------------------------

  void setEnableTrackerTab(bool value) {
    state = state.copyWith(enableTrackerTab: value);
    _saveToDisk();
  }


  String saveTrackerProject(TrackerProject project) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final id = project.id.isEmpty ? 'trk_${_uuid.v4()}' : project.id;
    final normalized = TrackerProject(
      id: id,
      profileId: project.profileId,
      title: project.title.trim(),
      category: project.category,
      startDate: project.startDateOnly,
      endDate: project.endDateOnly,
      targetDate: project.targetDate,
      items: project.items,
      isArchived: project.isArchived,
      updatedAtMs: nowMs,
    );
    final next = [...state.trackerProjects];
    final idx = next.indexWhere((p) => p.id == id);
    if (idx >= 0) {
      next[idx] = normalized;
    } else {
      next.insert(0, normalized);
    }
    state = state.copyWith(trackerProjects: next);
    _saveToDisk();
    return id;
  }

  void deleteTrackerProject(String projectId) {
    state = state.copyWith(
      trackerProjects: state.trackerProjects.where((p) => p.id != projectId).toList(),
    );
    _saveToDisk();
  }

  void toggleArchiveTrackerProject(String projectId, bool archived) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.trackerProjects.map((p) {
      if (p.id != projectId) return p;
      return p.copyWith(isArchived: archived, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(trackerProjects: next);
    _saveToDisk();
  }

  void upsertTrackerTaskItem(String projectId, TrackerTaskItem item) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final itemId = item.id.isEmpty ? 'trki_${_uuid.v4()}' : item.id;
    final normalized = TrackerTaskItem(
      id: itemId,
      title: item.title.trim(),
      startDate: item.startDateOnly,
      endDate: item.endDateOnly,
      repeatWeekdays: item.repeatWeekdays,
      colorValue: item.colorValue,
      records: item.records,
    );
    final next = state.trackerProjects.map((proj) {
      if (proj.id != projectId) return proj;
      final list = [...proj.items];
      final idx = list.indexWhere((i) => i.id == itemId);
      if (idx >= 0) {
        list[idx] = normalized;
      } else {
        list.add(normalized);
      }
      return proj.copyWith(items: list, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(trackerProjects: next);
    _saveToDisk();
  }

  void deleteTrackerTaskItem(String projectId, String itemId) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.trackerProjects.map((proj) {
      if (proj.id != projectId) return proj;
      return proj.copyWith(
        items: proj.items.where((i) => i.id != itemId).toList(),
        updatedAtMs: nowMs,
      );
    }).toList();
    state = state.copyWith(trackerProjects: next);
    _saveToDisk();
  }

  /// 3단계 체크 상태 순환 (미완료 -> 완료 -> 부분 달성 -> 미완료) 또는 직접 지정/메모 저장
  void setTrackerDayRecord(
    String projectId,
    String itemId,
    DateTime date, {
    TrackerCheckStatus? status,
    String? note,
    bool clearNote = false,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final key = formatTrackerDateKey(date);
    final next = state.trackerProjects.map((proj) {
      if (proj.id != projectId) return proj;
      final nextItems = proj.items.map((item) {
        if (item.id != itemId) return item;
        final prev = item.records[key] ?? const TrackerDayRecord();
        final nextStatus = status ?? prev.status.next;
        final updatedRecord = prev.copyWith(
          status: nextStatus,
          note: note,
          clearNote: clearNote,
        );
        final nextRecords = Map<String, TrackerDayRecord>.from(item.records);
        if (updatedRecord.status == TrackerCheckStatus.none &&
            (updatedRecord.note == null || updatedRecord.note!.isEmpty) &&
            updatedRecord.focusMinutes <= 0) {
          nextRecords.remove(key);
        } else {
          nextRecords[key] = updatedRecord;
        }
        return item.copyWith(records: nextRecords);
      }).toList();
      return proj.copyWith(items: nextItems, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(trackerProjects: next);
    _saveToDisk();
  }

  /// 포모도로 집중 세션 완료/기록 시 해당 날짜의 누적 집중 시간(분) 추가 및 선택적 3단계 자동 체크
  void recordTrackerFocusSession(
    String projectId,
    String itemId,
    DateTime date, {
    required int addedMinutes,
    TrackerCheckStatus? markStatus,
  }) {
    if (addedMinutes <= 0 && markStatus == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final key = formatTrackerDateKey(date);
    final next = state.trackerProjects.map((proj) {
      if (proj.id != projectId) return proj;
      final nextItems = proj.items.map((item) {
        if (item.id != itemId) return item;
        final prev = item.records[key] ?? const TrackerDayRecord();
        final updated = prev.copyWith(
          status: markStatus ?? prev.status,
          focusMinutes: prev.focusMinutes + addedMinutes,
        );
        final nextRecords = Map<String, TrackerDayRecord>.from(item.records);
        nextRecords[key] = updated;
        return item.copyWith(records: nextRecords);
      }).toList();
      return proj.copyWith(items: nextItems, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(trackerProjects: next);
    _saveToDisk();
  }

  /// 학습 프로젝트 + 운동/생활 루틴 프로젝트를 동시에 체험할 수 있는 예시 데이터 로더
  void loadSampleTrackerProjects() {
    final primaryProfileId = state.timetableProfiles.isNotEmpty ? state.timetableProfiles.first.id : null;
    final sampleProjects = SampleDataFactory.buildSampleTrackerProjects(primaryProfileId: primaryProfileId);
    final sampleIds = sampleProjects.map((p) => p.id).toSet();
    final existing = state.trackerProjects.where((p) => !sampleIds.contains(p.id)).toList();
    state = state.copyWith(trackerProjects: [...sampleProjects, ...existing]);
    _saveToDisk();
  }
}
