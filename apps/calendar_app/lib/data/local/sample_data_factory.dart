import '../../core/theme/app_theme.dart';
import '../../domain/models/project_tracker_models.dart';
import '../../domain/models/timetable_models.dart';

/// 예시 가족 시간표(고3 · 중2) 및 예시 프로젝트 트래커(기말고사 · 건강루틴) 생성 전용 팩토리
/// (AppStateNotifier 비대화 방지 및 모듈 분리)
class SampleDataFactory {
  static ({List<FamilyProfile> profiles, List<SchoolTimetable> timetables}) buildSampleFamilyTimetables() {
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final y = now.year;

    final child1 = FamilyProfile(
      id: 'ttp_sample_child1',
      name: '첫째',
      subtitle: '고3',
      schoolLevel: SchoolLevel.high,
      colorValue: AppColors.primary.toARGB32(),
      updatedAtMs: nowMs,
    );
    final child2 = FamilyProfile(
      id: 'ttp_sample_child2',
      name: '둘째',
      subtitle: '중2',
      schoolLevel: SchoolLevel.middle,
      colorValue: AppColors.emerald.toARGB32(),
      updatedAtMs: nowMs,
    );

    final base1 = SchoolTimetable(
      id: 'tt_sample_child1_active',
      profileId: child1.id,
      title: '$y년 2학기',
      termType: TimetableTermType.regular,
      schoolLevel: SchoolLevel.high,
      firstPeriodStartMinutes: SchoolLevel.high.defaultStartMinutes,
      periodCount: 7,
      lunchAfterPeriod: 4,
      lunchMinutes: 55,
      startDate: DateTime(y, 9, 1),
      endDate: DateTime(y, 12, 31),
      isActive: true,
      updatedAtMs: nowMs,
    );
    final highSlots = base1.computePeriodSlots();

    final base2 = SchoolTimetable(
      id: 'tt_sample_child2_active',
      profileId: child2.id,
      title: '$y년 2학기',
      termType: TimetableTermType.regular,
      schoolLevel: SchoolLevel.middle,
      firstPeriodStartMinutes: SchoolLevel.middle.defaultStartMinutes,
      periodCount: 7,
      lunchAfterPeriod: 4,
      lunchMinutes: 50,
      startDate: DateTime(y, 9, 1),
      endDate: DateTime(y, 12, 31),
      isActive: true,
      updatedAtMs: nowMs,
    );
    final middleSlots = base2.computePeriodSlots();

    TimetableEntry mkPeriod(
      List<PeriodTimeSlot> slots,
      String id,
      int wd,
      int p,
      String subject,
      int colorValue, {
      String? room,
      String? supplies,
    }) {
      final s = slots[p - 1];
      return TimetableEntry(
        id: id,
        weekday: wd,
        startMinutes: s.startMinutes,
        endMinutes: s.endMinutes,
        periodNumber: p,
        subject: subject,
        room: room,
        suppliesNote: supplies,
        kind: TimetableEntryKind.regularClass,
        colorValue: colorValue,
      );
    }

    const cIndigo = 0xFF2F6F55;
    const cSky = 0xFF3B6B8C;
    const cAmber = 0xFFD97706;
    const cEmerald = 0xFF059669;
    const cViolet = 0xFF7D6B5D;
    const cCoral = 0xFFE11D48;

    final child1Active = base1.copyWith(
      entries: [
        mkPeriod(highSlots, 'tte_s1_1', 1, 1, '화법과 작문', cIndigo),
        mkPeriod(highSlots, 'tte_s1_2', 1, 2, '미적분', cSky, supplies: '수능특강 미적분'),
        mkPeriod(highSlots, 'tte_s1_3', 1, 3, '영어독해', cViolet),
        mkPeriod(highSlots, 'tte_s1_4', 1, 4, '물리학Ⅱ', cEmerald, room: '물리실'),
        mkPeriod(highSlots, 'tte_s1_5', 1, 5, '생명과학Ⅱ', cEmerald, room: '생명실'),
        mkPeriod(highSlots, 'tte_s1_6', 1, 6, '한국사', cAmber),
        mkPeriod(highSlots, 'tte_s1_7', 1, 7, '체육', cCoral, room: '운동장', supplies: '체육복'),
        mkPeriod(highSlots, 'tte_s1_8', 2, 1, '미적분', cSky),
        mkPeriod(highSlots, 'tte_s1_9', 2, 2, '독서', cIndigo),
        mkPeriod(highSlots, 'tte_s1_10', 2, 3, '확률과 통계', cSky),
        mkPeriod(highSlots, 'tte_s1_11', 2, 4, '영어독해', cViolet, supplies: '어휘 테스트'),
        mkPeriod(highSlots, 'tte_s1_12', 2, 5, '물리학Ⅱ', cEmerald),
        mkPeriod(highSlots, 'tte_s1_13', 2, 6, '생활과 윤리', cAmber),
        mkPeriod(highSlots, 'tte_s1_14', 2, 7, '진로활동', cIndigo),
        mkPeriod(highSlots, 'tte_s1_15', 3, 1, '독서', cIndigo),
        mkPeriod(highSlots, 'tte_s1_16', 3, 2, '영어독해', cViolet),
        mkPeriod(highSlots, 'tte_s1_17', 3, 3, '미적분', cSky),
        mkPeriod(highSlots, 'tte_s1_18', 3, 4, '생명과학Ⅱ', cEmerald, supplies: '실험 보고서 제출'),
        mkPeriod(highSlots, 'tte_s1_19', 3, 5, '한국사', cAmber),
        mkPeriod(highSlots, 'tte_s1_20', 3, 6, '동아리', cCoral),
        mkPeriod(highSlots, 'tte_s1_21', 4, 1, '확률과 통계', cSky),
        mkPeriod(highSlots, 'tte_s1_22', 4, 2, '화법과 작문', cIndigo),
        mkPeriod(highSlots, 'tte_s1_23', 4, 3, '물리학Ⅱ', cEmerald),
        mkPeriod(highSlots, 'tte_s1_24', 4, 4, '영어독해', cViolet),
        mkPeriod(highSlots, 'tte_s1_25', 4, 5, '미적분', cSky),
        mkPeriod(highSlots, 'tte_s1_26', 4, 6, '생활과 윤리', cAmber),
        mkPeriod(highSlots, 'tte_s1_27', 4, 7, '자율학습', cIndigo),
        mkPeriod(highSlots, 'tte_s1_28', 5, 1, '영어독해', cViolet),
        mkPeriod(highSlots, 'tte_s1_29', 5, 2, '미적분', cSky),
        mkPeriod(highSlots, 'tte_s1_30', 5, 3, '독서', cIndigo),
        mkPeriod(highSlots, 'tte_s1_31', 5, 4, '생명과학Ⅱ', cEmerald),
        mkPeriod(highSlots, 'tte_s1_32', 5, 5, '체육', cCoral, room: '강당'),
        mkPeriod(highSlots, 'tte_s1_33', 5, 6, '진로·상담', cAmber),
        const TimetableEntry(
          id: 'tte_s1_a1',
          weekday: 1,
          startMinutes: 17 * 60,
          endMinutes: 19 * 60,
          subject: '수학 파이널 학원',
          room: '대치프라자 4층',
          suppliesNote: '모의고사 오답노트',
          kind: TimetableEntryKind.academy,
          colorValue: cIndigo,
        ),
        const TimetableEntry(
          id: 'tte_s1_a2',
          weekday: 2,
          startMinutes: 16 * 60 + 30,
          endMinutes: 18 * 60,
          subject: '방과후 수능특강',
          room: '3-2 교실',
          kind: TimetableEntryKind.afterSchool,
          colorValue: cIndigo,
        ),
        const TimetableEntry(
          id: 'tte_s1_a3',
          weekday: 4,
          startMinutes: 17 * 60,
          endMinutes: 19 * 60,
          subject: '영어 독해 학원',
          room: '에듀타워 5층',
          kind: TimetableEntryKind.academy,
          colorValue: cIndigo,
        ),
      ],
    );

    final child1Past = SchoolTimetable(
      id: 'tt_sample_child1_past',
      profileId: child1.id,
      title: '$y년 1학기 (이전 보관)',
      termType: TimetableTermType.regular,
      schoolLevel: SchoolLevel.high,
      firstPeriodStartMinutes: SchoolLevel.high.defaultStartMinutes,
      periodCount: 7,
      lunchAfterPeriod: 4,
      lunchMinutes: 55,
      startDate: DateTime(y, 3, 2),
      endDate: DateTime(y, 7, 20),
      isActive: false,
      updatedAtMs: nowMs - 86400000,
      entries: [
        mkPeriod(highSlots, 'tte_s1p_1', 1, 1, '문학', cIndigo),
        mkPeriod(highSlots, 'tte_s1p_2', 1, 2, '수학Ⅱ', cSky),
        mkPeriod(highSlots, 'tte_s1p_3', 2, 1, '물리학Ⅰ', cEmerald),
        mkPeriod(highSlots, 'tte_s1p_4', 3, 1, '영어Ⅰ', cViolet),
        mkPeriod(highSlots, 'tte_s1p_5', 4, 1, '한국사', cAmber),
        mkPeriod(highSlots, 'tte_s1p_6', 5, 1, '체육', cCoral),
      ],
    );

    final child2Active = base2.copyWith(
      entries: [
        mkPeriod(middleSlots, 'tte_s2_1', 1, 1, '국어', cEmerald),
        mkPeriod(middleSlots, 'tte_s2_2', 1, 2, '수학', cSky, supplies: '수학 익힘책'),
        mkPeriod(middleSlots, 'tte_s2_3', 1, 3, '영어', cViolet),
        mkPeriod(middleSlots, 'tte_s2_4', 1, 4, '과학', cEmerald, room: '과학실'),
        mkPeriod(middleSlots, 'tte_s2_5', 1, 5, '역사', cAmber),
        mkPeriod(middleSlots, 'tte_s2_6', 1, 6, '체육', cCoral, room: '운동장', supplies: '체육복·물병'),
        mkPeriod(middleSlots, 'tte_s2_7', 2, 1, '수학', cSky),
        mkPeriod(middleSlots, 'tte_s2_8', 2, 2, '국어', cEmerald),
        mkPeriod(middleSlots, 'tte_s2_9', 2, 3, '사회', cAmber),
        mkPeriod(middleSlots, 'tte_s2_10', 2, 4, '영어', cViolet),
        mkPeriod(middleSlots, 'tte_s2_11', 2, 5, '음악', cCoral, room: '음악실', supplies: '리코더'),
        mkPeriod(middleSlots, 'tte_s2_12', 2, 6, '정보', cIndigo, room: '컴퓨터실'),
        mkPeriod(middleSlots, 'tte_s2_13', 2, 7, '도덕', cAmber),
        mkPeriod(middleSlots, 'tte_s2_14', 3, 1, '영어', cViolet),
        mkPeriod(middleSlots, 'tte_s2_15', 3, 2, '과학', cEmerald),
        mkPeriod(middleSlots, 'tte_s2_16', 3, 3, '국어', cEmerald),
        mkPeriod(middleSlots, 'tte_s2_17', 3, 4, '수학', cSky),
        mkPeriod(middleSlots, 'tte_s2_18', 3, 5, '미술', cCoral, supplies: '스케치북·색연필'),
        mkPeriod(middleSlots, 'tte_s2_19', 3, 6, '기술·가정', cAmber),
        mkPeriod(middleSlots, 'tte_s2_20', 4, 1, '수학', cSky),
        mkPeriod(middleSlots, 'tte_s2_21', 4, 2, '역사', cAmber),
        mkPeriod(middleSlots, 'tte_s2_22', 4, 3, '영어', cViolet),
        mkPeriod(middleSlots, 'tte_s2_23', 4, 4, '국어', cEmerald),
        mkPeriod(middleSlots, 'tte_s2_24', 4, 5, '과학', cEmerald, room: '과학실'),
        mkPeriod(middleSlots, 'tte_s2_25', 4, 6, '체육', cCoral, room: '강당'),
        mkPeriod(middleSlots, 'tte_s2_26', 5, 1, '국어', cEmerald),
        mkPeriod(middleSlots, 'tte_s2_27', 5, 2, '수학', cSky),
        mkPeriod(middleSlots, 'tte_s2_28', 5, 3, '영어', cViolet),
        mkPeriod(middleSlots, 'tte_s2_29', 5, 4, '사회', cAmber),
        mkPeriod(middleSlots, 'tte_s2_30', 5, 5, '정보', cIndigo, room: '컴퓨터실'),
        mkPeriod(middleSlots, 'tte_s2_31', 5, 6, '창체', cViolet),
        const TimetableEntry(
          id: 'tte_s2_a1',
          weekday: 1,
          startMinutes: 16 * 60,
          endMinutes: 17 * 60 + 30,
          subject: '영어 학원',
          room: '정문 앞 3층',
          suppliesNote: '단어장 암기',
          kind: TimetableEntryKind.academy,
          colorValue: cEmerald,
        ),
        const TimetableEntry(
          id: 'tte_s2_a2',
          weekday: 2,
          startMinutes: 15 * 60 + 40,
          endMinutes: 17 * 60,
          subject: '코딩 방과후',
          room: '컴퓨터실',
          kind: TimetableEntryKind.afterSchool,
          colorValue: cEmerald,
        ),
        const TimetableEntry(
          id: 'tte_s2_a3',
          weekday: 4,
          startMinutes: 16 * 60,
          endMinutes: 17 * 60 + 30,
          subject: '수학 학원',
          room: '에듀타워 2층',
          kind: TimetableEntryKind.academy,
          colorValue: cEmerald,
        ),
      ],
    );

    return (
      profiles: [child1, child2],
      timetables: [child1Active, child1Past, child2Active],
    );
  }

