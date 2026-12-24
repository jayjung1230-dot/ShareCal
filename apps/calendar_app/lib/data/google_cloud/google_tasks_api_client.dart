import 'dart:convert';
import 'dart:io';
import '../../domain/models/calendar_models.dart';

class GoogleTasksSyncResult {
  final List<TodoItem> mergedTodos;
  final bool synced;
  final bool needsReauthForTasks;
  final int remoteTaskCount;
  final String? note;

  const GoogleTasksSyncResult({
    required this.mergedTodos,
    required this.synced,
    this.needsReauthForTasks = false,
    this.remoteTaskCount = 0,
    this.note,
  });
}

/// Google Tasks API v1 (모든 할 일 목록 + 페이지네이션) 양방향 LWW 하이브리드 동기화 클라이언트
/// (제목 · 자유 메모 본문 · 선택 마감일 · 완료 상태 동기화 / 색지·고정·알림은 Drive appDataFolder에서 보존)
class GoogleTasksApiClient {
  static const String _listsUrl = 'https://tasks.googleapis.com/tasks/v1/users/@me/lists';
  static String _tasksUrl(String listId) =>
      'https://tasks.googleapis.com/tasks/v1/lists/${Uri.encodeComponent(listId)}/tasks';

  /// Google Tasks API의 UTC 자정 due 문자열을 시간대 밀림 없이 로컬 날짜(년/월/일)로 안전 변환
  static DateTime? parseGoogleTaskDueDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(raw.trim());
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  static GoogleTasksSyncResult _errorResult({
    required List<TodoItem> localTodos,
    required int statusCode,
    required String body,
  }) {
    if (statusCode == 401) {
      return GoogleTasksSyncResult(
        mergedTodos: localTodos,
        synced: false,
        needsReauthForTasks: true,
        note: 'Google 인증 토큰이 만료되었습니다. 설정에서 Google 계정을 다시 로그인해 주세요.',
      );
    }
    if (statusCode == 403) {
      final lower = body.toLowerCase();
      if (lower.contains('accessnotconfigured') || lower.contains('has not been used')) {
        return GoogleTasksSyncResult(
          mergedTodos: localTodos,
          synced: false,
          needsReauthForTasks: false,
          note: 'Google Cloud Console에서 Google Tasks API를 활성화(Enable)해 주세요.',
        );
      }
      return GoogleTasksSyncResult(
        mergedTodos: localTodos,
        synced: false,
        needsReauthForTasks: true,
        note: 'Google Tasks 연동을 위해 설정에서 Google 계정을 한 번 재연결해 주세요.',
      );
    }
    return GoogleTasksSyncResult(
      mergedTodos: localTodos,
      synced: false,
      note: 'Google Tasks 조회 실패 (HTTP $statusCode)',
    );
  }

