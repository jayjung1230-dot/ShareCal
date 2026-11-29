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
    final client = HttpClient();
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
    final client = HttpClient();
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
    final client = HttpClient();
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
}
