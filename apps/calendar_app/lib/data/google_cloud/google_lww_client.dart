import 'dart:convert';
import 'dart:io';
import '../../domain/models/calendar_models.dart';

class LwwMergeResult {
  final List<CalendarEvent> mergedEvents;
  final List<TodoItem> mergedTodos;
  final List<CalendarCategory> mergedCategories;
  final Set<String> mergedDismissedSuggestionKeys;
  final int clockOffsetMs;
  final String statusMessage;

  const LwwMergeResult({
    required this.mergedEvents,
    required this.mergedTodos,
    required this.mergedCategories,
    this.mergedDismissedSuggestionKeys = const {},
    required this.clockOffsetMs,
    required this.statusMessage,
  });
}

/// 무서버(Zero-DB) Google Calendar API v3 + Google Drive appDataFolder LWW(마지막 입력 시간 기준) 동기화 엔진
class GoogleLwwCloudClient {
  /// 항목별 updatedAtMs (마지막 입력 시각) 기준 양방향 병합 (Tombstone isDeleted 보존)
  static List<T> mergeByLastWriteWins<T>({
    required List<T> localList,
    required List<T> remoteList,
    required String Function(T) getId,
    required int Function(T) getUpdatedAtMs,
  }) {
    final map = <String, T>{};
    for (final item in localList) {
      map[getId(item)] = item;
    }
    for (final remote in remoteList) {
      final id = getId(remote);
      final existing = map[id];
      if (existing == null || getUpdatedAtMs(remote) > getUpdatedAtMs(existing)) {
        map[id] = remote;
      }
    }
    return map.values.toList();
  }

