import 'dart:convert';
import 'dart:io';
import '../../domain/models/calendar_models.dart';

/// Google Calendar API v3 클라이언트 — 공동 달력 생성 및 멤버 이메일 초대/권한 변경(ACL) 실시간 연동
class GoogleCalendarApiClient {
  static String _aclRole(SharedCalendarRole role) {
    switch (role) {
      case SharedCalendarRole.owner:
        return 'owner';
      case SharedCalendarRole.writer:
        return 'writer';
      case SharedCalendarRole.reader:
        return 'reader';
    }
  }

  /// Google 캘린더에 새 보조(공유용) 달력 생성 -> 실제 Google Calendar ID 반환
  static Future<String?> createSecondaryCalendar({
    required String accessToken,
    required String summary,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.postUrl(
        Uri.parse('https://www.googleapis.com/calendar/v3/calendars'),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode({
        'summary': summary,
        'timeZone': 'Asia/Seoul',
      })));
      final resp = await req.close();
      if (resp.statusCode != 200 && resp.statusCode != 201) {
        await resp.drain<void>();
        return null;
      }
      final data = jsonDecode(await resp.transform(utf8.decoder).join()) as Map<String, dynamic>;
      return data['id'] as String?;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  /// Google 공유 캘린더에 멤버 이메일 초대 및 권한(owner/writer/reader) 부여 (실제 초대 메일 발송)
  static Future<bool> upsertAclRule({
    required String accessToken,
    required String googleCalendarId,
    required String email,
    required SharedCalendarRole role,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final encodedCalId = Uri.encodeComponent(googleCalendarId);
      final req = await client.postUrl(
        Uri.parse(
          'https://www.googleapis.com/calendar/v3/calendars/$encodedCalId/acl?sendNotifications=true',
        ),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode({
        'role': _aclRole(role),
        'scope': {
          'type': 'user',
          'value': email.trim(),
        },
      })));
      final resp = await req.close();
      await resp.drain<void>();
      return resp.statusCode == 200 || resp.statusCode == 201;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  /// Google 공유 캘린더에서 멤버 접근 권한 회수
  static Future<bool> removeAclRule({
    required String accessToken,
    required String googleCalendarId,
    required String email,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final encodedCalId = Uri.encodeComponent(googleCalendarId);
      final encodedRuleId = Uri.encodeComponent('user:${email.trim()}');
      final req = await client.deleteUrl(
        Uri.parse(
          'https://www.googleapis.com/calendar/v3/calendars/$encodedCalId/acl/$encodedRuleId',
        ),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final resp = await req.close();
      await resp.drain<void>();
      return resp.statusCode == 200 || resp.statusCode == 204 || resp.statusCode == 404;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  static String _formatDateYmd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// ShareCal 일정 -> Google Calendar API v3 Event JSON 변환 (종일 종료일은 Google 표준 exclusive +1일)
  static Map<String, dynamic> buildGoogleEventBody(CalendarEvent event) {
    final map = <String, dynamic>{
      'summary': event.isCancelled ? '[취소] ${event.title}' : event.title,
      if (event.locationName != null && event.locationName!.trim().isNotEmpty)
        'location': event.locationName!.trim(),
      if (event.description != null && event.description!.trim().isNotEmpty)
        'description': event.description!.trim(),
      'extendedProperties': {
        'private': {
          'sharecalId': event.id,
          'sharecalUpdatedAtMs': '${event.updatedAtMs}',
        },
      },
    };
    if (event.isAllDay) {
      final startD = event.startDateOnly;
      final endExclusive = DateTime(
        event.endDateOnly.year,
        event.endDateOnly.month,
        event.endDateOnly.day + 1,
      );
      map['start'] = {'date': _formatDateYmd(startD)};
      map['end'] = {'date': _formatDateYmd(endExclusive)};
    } else {
      final endSafe = event.endAt.isAfter(event.startAt)
          ? event.endAt
          : event.startAt.add(const Duration(hours: 1));
      map['start'] = {
        'dateTime': event.startAt.toUtc().toIso8601String(),
        'timeZone': event.timezone,
      };
      map['end'] = {
        'dateTime': endSafe.toUtc().toIso8601String(),
        'timeZone': event.timezone,
      };
    }
    if (event.rrule != null && event.rrule!.trim().isNotEmpty) {
      final rule = event.rrule!.trim().startsWith('RRULE:')
          ? event.rrule!.trim()
          : 'RRULE:${event.rrule!.trim()}';
      map['recurrence'] = [rule];
    }
    return map;
  }

  /// Google Calendar API v3 Event JSON -> ShareCal CalendarEvent 변환
  static CalendarEvent? parseGoogleEvent({
    required Map<String, dynamic> item,
    required String localCalendarId,
    required String fallbackCategoryId,
  }) {
    final gId = item['id']?.toString();
    if (gId == null || gId.isEmpty) return null;
    final status = item['status']?.toString() ?? 'confirmed';
    final isDeleted = status == 'cancelled';

    final updatedStr = item['updated']?.toString();
    final updatedMs = (updatedStr != null ? DateTime.tryParse(updatedStr) : null)
            ?.millisecondsSinceEpoch ??
        DateTime.now().millisecondsSinceEpoch;

    final rawSummary = item['summary']?.toString().trim() ?? '(제목 없음)';
    final isCancelledTitle = rawSummary.startsWith('[취소] ');
    final title = isCancelledTitle ? rawSummary.substring(5).trim() : rawSummary;

    final startObj = item['start'] as Map<String, dynamic>?;
    final endObj = item['end'] as Map<String, dynamic>?;
    bool isAllDay = false;
    DateTime startAt = DateTime.now();
    DateTime endAt = startAt.add(const Duration(hours: 1));

    if (startObj != null) {
      if (startObj['date'] != null) {
        isAllDay = true;
        startAt = DateTime.tryParse(startObj['date'].toString()) ?? startAt;
        final rawEnd = endObj?['date'] != null
            ? DateTime.tryParse(endObj!['date'].toString())
            : null;
        if (rawEnd != null) {
          final inclusive = DateTime(rawEnd.year, rawEnd.month, rawEnd.day - 1);
          endAt = inclusive.isBefore(startAt) ? startAt : inclusive;
        } else {
          endAt = startAt;
        }
      } else if (startObj['dateTime'] != null) {
        startAt = (DateTime.tryParse(startObj['dateTime'].toString()) ?? startAt).toLocal();
        final rawEnd = endObj?['dateTime'] != null
            ? DateTime.tryParse(endObj!['dateTime'].toString())?.toLocal()
            : null;
        endAt = (rawEnd != null && rawEnd.isAfter(startAt))
            ? rawEnd
            : startAt.add(const Duration(hours: 1));
      }
    }

    String? rrule;
    final recList = item['recurrence'] as List?;
    if (recList != null) {
      for (final r in recList) {
        final s = r.toString().trim();
        if (s.startsWith('RRULE:')) {
          rrule = s.substring(6);
          break;
        }
      }
    }

    final priv = ((item['extendedProperties'] as Map?)?['private'] as Map?) ?? const {};
    final localId = priv['sharecalId']?.toString();

    return CalendarEvent(
      id: (localId != null && localId.isNotEmpty) ? localId : 'gcal_$gId',
      calendarId: localCalendarId,
      categoryId: fallbackCategoryId,
      title: title,
      isAllDay: isAllDay,
      startAt: startAt,
      endAt: endAt,
      rrule: rrule,
      locationName: item['location']?.toString(),
      description: item['description']?.toString(),
      isCancelled: isCancelledTitle,
      googleEventId: gId,
      updatedAtMs: updatedMs,
      isDeleted: isDeleted,
    );
  }

  /// 공동 달력에 일정 Push (신규 POST / 수정 PATCH, 404 시 POST 폴백) -> googleEventId 반환
  static Future<String?> upsertEvent({
    required String accessToken,
    required String googleCalendarId,
    required CalendarEvent event,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final encodedCalId = Uri.encodeComponent(googleCalendarId);
      final bodyBytes = utf8.encode(jsonEncode(buildGoogleEventBody(event)));

      if (event.googleEventId != null && event.googleEventId!.isNotEmpty) {
        final encodedEvId = Uri.encodeComponent(event.googleEventId!);
        final patchReq = await client.patchUrl(
          Uri.parse(
            'https://www.googleapis.com/calendar/v3/calendars/$encodedCalId/events/$encodedEvId',
          ),
        );
        patchReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
        patchReq.headers.contentType = ContentType.json;
        patchReq.add(bodyBytes);
        final patchResp = await patchReq.close();
        if (patchResp.statusCode == 200 || patchResp.statusCode == 201) {
          final data = jsonDecode(await patchResp.transform(utf8.decoder).join()) as Map<String, dynamic>;
          return data['id']?.toString() ?? event.googleEventId;
        }
        await patchResp.drain<void>();
        if (patchResp.statusCode != 404 && patchResp.statusCode != 410) {
          return event.googleEventId;
        }
      }

      final postReq = await client.postUrl(
        Uri.parse('https://www.googleapis.com/calendar/v3/calendars/$encodedCalId/events'),
      );
      postReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      postReq.headers.contentType = ContentType.json;
      postReq.add(bodyBytes);
      final postResp = await postReq.close();
      if (postResp.statusCode == 200 || postResp.statusCode == 201) {
        final data = jsonDecode(await postResp.transform(utf8.decoder).join()) as Map<String, dynamic>;
        return data['id']?.toString();
      }
      await postResp.drain<void>();
      return event.googleEventId;
    } catch (_) {
      return event.googleEventId;
    } finally {
      client.close();
    }
  }

  /// 공동 달력 원격 일정 삭제
  static Future<bool> deleteEvent({
    required String accessToken,
    required String googleCalendarId,
    required String googleEventId,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final encodedCalId = Uri.encodeComponent(googleCalendarId);
      final encodedEvId = Uri.encodeComponent(googleEventId);
      final req = await client.deleteUrl(
        Uri.parse(
          'https://www.googleapis.com/calendar/v3/calendars/$encodedCalId/events/$encodedEvId',
        ),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final resp = await req.close();
      await resp.drain<void>();
      return resp.statusCode == 200 ||
          resp.statusCode == 204 ||
          resp.statusCode == 404 ||
          resp.statusCode == 410;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  /// 사용자가 초대받아 수락한 Google 공유 달력 목록 자동 조회 (primary 제외)
  static Future<List<AppCalendar>> fetchSharedCalendarsList({
    required String accessToken,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.getUrl(
        Uri.parse('https://www.googleapis.com/calendar/v3/users/me/calendarList'),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final resp = await req.close();
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return const [];
      }
      final body = jsonDecode(await resp.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final items = (body['items'] as List?) ?? const [];
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final out = <AppCalendar>[];
      for (final raw in items.whereType<Map<String, dynamic>>()) {
        final isPrimary = raw['primary'] as bool? ?? false;
        final gCalId = raw['id']?.toString() ?? '';
        if (isPrimary || gCalId.isEmpty) continue;
        // 한국 공휴일/생일 등 Google 기본 구독 캘린더는 ShareCal 내장 공휴일과 중복되므로 제외
        if (gCalId.contains('#holiday@group.v.calendar.google.com') ||
            gCalId.contains('#contacts@group.v.calendar.google.com')) {
          continue;
        }
        final accessRole = raw['accessRole']?.toString() ?? 'reader';
        if (accessRole != 'owner' && accessRole != 'writer' && accessRole != 'reader') {
          continue;
        }
        final summary = raw['summaryOverride']?.toString() ??
            raw['summary']?.toString() ??
            '공유 달력';
        final bgHex = raw['backgroundColor']?.toString();
        int colorVal = 0xFF3E8064;
        if (bgHex != null && bgHex.startsWith('#') && bgHex.length == 7) {
          colorVal = int.tryParse('FF${bgHex.substring(1)}', radix: 16) ?? colorVal;
        }
        out.add(
          AppCalendar(
            id: 'gshared_${gCalId.hashCode.abs()}',
            name: summary,
            sourceType: CalendarSourceType.googleShared,
            colorValue: colorVal,
            isVisible: true,
            googleCalendarId: gCalId,
            updatedAtMs: nowMs,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    } finally {
      client.close();
    }
  }

  /// 특정 Google 공동 달력의 원격 일정 목록 조회 (최근 90일 ~ 향후 365일)
  static Future<List<CalendarEvent>?> listEvents({
    required String accessToken,
    required String googleCalendarId,
    required String localCalendarId,
    required String fallbackCategoryId,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final encodedCalId = Uri.encodeComponent(googleCalendarId);
      final timeMin = DateTime.now()
          .subtract(const Duration(days: 90))
          .toUtc()
          .toIso8601String();
      final uri = Uri.parse(
        'https://www.googleapis.com/calendar/v3/calendars/$encodedCalId/events'
        '?singleEvents=false&showDeleted=true&maxResults=250&timeMin=${Uri.encodeQueryComponent(timeMin)}',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final resp = await req.close();
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      final body = jsonDecode(await resp.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final items = (body['items'] as List?) ?? const [];
      final out = <CalendarEvent>[];
      for (final raw in items.whereType<Map<String, dynamic>>()) {
        final ev = parseGoogleEvent(
          item: raw,
          localCalendarId: localCalendarId,
          fallbackCategoryId: fallbackCategoryId,
        );
        if (ev != null) out.add(ev);
      }
      return out;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  /// 로컬 일정과 원격 Google 공동 달력 일정을 googleEventId / id + updatedAtMs(LWW) 기준으로 안전 병합
  static List<CalendarEvent> mergeSharedCalendarEvents({
    required List<CalendarEvent> localEvents,
    required List<CalendarEvent> remoteEvents,
  }) {
    final byId = <String, CalendarEvent>{for (final e in localEvents) e.id: e};
    final idByGoogleId = <String, String>{
      for (final e in localEvents)
        if (e.googleEventId != null && e.googleEventId!.isNotEmpty) e.googleEventId!: e.id,
    };

    for (final remote in remoteEvents) {
      final existingKey = (remote.googleEventId != null &&
              idByGoogleId.containsKey(remote.googleEventId!))
          ? idByGoogleId[remote.googleEventId!]!
          : (byId.containsKey(remote.id) ? remote.id : null);

      if (existingKey == null) {
        if (!remote.isDeleted) {
          byId[remote.id] = remote;
          if (remote.googleEventId != null) {
            idByGoogleId[remote.googleEventId!] = remote.id;
          }
        }
      } else {
        final existing = byId[existingKey]!;
        if (remote.updatedAtMs > existing.updatedAtMs) {
          // 로컬 전용 확장 필드(기념일·스티커·필수 강조 등)는 보존하면서 원격 일정 내용 반영
          byId[existingKey] = existing.copyWith(
            title: remote.title,
            isAllDay: remote.isAllDay,
            startAt: remote.startAt,
            endAt: remote.endAt,
            rrule: remote.rrule,
            locationName: remote.locationName,
            description: remote.description,
            isCancelled: remote.isCancelled,
            googleEventId: remote.googleEventId ?? existing.googleEventId,
            isDeleted: remote.isDeleted,
            updatedAtMs: remote.updatedAtMs,
          );
        } else if (existing.googleEventId == null && remote.googleEventId != null) {
          byId[existingKey] = existing.copyWith(googleEventId: remote.googleEventId);
        }
      }
    }
    return byId.values.toList();
  }

  /// 초대받은 공동 달력 발견 + 공동 달력 일정 양방향 Push/Pull 일괄 동기화
  static Future<({List<AppCalendar> calendars, List<CalendarEvent> events})>
      syncSharedCalendarsAndEvents({
    required String? accessToken,
    required List<AppCalendar> localCalendars,
    required List<CalendarEvent> localEvents,
    required String fallbackCategoryId,
  }) async {
    if (accessToken == null || accessToken.trim().isEmpty) {
      return (calendars: localCalendars, events: localEvents);
    }

    // 1) 초대받아 수락한 Google 공유 달력 자동 발견 & 로컬 목록에 병합
    final remoteSharedCals = await fetchSharedCalendarsList(accessToken: accessToken);
    final mergedCalendars = [...localCalendars];
    final knownGoogleCalIds = mergedCalendars
        .map((c) => c.googleCalendarId)
        .whereType<String>()
        .toSet();
    for (final rc in remoteSharedCals) {
      if (rc.googleCalendarId != null && !knownGoogleCalIds.contains(rc.googleCalendarId)) {
        mergedCalendars.add(rc);
        knownGoogleCalIds.add(rc.googleCalendarId!);
      }
    }

    // 2) googleCalendarId가 연결된 모든 공동 달력에 대해 Push -> Pull 양방향 병합
    final sharedTargets = mergedCalendars
        .where((c) =>
            c.sourceType == CalendarSourceType.googleShared &&
            c.googleCalendarId != null &&
            c.googleCalendarId!.isNotEmpty)
        .toList();
    if (sharedTargets.isEmpty) {
      return (calendars: mergedCalendars, events: localEvents);
    }

    var workingEvents = [...localEvents];
    for (final cal in sharedTargets) {
      final gCalId = cal.googleCalendarId!;

      // 2-a) 로컬에서 새로 만들었거나 수정/삭제된 공동 달력 일정 Push
      for (int i = 0; i < workingEvents.length; i++) {
        final ev = workingEvents[i];
        if (ev.calendarId != cal.id || ev.id.startsWith('ek_ev_')) continue;
        if (ev.isDeleted) {
          if (ev.googleEventId != null && ev.googleEventId!.isNotEmpty) {
            await deleteEvent(
              accessToken: accessToken,
              googleCalendarId: gCalId,
              googleEventId: ev.googleEventId!,
            );
          }
        } else if (ev.googleEventId == null || ev.googleEventId!.isEmpty) {
          final createdId = await upsertEvent(
            accessToken: accessToken,
            googleCalendarId: gCalId,
            event: ev,
          );
          if (createdId != null && createdId.isNotEmpty) {
            workingEvents[i] = ev.copyWith(googleEventId: createdId);
          }
        }
      }

      // 2-b) 가족/동료가 추가·수정한 원격 일정 Pull & LWW 병합
      final remoteEvents = await listEvents(
        accessToken: accessToken,
        googleCalendarId: gCalId,
        localCalendarId: cal.id,
        fallbackCategoryId: fallbackCategoryId,
      );
      if (remoteEvents != null) {
        workingEvents = mergeSharedCalendarEvents(
          localEvents: workingEvents,
          remoteEvents: remoteEvents,
        );
      }
    }

    return (calendars: mergedCalendars, events: workingEvents);
  }
}