  static Future<GoogleTasksSyncResult> syncTodosWithGoogleTasks({
    required String? accessToken,
    required List<TodoItem> localTodos,
    required String fallbackCalendarId,
    required String fallbackCategoryId,
  }) async {
    if (accessToken == null || accessToken.trim().isEmpty) {
      return GoogleTasksSyncResult(mergedTodos: localTodos, synced: false);
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      // 1) 사용자의 모든 Google Tasks 목록 ID 조회 (실패 시 @default 폴백)
      final listIds = <String>[];
      final listsReq = await client.getUrl(Uri.parse('$_listsUrl?maxResults=100'));
      listsReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final listsResp = await listsReq.close();
      final listsBody = await listsResp.transform(utf8.decoder).join();

      if (listsResp.statusCode == 401 || listsResp.statusCode == 403) {
        return _errorResult(
          localTodos: localTodos,
          statusCode: listsResp.statusCode,
          body: listsBody,
        );
      }
      if (listsResp.statusCode == 200) {
        final decoded = jsonDecode(listsBody) as Map<String, dynamic>;
        final rawLists = ((decoded['items'] as List?) ?? const []).whereType<Map<String, dynamic>>();
        for (final item in rawLists) {
          final id = item['id']?.toString();
          if (id != null && id.isNotEmpty) {
            listIds.add(id);
          }
        }
      }
      if (listIds.isEmpty) {
        listIds.add('@default');
      }

      // 2) 각 목록의 모든 페이지(nextPageToken)에서 Google Tasks 조회
      final remoteByTaskId = <String, Map<String, dynamic>>{};
      final remoteListIdByTaskId = <String, String>{};
      for (final listId in listIds) {
        String? pageToken;
        for (int page = 0; page < 10; page++) {
          final qp = <String, String>{
            'showCompleted': 'true',
            'showHidden': 'true',
            'maxResults': '100',
            if (pageToken != null && pageToken.isNotEmpty) 'pageToken': pageToken,
          };
          final listUri = Uri.parse(_tasksUrl(listId)).replace(queryParameters: qp);
          final req = await client.getUrl(listUri);
          req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
          final resp = await req.close();
          final body = await resp.transform(utf8.decoder).join();

          if (resp.statusCode == 401 || resp.statusCode == 403) {
            return _errorResult(
              localTodos: localTodos,
              statusCode: resp.statusCode,
              body: body,
            );
          }
          if (resp.statusCode != 200) {
            if (listId == listIds.first && page == 0) {
              return _errorResult(
                localTodos: localTodos,
                statusCode: resp.statusCode,
                body: body,
              );
            }
            break;
          }

          final jsonMap = jsonDecode(body) as Map<String, dynamic>;
          final rawItems = ((jsonMap['items'] as List?) ?? const []).whereType<Map<String, dynamic>>();
          for (final item in rawItems) {
            final tid = item['id']?.toString();
            if (tid != null && tid.isNotEmpty) {
              remoteByTaskId[tid] = item;
              remoteListIdByTaskId[tid] = listId;
            }
          }

          pageToken = jsonMap['nextPageToken']?.toString();
          if (pageToken == null || pageToken.isEmpty) break;
        }
      }

      final defaultListId = listIds.first;
      final resultTodos = <TodoItem>[];
      final matchedRemoteIds = <String>{};

      // 3) 로컬 항목 기준 LWW 병합 + Google Tasks 반영
      for (final local in localTodos) {
        final remote = local.googleTaskId != null ? remoteByTaskId[local.googleTaskId] : null;
        if (remote != null) {
          final taskId = local.googleTaskId!;
          final targetListId = remoteListIdByTaskId[taskId] ?? defaultListId;
          matchedRemoteIds.add(taskId);
          final remoteUpdatedMs =
              DateTime.tryParse(remote['updated']?.toString() ?? '')?.millisecondsSinceEpoch ?? 0;

          if (local.isDeleted) {
            if (local.updatedAtMs >= remoteUpdatedMs) {
              await _deleteRemoteTask(client, accessToken, targetListId, taskId);
            }
            resultTodos.add(local);
            continue;
          }

          if (remote['deleted'] == true) {
            if (remoteUpdatedMs >= local.updatedAtMs) {
              resultTodos.add(
                local.copyWith(isDeleted: true, updatedAtMs: remoteUpdatedMs),
              );
            } else if (!local.isDeleted) {
              final recreatedId = await _createRemoteTask(client, accessToken, targetListId, local);
              resultTodos.add(
                recreatedId != null ? local.copyWith(googleTaskId: recreatedId) : local,
              );
            } else {
              resultTodos.add(local);
            }
            continue;
          }

          if (remoteUpdatedMs > local.updatedAtMs) {
            final remoteDue = parseGoogleTaskDueDate(remote['due']?.toString());
            final isFree = remoteDue == null;
            final mergedDate = remoteDue ?? local.dueDateOnly;
            final sameDay = mergedDate == local.dueDateOnly;

            resultTodos.add(
              local.copyWith(
                title: (remote['title']?.toString() ?? local.title).trim(),
                memo: remote['notes']?.toString() ?? '',
                dueDate: mergedDate,
                // Google Tasks API는 due 시각을 버리므로 같은 날이면 로컬 dueTime 보존
                dueTime: sameDay ? local.dueTime : null,
                isFreeMemo: isFree,
                isCompleted: remote['status'] == 'completed',
                updatedAtMs: remoteUpdatedMs,
              ),
            );
          } else {
            await _patchRemoteTask(client, accessToken, targetListId, taskId, local);
            resultTodos.add(local);
          }
        } else {
          if (local.isDeleted) {
            resultTodos.add(local);
            continue;
          }
          // 기존에 Google Tasks에 연동됐던 항목이 원격 목록에서 사라졌다면 원격 삭제를 존중
          if (local.googleTaskId != null && local.googleTaskId!.isNotEmpty) {
            resultTodos.add(
              local.copyWith(
                isDeleted: true,
                updatedAtMs: DateTime.now().millisecondsSinceEpoch,
              ),
            );
            continue;
          }
          final createdId = await _createRemoteTask(client, accessToken, defaultListId, local);
          resultTodos.add(
            createdId != null ? local.copyWith(googleTaskId: createdId) : local,
          );
        }
      }

      // 4) 원격에만 존재하는 Google Tasks 항목 가져오기 (마감일 없으면 자유 메모로 자동 변환)
      int activeRemoteCount = 0;
      for (final entry in remoteByTaskId.entries) {
        final remote = entry.value;
        if (remote['deleted'] == true) continue;
        final title = (remote['title']?.toString() ?? '').trim();
        if (title.isEmpty) continue;
        activeRemoteCount++;
        if (matchedRemoteIds.contains(entry.key)) continue;
        final remoteDue = parseGoogleTaskDueDate(remote['due']?.toString());
        final now = DateTime.now();
        final updatedMs =
            DateTime.tryParse(remote['updated']?.toString() ?? '')?.millisecondsSinceEpoch ??
                now.millisecondsSinceEpoch;
        resultTodos.add(
          TodoItem(
            id: 'gtask_${entry.key}',
            calendarId: fallbackCalendarId,
            categoryId: fallbackCategoryId,
            title: title,
            memo: remote['notes']?.toString(),
            dueDate: remoteDue ?? DateTime(now.year, now.month, now.day),
            isFreeMemo: remoteDue == null,
            googleTaskId: entry.key,
            isCompleted: remote['status'] == 'completed',
            updatedAtMs: updatedMs,
          ),
        );
      }

      return GoogleTasksSyncResult(
        mergedTodos: resultTodos,
        synced: true,
        remoteTaskCount: activeRemoteCount,
      );
    } catch (e) {
      return GoogleTasksSyncResult(
        mergedTodos: localTodos,
        synced: false,
        note: 'Google Tasks 연결 오류: 네트워크 상태를 확인해 주세요.',
      );
    } finally {
      client.close();
    }
  }

