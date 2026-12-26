part of 'app_state_controller.dart';

/// 🌤 MET Norway 달력 날씨 · 아침 브리핑 · 홈 위젯 스냅샷 상태 관리 확장
mixin _AppStateWeatherMixin on _AppStateBase {
  /// 달력 날씨 표시 설정 변경 (기본값 OFF · 현재 위치 자동 / 도시 직접 선택 · 표시 항목 커스텀)
  Future<void> updateWeatherSettings(WeatherDisplaySettings next) async {
    final prev = state.weatherSettings;
    final locationChanged = prev.cityId != next.cityId ||
        prev.useCurrentLocation != next.useCurrentLocation ||
        (!prev.enabled && next.enabled);
    state = state.copyWith(
      weatherSettings: next,
      clearWeatherStatusNote: !next.enabled,
    );
    _saveToDisk(skipAutoSync: true);
    if (next.enabled && (locationChanged || state.weatherByDate.isEmpty)) {
      await refreshWeatherForecast(force: locationChanged);
    }
  }

  /// MET Norway (api.met.no) 일별 예보 갱신 (현재 위치 권한 거부/미지원 시 선택 도시로 자동 폴백)
  Future<void> refreshWeatherForecast({bool force = false}) async {
    if (!mounted || !state.weatherSettings.enabled) return;
    final cfg = state.weatherSettings;
    final preset = findWeatherCityPreset(cfg.cityId);
    double lat = preset.lat;
    double lon = preset.lon;
    String label = preset.nameKo;
    String? fallbackNote;

    if (cfg.useCurrentLocation) {
      final loc = await NativePlatformBridge.getCoarseLocation();
      if (!mounted) return;
      if (loc != null) {
        lat = loc.lat;
        lon = loc.lon;
        label = '현재 위치';
      } else {
        fallbackNote = '위치 권한이 없어 ${preset.nameKo} 기준으로 표시합니다.';
      }
    }

    final outcome = await MetNorwayWeatherClient.fetchForecast(
      lat: lat,
      lon: lon,
      locationLabel: label,
      forceRefresh: force,
    );
    if (!mounted) return;
    state = state.copyWith(
      weatherByDate: outcome.forecasts.isNotEmpty ? outcome.forecasts : state.weatherByDate,
      weatherLocationLabel: outcome.locationLabel,
      weatherStatusNote: outcome.errorMessage ?? fallbackNote,
      clearWeatherStatusNote: outcome.errorMessage == null && fallbackNote == null,
    );
  }

  /// 매일 아침 브리핑 요약 본문 생성 (일정 · 마감 할 일 · 시간표 준비물 · 프로젝트 D-Day)
  String buildMorningBriefingBody({DateTime? referenceDate}) {
    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayEvents = state.visibleEvents
        .where((e) => !e.isCancelled && !e.startDateOnly.isAfter(today) && !e.endDateOnly.isBefore(today))
        .length;
    final dueTodos = state.calendarVisibleTodos
        .where((t) => !t.isCompleted && !t.dueDateOnly.isAfter(today))
        .length;

    final parts = <String>['오늘 일정 $todayEvents건 · 마감 할 일 $dueTodos건'];

    if (state.enableTimetableTab && state.activeTimetables.isNotEmpty) {
      final supplies = <String>[];
      for (final tt in state.activeTimetables) {
        for (final e in tt.entries) {
          if (e.weekday == today.weekday && (e.suppliesNote ?? '').isNotEmpty) {
            supplies.add(e.suppliesNote!);
          }
        }
      }
      if (supplies.isNotEmpty) {
        parts.add('준비물: ${supplies.take(2).join(', ')}');
      }
    }

    if (state.enableTrackerTab) {
      final activeProjs = state.trackerProjects.where((p) => !p.isArchived).toList();
      if (activeProjs.isNotEmpty) {
        final top = activeProjs.first;
        parts.add('${top.title} ${top.dDayLabel(referenceDate: today)}');
      }
    }

    return parts.join(' · ');
  }

  Future<bool> scheduleMorningBriefingNotification({bool testImmediately = false}) async {
    await NativePlatformBridge.cancelNotificationsByPrefix('briefing_');
    if (!testImmediately && !state.enableMorningBriefing) return false;

    final body = buildMorningBriefingBody();
    double delaySec = 1.5;
    if (!testImmediately) {
      final hm = state.morningBriefingTime.split(':');
      final hour = int.tryParse(hm.isNotEmpty ? hm[0] : '8') ?? 8;
      final minute = int.tryParse(hm.length > 1 ? hm[1] : '0') ?? 0;
      final now = DateTime.now();
      var nextTrigger = DateTime(now.year, now.month, now.day, hour, minute);
      if (!nextTrigger.isAfter(now)) {
        nextTrigger = nextTrigger.add(const Duration(days: 1));
      }
      delaySec = nextTrigger.difference(now).inSeconds.toDouble().clamp(5.0, 86400.0);
    }

    return NativePlatformBridge.scheduleLocalNotification(
      id: 'briefing_daily',
      title: 'ShareCal 오늘의 브리핑 (${state.morningBriefingTime})',
      body: body,
      delaySeconds: delaySec,
    );
  }

  void setEnableMorningBriefing(bool value) {
    state = state.copyWith(enableMorningBriefing: value);
    _saveToDisk();
    if (!value) {
      NativePlatformBridge.cancelNotificationsByPrefix('briefing_');
    }
  }

  void setMorningBriefingTime(String hhmm) {
    state = state.copyWith(morningBriefingTime: hhmm);
    _saveToDisk();
  }

  void _pushHomeWidgetSnapshot() {
    if (!mounted) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayEvents = state.visibleEvents
        .where((e) => !e.isCancelled && !e.startDateOnly.isAfter(today) && !e.endDateOnly.isBefore(today))
        .toList();
    final activeTodos = state.calendarVisibleTodos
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

    // 다가오는 기념일 · D-Day TOP 3 계산 (음력/연간 반복 포함)
    final ddayCandidates = <({int dDay, String label})>[];
    for (final ev in state.events) {
      if (ev.isDeleted || ev.isCancelled) continue;
      if (!ev.showDday && ev.anniversaryKind == null) continue;
      DateTime targetDate = ev.startDateOnly;
      if (ev.isLunar || (ev.rrule != null && ev.rrule!.isNotEmpty)) {
        final expanded = CalendarLayoutEngine.expandRecurringEventsForRange(
          events: [ev],
          rangeStart: today,
          rangeEnd: today.add(const Duration(days: 380)),
        );
        final future = expanded
            .map((e) => e.startDateOnly)
            .where((d) => !d.isBefore(today))
            .toList()
          ..sort();
        if (future.isNotEmpty) targetDate = future.first;
      } else if (ev.anniversaryKind != null) {
        final base = ev.anniversaryOriginDate ?? ev.startDateOnly;
        final thisYear = DateTime(today.year, base.month, base.day);
        targetDate = !thisYear.isBefore(today)
            ? thisYear
            : DateTime(today.year + 1, base.month, base.day);
      }
      final diff = targetDate.difference(today).inDays;
      if (diff < 0) continue;
      final dTag = diff == 0 ? 'D-DAY' : 'D-$diff';
      final emoji = ev.anniversaryKind?.emoji ?? '📌';
      final milestone = ev.anniversaryOriginDate != null
          ? AnniversaryMilestoneCalc.formatMilestoneBadgeKo(ev.anniversaryOriginDate, targetDate)
          : null;
      final suffix = milestone != null ? ' ($milestone)' : (ev.isLunar ? ' (음력)' : '');
      ddayCandidates.add((dDay: diff, label: '$emoji $dTag · ${ev.title}$suffix'));
    }
    ddayCandidates.sort((a, b) => a.dDay.compareTo(b.dDay));
    final ddayLines = ddayCandidates.take(3).map((e) => e.label).toList();

    // 오늘 근무표 요약 (등록 시)
    final todayKey = ShiftLaborEngine.formatDateKey(today);
    final todayShift = state.visibleShiftAssignments
        .where((a) => a.dateKey == todayKey)
        .firstOrNull;
    String todayShiftLabel = '';
    if (todayShift != null) {
      if (todayShift.isOff) {
        todayShiftLabel = '🩺 오늘 근무: [${todayShift.code}] ${todayShift.label}';
      } else {
        String hm(int m) {
          final c = m.clamp(0, 1439);
          return '${(c ~/ 60).toString().padLeft(2, '0')}:${(c % 60).toString().padLeft(2, '0')}';
        }
        todayShiftLabel =
            '🩺 오늘 근무: [${todayShift.code}] ${todayShift.label} (${hm(todayShift.startMinutes)}~${hm(todayShift.endMinutes)})';
      }
    }

    NativePlatformBridge.updateHomeWidgetSnapshot(
      title: 'ShareCal · ${today.month}/${today.day}',
      summary: '오늘 일정 ${todayEvents.length}건 · 할 일 ${activeTodos.length}건',
      lines: lines.isEmpty ? const ['오늘 예정된 일정과 할 일이 없습니다.'] : lines,
      ddayLines: ddayLines,
      todayShiftLabel: todayShiftLabel,
    );
  }
}
