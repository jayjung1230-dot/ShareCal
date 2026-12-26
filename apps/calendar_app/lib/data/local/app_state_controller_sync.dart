part of 'app_state_controller.dart';

/// Google OAuth · 기기/클라우드/Tasks LWW 동기화 및 .ics/JSON 전체 백업·복원 확장
mixin _AppStateSyncMixin on _AppStateBase {
  /// 방식 2: 원탭 Google OAuth 2.0 (PKCE) 로그인 및 OS Keychain 보안 보관
  Future<GoogleSignInOutcome> signInWithGoogleOneTap({
    bool completeOnboardingNow = true,
  }) async {
    final outcome = await GoogleOAuthService.signInWithOneTap();
    if (outcome.success && outcome.tokens != null) {
      final tokens = outcome.tokens!;
      await NativePlatformBridge.saveSecureValue(_AppStateBase._secureOAuthKey, jsonEncode(tokens.toJson()));
      state = state.copyWith(
        onboardingDone: completeOnboardingNow ? true : state.onboardingDone,
        isGoogleLinked: true,
        googleEmail: tokens.email ?? state.googleEmail,
        googleOAuthTokens: tokens,
      );
      await _saveToDisk(skipAutoSync: true);
      await syncDeviceAndGoogleCalendars();
    }
    return outcome;
  }

  /// 방식 1: 기기 기본 달력(EventKit/CalendarContract)에서 감지된 Google 계정을 원탭 선택해 중복 방지 연결
  Future<void> linkDetectedDeviceGoogleAccount(String email) async {
    final cleaned = email.trim();
    if (cleaned.isEmpty) return;
    state = state.copyWith(
      onboardingDone: true,
      isGoogleLinked: true,
      googleEmail: cleaned,
    );
    await _saveToDisk(skipAutoSync: true);
    await syncDeviceAndGoogleCalendars(googleEmail: cleaned);
  }

  /// Google 연동 해제 및 OS Keychain 토큰 영구 삭제
  Future<void> disconnectGoogleAccount() async {
    await NativePlatformBridge.deleteSecureValue(_AppStateBase._secureOAuthKey);
    state = state.copyWith(
      clearGoogleAccount: true,
      lastSyncStatus: 'Google 연동이 해제되었습니다. 기기 기본 달력(방식 1) 및 로컬 저장은 계속 동작합니다.',
    );
    await _saveToDisk(skipAutoSync: true);
    await syncDeviceAndGoogleCalendars();
  }

  /// 실제 기기 기본 달력(EventKit / CalendarContract) 및 Google LWW 클라우드 동기화 실행
  Future<String> syncDeviceAndGoogleCalendars({
    String? googleAccessToken,
    String? googleEmail,
  }) async {
    if (!mounted || _isSyncing) return state.lastSyncStatus;
    _isSyncing = true;
    try {
    final email = googleEmail ?? state.googleEmail;
    var activeTokens = state.googleOAuthTokens;
    if (activeTokens != null) {
      final refreshed = await GoogleOAuthService.ensureValidTokens(activeTokens);
      if (!mounted) return '';
      if (refreshed != null && refreshed.accessToken != activeTokens.accessToken) {
        activeTokens = refreshed;
        await NativePlatformBridge.saveSecureValue(_AppStateBase._secureOAuthKey, jsonEncode(refreshed.toJson()));
      }
    }
    if (!mounted) return '';
    final token = googleAccessToken ?? activeTokens?.accessToken;

    // 1) 기기 기본 달력(EventKit / CalendarContract) 실제 조회
    // 방식 1(OS 달력)로 Google 캘린더를 직접 읽어오므로, 별도 Google Calendar API 원격 일정이 없는 한
    // 기기 Google 달력을 숨기지 않고 모두 표시하며 기존 사용자의 달력 표시/숨김 토글만 유지
    final prevVisibility = {
      for (final c in state.calendars.where((c) => c.id.startsWith('ek_') && !c.isAutoDeduplicated))
        c.id: c.isVisible,
    };
    final deviceSync = await NativePlatformBridge.fetchDeviceCalendarsAndEvents(
      linkedGoogleEmail: null,
    );
    if (!mounted) return '';

    final syncedCalendars = deviceSync.calendars
        .map(
          (c) => prevVisibility.containsKey(c.id)
              ? c.copyWith(isVisible: prevVisibility[c.id])
              : c,
        )
        .toList();

    List<AppCalendar> nextCalendars = [
      ...state.calendars.where((c) => !c.id.startsWith('ek_')),
      ...syncedCalendars,
    ];

    // 기기 OS 달력 이벤트(ek_ev_)는 OS가 자체 동기화하므로 Google Drive에 중복 업로드하지 않음
    final localNativeEvents =
        state.events.where((e) => !e.id.startsWith('ek_ev_')).toList();
    final nativeFallbackCalId = state.calendars
            .where((c) => !c.id.startsWith('ek_'))
            .firstOrNull
            ?.id ??
        'cal_google_primary';

    final fallbackCatId = state.categories.isNotEmpty
        ? state.categories.first.id
        : 'cat_personal';

    // 2) Google Tasks 먼저 동기화 (원격 Tasks 반영 및 신규 googleTaskId 확보 후 Drive에 1회 일괄 업로드)
    final tasksSync = await GoogleTasksApiClient.syncTodosWithGoogleTasks(
      accessToken: token,
      localTodos: state.todos,
      fallbackCalendarId: nativeFallbackCalId,
      fallbackCategoryId: fallbackCatId,
    );
    if (!mounted) return '';

    // 2-2) Google 공동 달력(초대받은 공유 달력 자동 발견 + 일정 양방향 Push/Pull) 동기화
    final sharedSync = await GoogleCalendarApiClient.syncSharedCalendarsAndEvents(
      accessToken: token,
      localCalendars: nextCalendars,
      localEvents: localNativeEvents,
      fallbackCategoryId: fallbackCatId,
    );
    if (!mounted) return '';
    nextCalendars = _deduplicateDeviceGoogleCalendars(
      calendars: sharedSync.calendars,
      linkedGoogleEmail: email,
    );

    // 3) Google LWW 클라우드 병합 (appDataFolder 비민감 스코프 — ShareCal 고유 일정·할일·프로필·시간표·프로젝트·쇼핑·방문 전체)
    final googleSync = await GoogleLwwCloudClient.syncWithGoogleCloud(
      accessToken: token,
      localEvents: sharedSync.events,
      localTodos: tasksSync.mergedTodos,
      localCategories: state.categories,
      localDismissedSuggestionKeys: state.dismissedSuggestionKeys,
      localProfiles: state.timetableProfiles,
      localTimetables: state.timetables,
      localTrackerProjects: state.trackerProjects,
      localShoppingGroups: state.shoppingGroups,
      localShoppingItems: state.shoppingItems,
      localShoppingFavorites: state.shoppingFavorites,
      localVisitCounters: state.visitCounters,
      localShiftPresets: state.shiftPresets,
      localShiftAssignments: state.shiftAssignments,
    );
    final mergedNativeEvents =
        googleSync.mergedEvents.where((e) => !e.id.startsWith('ek_ev_')).toList();
    final combinedEvents = <CalendarEvent>[
      ...mergedNativeEvents,
      ...deviceSync.events,
    ];
    final finalTodos = googleSync.mergedTodos;
    if (!mounted) return '';

    final baseStatusMsg = deviceSync.granted
        ? (token != null && token.isNotEmpty
            ? '기기 기본 달력(${deviceSync.calendars.length}개) + Google 클라우드 동기화 완료${tasksSync.synced ? ' · Tasks ${tasksSync.remoteTaskCount}건' : ''}'
            : '기기 기본 달력(${deviceSync.calendars.length}개 · 일정 ${deviceSync.events.length}건) 자동 연동됨')
        : googleSync.statusMessage;
    final statusMsg = (tasksSync.note != null && tasksSync.note!.isNotEmpty)
        ? '$baseStatusMsg · ${tasksSync.note}'
        : baseStatusMsg;

    state = state.copyWith(
      googleEmail: email,
      googleOAuthTokens: activeTokens,
      calendars: nextCalendars,
      events: combinedEvents,
      todos: finalTodos,
      categories: googleSync.mergedCategories.isEmpty
          ? state.categories
          : googleSync.mergedCategories,
      dismissedSuggestionKeys: googleSync.mergedDismissedSuggestionKeys,
      timetableProfiles: googleSync.mergedProfiles,
      timetables: googleSync.mergedTimetables,
      trackerProjects: googleSync.mergedTrackerProjects,
      shoppingGroups: googleSync.mergedShoppingGroups.isEmpty
          ? state.shoppingGroups
          : googleSync.mergedShoppingGroups,
      shoppingItems: googleSync.mergedShoppingItems,
      shoppingFavorites: googleSync.mergedShoppingFavorites.isEmpty
          ? state.shoppingFavorites
          : googleSync.mergedShoppingFavorites,
      visitCounters: googleSync.mergedVisitCounters.isEmpty
          ? state.visitCounters
          : googleSync.mergedVisitCounters,
      shiftPresets: googleSync.mergedShiftPresets.isEmpty
          ? state.shiftPresets
          : googleSync.mergedShiftPresets,
      shiftAssignments: googleSync.mergedShiftAssignments,
      lastSyncStatus: statusMsg,
    );
    await _saveToDisk(skipAutoSync: true);
    await ReminderScheduler.resyncAllReminders(
      events: combinedEvents,
      todos: finalTodos,
    );
    _lastSyncCompletedAt = DateTime.now();
    return statusMsg;
    } finally {
      _isSyncing = false;
    }
  }

  /// Google API로 이미 동기화된 보조·공유 달력(gshared_*)과 동일한 컴퓨터 EventKit Google 달력(ek_*)을 자동 중복 숨김 처리
  List<AppCalendar> _deduplicateDeviceGoogleCalendars({
    required List<AppCalendar> calendars,
    required String? linkedGoogleEmail,
  }) {
    final googleApiCalNames = calendars
        .where((c) =>
            c.sourceType == CalendarSourceType.googleShared &&
            c.googleCalendarId != null &&
            c.googleCalendarId!.isNotEmpty)
        .map((c) => c.name.trim().toLowerCase())
        .toSet();
    if (googleApiCalNames.isEmpty) return calendars;

    final lowerEmail = linkedGoogleEmail?.trim().toLowerCase() ?? '';
    return calendars.map((c) {
      if (!c.id.startsWith('ek_')) return c;
      final source = (c.accountEmail ?? '').trim().toLowerCase();
      final isGoogleSource = source.contains('google') ||
          source.contains('gmail') ||
          (lowerEmail.isNotEmpty && source.contains(lowerEmail));
      if (!isGoogleSource) return c;

      // macOS/iOS EventKit 이름 형식 "달력이름 (Google)"에서 접미사 제거 후 비교
      final baseName = c.name
          .replaceFirst(RegExp(r'\s*\([^)]*\)\s*$'), '')
          .trim()
          .toLowerCase();
      if (googleApiCalNames.contains(baseName)) {
        return c.copyWith(isAutoDeduplicated: true, isVisible: false);
      }
      return c;
    }).toList();
  }


  /// 표준 iCalendar(.ics) 내보내기
  String exportEventsIcs() => IcsService.exportEventsToIcs(state.events);

  /// 표준 iCalendar(.ics) 텍스트에서 일정 일괄 가져오기
  int importEventsFromIcs(String icsContent) {
    final fallbackCalId = state.calendars.isNotEmpty ? state.calendars.first.id : 'cal_google_primary';
    final fallbackCatId = state.categories.isNotEmpty ? state.categories.first.id : 'cat_personal';
    final parsed = IcsService.parseIcsEvents(
      icsContent,
      calendarId: fallbackCalId,
      categoryId: fallbackCatId,
    );
    if (parsed.isEmpty) return 0;
    final history = _pushUndo('.ics 일정 ${parsed.length}건 가져오기');
    final nextEvents = [...state.events, ...parsed];
    state = state.copyWith(
      events: nextEvents,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    ReminderScheduler.resyncAllReminders(events: nextEvents, todos: state.todos);
    return parsed.length;
  }

  /// ShareCal 전체 데이터 무서버 JSON 백업 생성 (기기 OS 달력 ek_ev_ 제외)
  String exportFullBackupJson() {
    return ShareCalBackupPayload(
      events: state.events.where((e) => !e.id.startsWith('ek_ev_')).toList(),
      todos: state.todos,
      categories: state.categories,
      profiles: state.timetableProfiles,
      timetables: state.timetables,
      trackerProjects: state.trackerProjects,
      shoppingGroups: state.shoppingGroups,
      shoppingItems: state.shoppingItems,
      shoppingFavorites: state.shoppingFavorites,
      visitCounters: state.visitCounters,
      shiftPresets: state.shiftPresets,
      shiftAssignments: state.shiftAssignments,
      shiftPayConfig: state.shiftPayConfig,
    ).encodePrettyJson();
  }

  /// ShareCal 전체 데이터 JSON 백업 복원 (기존 데이터와 LWW 병합)
  bool importFullBackupJson(String rawJson) {
    final payload = ShareCalBackupPayload.tryDecodeJson(rawJson);
    if (payload == null) return false;
    final history = _pushUndo('JSON 전체 백업 복원');
    final mergedFavorites = <String>{
      ...state.shoppingFavorites,
      ...payload.shoppingFavorites,
    }.toList();
    state = state.copyWith(
      events: GoogleLwwCloudClient.mergeByLastWriteWins<CalendarEvent>(
        localList: state.events,
        remoteList: payload.events,
        getId: (e) => e.id,
        getUpdatedAtMs: (e) => e.updatedAtMs,
      ),
      todos: GoogleLwwCloudClient.mergeByLastWriteWins<TodoItem>(
        localList: state.todos,
        remoteList: payload.todos,
        getId: (t) => t.id,
        getUpdatedAtMs: (t) => t.updatedAtMs,
      ),
      categories: payload.categories.isEmpty
          ? state.categories
          : GoogleLwwCloudClient.mergeByLastWriteWins<CalendarCategory>(
              localList: state.categories,
              remoteList: payload.categories,
              getId: (c) => c.id,
              getUpdatedAtMs: (c) => c.updatedAtMs,
            ),
      timetableProfiles: GoogleLwwCloudClient.mergeByLastWriteWins<FamilyProfile>(
        localList: state.timetableProfiles,
        remoteList: payload.profiles,
        getId: (p) => p.id,
        getUpdatedAtMs: (p) => p.updatedAtMs,
      ),
      timetables: GoogleLwwCloudClient.mergeByLastWriteWins<SchoolTimetable>(
        localList: state.timetables,
        remoteList: payload.timetables,
        getId: (t) => t.id,
        getUpdatedAtMs: (t) => t.updatedAtMs,
      ),
      trackerProjects: GoogleLwwCloudClient.mergeByLastWriteWins<TrackerProject>(
        localList: state.trackerProjects,
        remoteList: payload.trackerProjects,
        getId: (p) => p.id,
        getUpdatedAtMs: (p) => p.updatedAtMs,
      ),
      shoppingGroups: payload.shoppingGroups.isEmpty
          ? state.shoppingGroups
          : GoogleLwwCloudClient.mergeByLastWriteWins<ShoppingGroup>(
              localList: state.shoppingGroups,
              remoteList: payload.shoppingGroups,
              getId: (g) => g.id,
              getUpdatedAtMs: (g) => g.updatedAtMs,
            ),
      shoppingItems: payload.shoppingItems.isEmpty
          ? state.shoppingItems
          : GoogleLwwCloudClient.mergeByLastWriteWins<ShoppingItem>(
              localList: state.shoppingItems,
              remoteList: payload.shoppingItems,
              getId: (i) => i.id,
              getUpdatedAtMs: (i) => i.updatedAtMs,
            ),
      shoppingFavorites: mergedFavorites,
      visitCounters: payload.visitCounters.isEmpty
          ? state.visitCounters
          : GoogleLwwCloudClient.mergeByLastWriteWins<VisitPlaceCounter>(
              localList: state.visitCounters,
              remoteList: payload.visitCounters,
              getId: (v) => v.id,
              getUpdatedAtMs: (v) => v.updatedAtMs,
            ),
      shiftPresets: payload.shiftPresets.isEmpty
          ? state.shiftPresets
          : GoogleLwwCloudClient.mergeByLastWriteWins<ShiftTypePreset>(
              localList: state.shiftPresets,
              remoteList: payload.shiftPresets,
              getId: (p) => p.id,
              getUpdatedAtMs: (p) => p.updatedAtMs,
            ),
      shiftAssignments: payload.shiftAssignments.isEmpty
          ? state.shiftAssignments
          : GoogleLwwCloudClient.mergeByLastWriteWins<ShiftAssignment>(
              localList: state.shiftAssignments,
              remoteList: payload.shiftAssignments,
              getId: (a) => a.dateKey,
              getUpdatedAtMs: (a) => a.updatedAtMs,
            ),
      shiftPayConfig: payload.shiftPayConfig ?? state.shiftPayConfig,
      undoHistory: history,
      lastUndoBannerMessage: history.first.summary,
    );
    _saveToDisk();
    ReminderScheduler.resyncAllReminders(events: state.events, todos: state.todos);
    return true;
  }

}