  static Map<String, dynamic> _toGoogleTaskBody(TodoItem item) {
    final map = <String, dynamic>{
      'title': item.title,
      'status': item.isCompleted ? 'completed' : 'needsAction',
      'notes': item.memo?.trim() ?? '',
    };
    if (!item.isFreeMemo) {
      final d = item.dueDateOnly;
      map['due'] = DateTime.utc(d.year, d.month, d.day).toIso8601String();
    } else {
      map['due'] = null;
    }
    return map;
  }

  static Future<String?> _createRemoteTask(
    HttpClient client,
    String accessToken,
    String listId,
    TodoItem item,
  ) async {
    try {
      final req = await client.postUrl(Uri.parse(_tasksUrl(listId)));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(_toGoogleTaskBody(item))));
      final resp = await req.close();
      final text = await resp.transform(utf8.decoder).join();
      if (resp.statusCode == 200 || resp.statusCode == 201) {
        return (jsonDecode(text) as Map<String, dynamic>)['id']?.toString();
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _patchRemoteTask(
    HttpClient client,
    String accessToken,
    String listId,
    String taskId,
    TodoItem item,
  ) async {
    try {
      final req = await client.patchUrl(Uri.parse('${_tasksUrl(listId)}/${Uri.encodeComponent(taskId)}'));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(_toGoogleTaskBody(item))));
      await (await req.close()).drain<void>();
    } catch (_) {}
  }

  static Future<void> _deleteRemoteTask(
    HttpClient client,
    String accessToken,
    String listId,
    String taskId,
  ) async {
    try {
      final req = await client.deleteUrl(Uri.parse('${_tasksUrl(listId)}/${Uri.encodeComponent(taskId)}'));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      await (await req.close()).drain<void>();
    } catch (_) {}
  }
}