  static List<TrackerProject> buildSampleTrackerProjects({String? primaryProfileId}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(const Duration(days: 5));
    final end = today.add(const Duration(days: 15));
    final nowMs = now.millisecondsSinceEpoch;

    Map<String, TrackerDayRecord> buildPastRecords(
      DateTime s,
      Set<int> weekdays,
      List<TrackerCheckStatus> pattern, {
      String? sampleNote,
      int focusMinutes = 0,
    }) {
      final map = <String, TrackerDayRecord>{};
      int idx = 0;
      for (var d = s; d.isBefore(today); d = DateTime(d.year, d.month, d.day + 1)) {
        final days = weekdays.isEmpty ? const {1, 2, 3, 4, 5, 6, 7} : weekdays;
        if (!days.contains(d.weekday)) continue;
        final status = pattern[idx % pattern.length];
        if (status != TrackerCheckStatus.none) {
          map[formatTrackerDateKey(d)] = TrackerDayRecord(
            status: status,
            note: idx == 0 ? sampleNote : null,
            focusMinutes: status == TrackerCheckStatus.done ? focusMinutes : (focusMinutes ~/ 2),
          );
        }
        idx++;
      }
      return map;
    }

    final studyProj = TrackerProject(
      id: 'trk_sample_study',
      profileId: primaryProfileId,
      title: '2학기 기말고사 집중 프로젝트',
      category: TrackerCategory.study,
      startDate: start,
      endDate: end,
      targetDate: end,
      updatedAtMs: nowMs,
      items: [
        TrackerTaskItem(
          id: 'trki_sample_1',
          title: '수학 기출 1회독',
          startDate: start,
          endDate: end,
          repeatWeekdays: const {1, 2, 3, 4, 5},
          colorValue: 0xFF2F6F55,
          records: buildPastRecords(
            start,
            const {1, 2, 3, 4, 5},
            const [TrackerCheckStatus.done, TrackerCheckStatus.done, TrackerCheckStatus.partial, TrackerCheckStatus.none],
            sampleNote: '오답 3문제 남음',
            focusMinutes: 50,
          ),
        ),
        TrackerTaskItem(
          id: 'trki_sample_2',
          title: '영단어 50개 암기',
          startDate: start,
          endDate: end,
          repeatWeekdays: const {1, 2, 3, 4, 5, 6, 7},
          colorValue: 0xFF059669,
          records: buildPastRecords(
            start,
            const {1, 2, 3, 4, 5, 6, 7},
            const [TrackerCheckStatus.done, TrackerCheckStatus.done, TrackerCheckStatus.done],
            focusMinutes: 25,
          ),
        ),
        TrackerTaskItem(
          id: 'trki_sample_3',
          title: '과학 개념 노트 정리',
          startDate: start,
          endDate: end,
          repeatWeekdays: const {2, 4, 6},
          colorValue: 0xFFD97706,
          records: buildPastRecords(
            start,
            const {2, 4, 6},
            const [TrackerCheckStatus.partial, TrackerCheckStatus.done],
            sampleNote: '2단원 요약 완료',
            focusMinutes: 25,
          ),
        ),
      ],
    );

    final routineProj = TrackerProject(
      id: 'trk_sample_routine',
      title: '건강 · 독서 3주 루틴',
      category: TrackerCategory.fitness,
      startDate: start,
      endDate: end,
      targetDate: end,
      updatedAtMs: nowMs - 1000,
      items: [
        TrackerTaskItem(
          id: 'trki_sample_4',
          title: '러닝 30분 / 스트레칭',
          startDate: start,
          endDate: end,
          repeatWeekdays: const {1, 3, 5, 6},
          colorValue: 0xFFE11D48,
          records: buildPastRecords(
            start,
            const {1, 3, 5, 6},
            const [TrackerCheckStatus.done, TrackerCheckStatus.partial],
            focusMinutes: 30,
          ),
        ),
        TrackerTaskItem(
          id: 'trki_sample_5',
          title: '독서 20페이지',
          startDate: start,
          endDate: end,
          repeatWeekdays: const {1, 2, 3, 4, 5, 6, 7},
          colorValue: 0xFF3B6B8C,
          records: buildPastRecords(
            start,
            const {1, 2, 3, 4, 5, 6, 7},
            const [TrackerCheckStatus.done, TrackerCheckStatus.done, TrackerCheckStatus.partial],
            focusMinutes: 15,
          ),
        ),
      ],
    );

    return [studyProj, routineProj];
  }
}
