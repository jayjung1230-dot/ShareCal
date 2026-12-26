part of 'app_state_controller.dart';

/// 👥 공동 달력 · 멤버 권한(ACL) · 예약 공유 상태 관리 확장
mixin _AppStateSharedCalendarsMixin on _AppStateBase {
  void markRecipientSent(String shareId, int recipientIndex) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.scheduledShares.map((s) {
      if (s.id != shareId) return s;
      final recs = [...s.recipients];
      if (recipientIndex >= 0 && recipientIndex < recs.length) {
        recs[recipientIndex] = recs[recipientIndex].copyWith(sent: true);
      }
      return s.copyWith(recipients: recs, updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(scheduledShares: next);
    _saveToDisk();
  }

  void deleteScheduledShare(String shareId) {
    final next = state.scheduledShares.where((s) => s.id != shareId).toList();
    state = state.copyWith(scheduledShares: next);
    _saveToDisk();
    NativePlatformBridge.cancelNotificationsByPrefix('share_$shareId');
  }

  /// 새 공동 달력 생성 (Google 공유 캘린더 기반 협업 공간)
  String createSharedCalendar({
    required String name,
    required int colorValue,
    List<SharedCalendarMember> initialMembers = const [],
  }) {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return '';
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final id = 'cal_shared_${const Uuid().v4().substring(0, 8)}';
    final inviteCode = const Uuid().v4().substring(0, 10).toUpperCase();
    final ownerEmail = state.googleEmail ?? 'me@sharecal.local';
    final members = <SharedCalendarMember>[
      SharedCalendarMember(
        email: ownerEmail,
        displayName: state.googleEmail != null ? '나 (${state.googleEmail})' : '나 (관리자)',
        role: SharedCalendarRole.owner,
        invitedAtMs: nowMs,
        isAccepted: true,
      ),
      ...initialMembers.where((m) => m.email.toLowerCase() != ownerEmail.toLowerCase()),
    ];
    final cal = AppCalendar(
      id: id,
      name: cleaned,
      sourceType: CalendarSourceType.googleShared,
      accountEmail: state.googleEmail,
      colorValue: colorValue,
      isVisible: true,
      members: members,
      shareInviteCode: inviteCode,
      updatedAtMs: nowMs,
    );
    state = state.copyWith(calendars: [...state.calendars, cal]);
    _saveToDisk();
    _syncSharedCalendarToGoogleAsync(id);
    return id;
  }

  Future<void> _syncSharedCalendarToGoogleAsync(String calendarId) async {
    final prevTokens = state.googleOAuthTokens;
    final activeTokens = await GoogleOAuthService.ensureValidTokens(prevTokens);
    if (!mounted || activeTokens == null || activeTokens.accessToken.isEmpty) return;
    if (prevTokens != null && activeTokens.accessToken != prevTokens.accessToken) {
      await NativePlatformBridge.saveSecureValue(
        _AppStateBase._secureOAuthKey,
        jsonEncode(activeTokens.toJson()),
      );
      if (!mounted) return;
      state = state.copyWith(googleOAuthTokens: activeTokens);
    }
    final cal = state.calendars.where((c) => c.id == calendarId).firstOrNull;
    if (cal == null) return;

    var gCalId = cal.googleCalendarId;
    if (gCalId == null || gCalId.isEmpty) {
      gCalId = await GoogleCalendarApiClient.createSecondaryCalendar(
        accessToken: activeTokens.accessToken,
        summary: cal.name,
      );
      if (!mounted || gCalId == null || gCalId.isEmpty) return;
      state = state.copyWith(
        calendars: state.calendars
            .map((c) => c.id == calendarId ? c.copyWith(googleCalendarId: gCalId) : c)
            .toList(),
      );
      await _saveToDisk();
    }

    for (final m in cal.members) {
      if (m.role == SharedCalendarRole.owner) continue;
      await GoogleCalendarApiClient.upsertAclRule(
        accessToken: activeTokens.accessToken,
        googleCalendarId: gCalId,
        email: m.email,
        role: m.role,
      );
    }
  }

  void inviteSharedMember(
    String calendarId, {
    required String email,
    String? displayName,
    SharedCalendarRole role = SharedCalendarRole.writer,
  }) {
    final cleanedEmail = email.trim();
    if (cleanedEmail.isEmpty) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.calendars.map((c) {
      if (c.id != calendarId) return c;
      final exists = c.members.any((m) => m.email.toLowerCase() == cleanedEmail.toLowerCase());
      if (exists) {
        return c.copyWith(
          members: c.members
              .map((m) => m.email.toLowerCase() == cleanedEmail.toLowerCase()
                  ? m.copyWith(role: role, displayName: displayName?.trim().isNotEmpty == true ? displayName!.trim() : m.displayName)
                  : m)
              .toList(),
          updatedAtMs: nowMs,
        );
      }
      final member = SharedCalendarMember(
        email: cleanedEmail,
        displayName: (displayName?.trim().isNotEmpty == true)
            ? displayName!.trim()
            : cleanedEmail.split('@').first,
        role: role,
        invitedAtMs: nowMs,
        isAccepted: false,
      );
      return c.copyWith(members: [...c.members, member], updatedAtMs: nowMs);
    }).toList();
    state = state.copyWith(calendars: next);
    _saveToDisk();
    _syncSharedCalendarToGoogleAsync(calendarId);
  }

  void updateSharedMemberRole(String calendarId, String email, SharedCalendarRole role) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.calendars.map((c) {
      if (c.id != calendarId) return c;
      return c.copyWith(
        members: c.members
            .map((m) => m.email.toLowerCase() == email.toLowerCase() ? m.copyWith(role: role) : m)
            .toList(),
        updatedAtMs: nowMs,
      );
    }).toList();
    state = state.copyWith(calendars: next);
    _saveToDisk();
    _syncSharedCalendarToGoogleAsync(calendarId);
  }

  void removeSharedMember(String calendarId, String email) {
    final cal = state.calendars.where((c) => c.id == calendarId).firstOrNull;
    final gCalId = cal?.googleCalendarId;
    final prevTokens = state.googleOAuthTokens;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.calendars.map((c) {
      if (c.id != calendarId) return c;
      return c.copyWith(
        members: c.members.where((m) => m.email.toLowerCase() != email.toLowerCase()).toList(),
        updatedAtMs: nowMs,
      );
    }).toList();
    state = state.copyWith(calendars: next);
    _saveToDisk();
    if (gCalId != null && gCalId.isNotEmpty) {
      Future<void>(() async {
        final tokens = await GoogleOAuthService.ensureValidTokens(prevTokens);
        if (!mounted || tokens == null || tokens.accessToken.isEmpty) return;
        await GoogleCalendarApiClient.removeAclRule(
          accessToken: tokens.accessToken,
          googleCalendarId: gCalId,
          email: email,
        );
      });
    }
  }

  void deleteSharedCalendar(String calendarId) {
    final next = state.calendars.where((c) => c.id != calendarId).toList();
    state = state.copyWith(calendars: next);
    _saveToDisk();
  }
}