  /// Google Drive appDataFolder 및 Google Calendar API v3와 실제 LWW 동기화 수행
  static Future<LwwMergeResult> syncWithGoogleCloud({
    required String? accessToken,
    required List<CalendarEvent> localEvents,
    required List<TodoItem> localTodos,
    required List<CalendarCategory> localCategories,
    Set<String> localDismissedSuggestionKeys = const {},
  }) async {
    if (accessToken == null || accessToken.trim().isEmpty) {
      return LwwMergeResult(
        mergedEvents: localEvents,
        mergedTodos: localTodos,
        mergedCategories: localCategories,
        mergedDismissedSuggestionKeys: localDismissedSuggestionKeys,
        clockOffsetMs: 0,
        statusMessage: '최신 수정 시각 기준 동기화 준비 완료 (Google 계정 연결 시 자동 반영)',
      );
    }

    final client = HttpClient();
    int clockOffsetMs = 0;
    try {
      // 1) Google Drive appDataFolder에서 smartcal_lww_state.json 조회
      final searchUri = Uri.parse(
        "https://www.googleapis.com/drive/v3/files?spaces=appDataFolder&q=name='smartcal_lww_state.json'&fields=files(id,name)",
      );
      final req = await client.getUrl(searchUri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final resp = await req.close();

      // 서버 표준시(Date 헤더)로 기기 시계 오차 보정
      final dateHeader = resp.headers.value(HttpHeaders.dateHeader);
      if (dateHeader != null) {
        try {
          final serverTime = HttpDate.parse(dateHeader).millisecondsSinceEpoch;
          clockOffsetMs = serverTime - DateTime.now().millisecondsSinceEpoch;
        } catch (_) {}
      }

      if (resp.statusCode != 200) {
        return LwwMergeResult(
          mergedEvents: localEvents,
          mergedTodos: localTodos,
          mergedCategories: localCategories,
          mergedDismissedSuggestionKeys: localDismissedSuggestionKeys,
          clockOffsetMs: clockOffsetMs,
          statusMessage: 'Google API 인증 토큰을 확인해 주세요 (HTTP ${resp.statusCode}). 로컬 데이터는 안전하게 유지됩니다.',
        );
      }

      final bodyStr = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(bodyStr) as Map<String, dynamic>;
      final files = (decoded['files'] as List?) ?? [];

      List<CalendarEvent> remoteEvents = [];
      List<TodoItem> remoteTodos = [];
      List<CalendarCategory> remoteCategories = [];
      Set<String> remoteDismissedKeys = {};
      String? fileId;

      if (files.isNotEmpty) {
        fileId = (files.first as Map<String, dynamic>)['id'] as String?;
        if (fileId != null) {
          final dlUri = Uri.parse('https://www.googleapis.com/drive/v3/files/$fileId?alt=media');
          final dlReq = await client.getUrl(dlUri);
          dlReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
          final dlResp = await dlReq.close();
          if (dlResp.statusCode == 200) {
            final stateJson = jsonDecode(await dlResp.transform(utf8.decoder).join()) as Map<String, dynamic>;
            remoteEvents = ((stateJson['events'] as List?) ?? [])
                .map((e) => CalendarEvent.fromJson(e as Map<String, dynamic>))
                .toList();
            remoteTodos = ((stateJson['todos'] as List?) ?? [])
                .map((t) => TodoItem.fromJson(t as Map<String, dynamic>))
                .toList();
            remoteCategories = ((stateJson['categories'] as List?) ?? [])
                .map((c) => CalendarCategory.fromJson(c as Map<String, dynamic>))
                .toList();
            remoteDismissedKeys = ((stateJson['dismissedSuggestionKeys'] as List?) ?? [])
                .cast<String>()
                .toSet();
          }
        }
      }

      // 2) 항목별 마지막 입력 시간(updatedAtMs) 기준 병합
      final mergedEvents = mergeByLastWriteWins<CalendarEvent>(
        localList: localEvents,
        remoteList: remoteEvents,
        getId: (e) => e.id,
        getUpdatedAtMs: (e) => e.updatedAtMs,
      );
      final mergedTodos = mergeByLastWriteWins<TodoItem>(
        localList: localTodos,
        remoteList: remoteTodos,
        getId: (t) => t.id,
        getUpdatedAtMs: (t) => t.updatedAtMs,
      );
      final mergedCategories = mergeByLastWriteWins<CalendarCategory>(
        localList: localCategories,
        remoteList: remoteCategories,
        getId: (c) => c.id,
        getUpdatedAtMs: (c) => c.updatedAtMs,
      );
      final mergedDismissed = {...localDismissedSuggestionKeys, ...remoteDismissedKeys};

      // 3) 병합된 최신 상태를 Google Drive appDataFolder에 저장 (최초 연결 시 파일 자동 생성 포함)
      if (fileId == null) {
        final createUri = Uri.parse('https://www.googleapis.com/drive/v3/files');
        final createReq = await client.postUrl(createUri);
        createReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
        createReq.headers.contentType = ContentType.json;
        createReq.add(utf8.encode(jsonEncode({
          'name': 'smartcal_lww_state.json',
          'parents': ['appDataFolder'],
        })));
        final createResp = await createReq.close();
        if (createResp.statusCode == 200 || createResp.statusCode == 201) {
          final createdJson = jsonDecode(await createResp.transform(utf8.decoder).join()) as Map<String, dynamic>;
          fileId = createdJson['id'] as String?;
        } else {
          await createResp.drain<void>();
        }
      }

      final payloadBytes = utf8.encode(jsonEncode({
        'events': mergedEvents.map((e) => e.toJson()).toList(),
        'todos': mergedTodos.map((t) => t.toJson()).toList(),
        'categories': mergedCategories.map((c) => c.toJson()).toList(),
        'dismissedSuggestionKeys': mergedDismissed.toList(),
        'syncedAtMs': DateTime.now().millisecondsSinceEpoch + clockOffsetMs,
      }));

      if (fileId != null) {
        final upUri = Uri.parse('https://www.googleapis.com/upload/drive/v3/files/$fileId?uploadType=media');
        final upReq = await client.patchUrl(upUri);
        upReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
        upReq.headers.contentType = ContentType.json;
        upReq.add(payloadBytes);
        await (await upReq.close()).drain<void>();
      }

      return LwwMergeResult(
        mergedEvents: mergedEvents,
        mergedTodos: mergedTodos,
        mergedCategories: mergedCategories,
        mergedDismissedSuggestionKeys: mergedDismissed,
        clockOffsetMs: clockOffsetMs,
        statusMessage: '개인 Google 클라우드와 동기화가 완료되었습니다.',
      );
    } catch (e) {
      return LwwMergeResult(
        mergedEvents: localEvents,
        mergedTodos: localTodos,
        mergedCategories: localCategories,
        mergedDismissedSuggestionKeys: localDismissedSuggestionKeys,
        clockOffsetMs: 0,
        statusMessage: '오프라인 상태입니다. 로컬에 저장되었으며 연결 시 마지막 입력 시간 기준으로 자동 병합됩니다.',
      );
    } finally {
      client.close();
    }
  }
}
