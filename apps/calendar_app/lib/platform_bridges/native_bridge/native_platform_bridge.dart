import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/html_description_cleaner.dart';
import '../../domain/models/calendar_models.dart';

class DeviceCalendarSyncResult {
  final bool granted;
  final List<AppCalendar> calendars;
  final List<CalendarEvent> events;

  const DeviceCalendarSyncResult({
    required this.granted,
    required this.calendars,
    required this.events,
  });
}

class SharedCapturePayload {
  final String? text;
  final String? imagePath;
  final String source;
  final int receivedAtMs;

  const SharedCapturePayload({
    this.text,
    this.imagePath,
    required this.source,
    required this.receivedAtMs,
  });

  bool get hasContent =>
      (text != null && text!.trim().isNotEmpty) ||
      (imagePath != null && imagePath!.trim().isNotEmpty);

  static SharedCapturePayload? fromMap(Map<dynamic, dynamic>? raw) {
    if (raw == null) return null;
    final payload = SharedCapturePayload(
      text: raw['text']?.toString(),
      imagePath: raw['imagePath']?.toString(),
      source: raw['source']?.toString() ?? 'android_share',
      receivedAtMs: (raw['receivedAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
    return payload.hasContent ? payload : null;
  }
}

class NativePlatformBridge {
  static const _channel = MethodChannel('com.smartcal/native');
  static void Function(SharedCapturePayload payload)? _incomingShareListener;
  static bool _channelHandlerBound = false;

  /// Warm Start 시 네이티브(Android ACTION_SEND 등)가 푸시하는 공유 페이로드 리스너 등록
  static void setIncomingShareHandler(
    void Function(SharedCapturePayload payload)? listener,
  ) {
    _incomingShareListener = listener;
    if (!_channelHandlerBound) {
      _channelHandlerBound = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onIncomingShare' && call.arguments is Map) {
          final parsed = SharedCapturePayload.fromMap(
            call.arguments as Map<dynamic, dynamic>,
          );
          if (parsed != null) {
            _incomingShareListener?.call(parsed);
          }
        }
      });
    }
  }

  /// Cold Start 시 네이티브 버퍼에 대기 중인 공유 페이로드 1회 조회 및 소비
  static Future<SharedCapturePayload?> getPendingIncomingShare() async {
    try {
      final raw = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('getPendingIncomingShare');
      return SharedCapturePayload.fromMap(raw);
    } catch (_) {
      return null;
    }
  }

  /// 온디바이스 한국어 OCR (Android ML Kit 내장)로 이미지에서 텍스트 추출
  static Future<String> extractImageText(String imagePath) async {
    try {
      final text = await _channel.invokeMethod<String>('extractImageText', {
        'imagePath': imagePath,
      });
      return (text ?? '').trim();
    } catch (_) {
      return '';
    }
  }

  /// iOS/macOS EventKit 및 Android CalendarContract에서 실제 기기 기본 달력과 일정을 읽어옴
  /// (앱에 직접 연결된 Google 이메일과 동일한 기기 내 달력은 자동 중복 숨김 처리)
  static Future<DeviceCalendarSyncResult> fetchDeviceCalendarsAndEvents({
    String? linkedGoogleEmail,
  }) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getDeviceCalendarsAndEvents');
      if (raw == null || raw['granted'] != true) {
        return const DeviceCalendarSyncResult(granted: false, calendars: [], events: []);
      }

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final rawCals = (raw['calendars'] as List?) ?? [];
      final rawEvents = (raw['events'] as List?) ?? [];

      final palette = [
        AppColors.sky.toARGB32(),
        AppColors.emerald.toARGB32(),
        AppColors.violet.toARGB32(),
        AppColors.coral.toARGB32(),
        AppColors.amber.toARGB32(),
      ];

      final calendars = <AppCalendar>[];
      int colorIdx = 0;
      for (final item in rawCals.whereType<Map<dynamic, dynamic>>()) {
        final id = item['id']?.toString() ?? '';
        final name = item['name']?.toString() ?? '기기 기본 달력';
        final sourceTitle = (item['sourceTitle']?.toString() ?? '').toLowerCase();
        if (id.isEmpty) continue;

        final rawColor = (item['colorValue'] as num?)?.toInt();
        final isDupGoogle = linkedGoogleEmail != null &&
            linkedGoogleEmail.isNotEmpty &&
            (sourceTitle.contains(linkedGoogleEmail.toLowerCase()) ||
                (sourceTitle.contains('gmail') && name.toLowerCase().contains(linkedGoogleEmail.toLowerCase())));

        calendars.add(
          AppCalendar(
            id: id,
            name: name,
            sourceType: CalendarSourceType.appleEventKit,
            accountEmail: sourceTitle,
            colorValue: rawColor ?? palette[colorIdx++ % palette.length],
            isVisible: !isDupGoogle,
            isAutoDeduplicated: isDupGoogle,
            updatedAtMs: nowMs,
          ),
        );
      }

      final events = <CalendarEvent>[];
      for (final item in rawEvents.whereType<Map<dynamic, dynamic>>()) {
        final id = item['id']?.toString() ?? '';
        final calId = item['calendarId']?.toString() ?? '';
        final title = item['title']?.toString() ?? '(제목 없음)';
        final isAllDay = item['isAllDay'] == true;
        final startMs = (item['startAtMs'] as num?)?.toInt() ?? nowMs;
        final endMs = (item['endAtMs'] as num?)?.toInt() ?? (startMs + 3600000);
        final updatedMs = (item['updatedAtMs'] as num?)?.toInt() ?? startMs;
        final loc = item['location']?.toString();
        final cleanedNotes = HtmlDescriptionCleaner.clean(item['notes']?.toString());
        if (id.isEmpty || calId.isEmpty) continue;

        events.add(
          CalendarEvent(
            id: id,
            calendarId: calId,
            categoryId: 'cat_personal',
            title: title,
            isAllDay: isAllDay,
            startAt: DateTime.fromMillisecondsSinceEpoch(startMs),
            endAt: DateTime.fromMillisecondsSinceEpoch(endMs),
            locationName: (loc != null && loc.isNotEmpty) ? loc : null,
            description: cleanedNotes.isNotEmpty ? cleanedNotes : null,
            updatedAtMs: updatedMs,
          ),
        );
      }

      return DeviceCalendarSyncResult(granted: true, calendars: calendars, events: events);
    } catch (_) {
      return const DeviceCalendarSyncResult(granted: false, calendars: [], events: []);
    }
  }

  /// 기기 기본 달력에 새 일정 실제 저장 (미리 알림 EKAlarm / CalendarContract.Reminders + 대상 달력 ID 포함)
  static Future<bool> createDeviceEvent(CalendarEvent event) async {
    try {
      final rawCalId = event.calendarId.startsWith('ek_')
          ? event.calendarId.substring(3)
          : '';
      final res = await _channel.invokeMethod<bool>('createDeviceEvent', {
        'rawCalendarId': rawCalId,
        'title': event.title,
        'isAllDay': event.isAllDay,
        'startAtMs': event.startAt.millisecondsSinceEpoch,
        'endAtMs': event.endAt.millisecondsSinceEpoch,
        'location': event.locationName ?? '',
        'notes': event.description ?? '',
        'reminderMinutes': event.reminderMinutes,
      });
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 실제 OS 로컬 알림 예약 (UNUserNotificationCenter / Android NotificationManager)
  static Future<bool> scheduleLocalNotification({
    required String id,
    required String title,
    required String body,
    double delaySeconds = 2.0,
  }) async {
    try {
      final res = await _channel.invokeMethod<bool>('scheduleLocalNotification', {
        'id': id,
        'title': title,
        'body': body,
        'delaySeconds': delaySeconds,
      });
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 특정 프리픽스(예: ev_{id}_, todo_{id}_)로 등록된 대기 알림 일괄 취소
  static Future<bool> cancelNotificationsByPrefix(String prefix) async {
    try {
      final res = await _channel.invokeMethod<bool>('cancelNotificationsByPrefix', {
        'prefix': prefix,
      });
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 앱 내 모든 대기 알림 전체 취소 (데이터 초기화 시 사용)
  static Future<bool> cancelAllNotifications() async {
    try {
      final res = await _channel.invokeMethod<bool>('cancelAllNotifications');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 실제 OS 네이티브 공유 시트 호출 (실제 렌더링된 카드 PNG 이미지 + 실제 텍스트 내용 동시 전달)
  static Future<bool> openNativeShareSheet(String text, {Uint8List? imageBytes}) async {
    try {
      final res = await _channel.invokeMethod<bool>('shareNative', {
        'text': text,
        'imageBytes': ?imageBytes,
      });
      return res ?? false;
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      return false;
    }
  }

  /// Android SNS/메신저별 스토리·포스트·메시지 전용 Intent 직접 호출
  static Future<bool> shareToTargetApp({
    required String target,
    required String text,
    Uint8List? imageBytes,
  }) async {
    try {
      final res = await _channel.invokeMethod<bool>('shareToTargetApp', {
        'target': target,
        'text': text,
        'imageBytes': ?imageBytes,
      });
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Android Google 메시지 · 삼성 메시지 · 기본 문자 앱 호환 SMS 작성창 호출 (Intent Extra 본문 전달)
  static Future<bool> composeSms({
    required List<String> phones,
    required String body,
  }) async {
    try {
      final res = await _channel.invokeMethod<bool>('composeSms', {
        'phones': phones,
        'body': body,
      });
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Android Google OAuth 브라우저 실행 후 커스텀 스킴 리다이렉트 URI 수신 대기
  static Future<String?> launchOAuthAndWaitRedirect({
    required String authUrl,
    required String callbackScheme,
  }) async {
    try {
      return await _channel.invokeMethod<String>('launchOAuthAndWaitRedirect', {
        'authUrl': authUrl,
        'callbackScheme': callbackScheme,
      });
    } catch (_) {
      return null;
    }
  }

  /// OS 보안 저장소(iOS/macOS Keychain, Android Private Prefs)에 OAuth 토큰 안전 보관
  static Future<bool> saveSecureValue(String key, String value) async {
    try {
      final res = await _channel.invokeMethod<bool>('saveSecureValue', {
        'key': key,
        'value': value,
      });
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> readSecureValue(String key) async {
    try {
      return await _channel.invokeMethod<String>('readSecureValue', {'key': key});
    } catch (_) {
      return null;
    }
  }

  static Future<bool> deleteSecureValue(String key) async {
    try {
      final res = await _channel.invokeMethod<bool>('deleteSecureValue', {'key': key});
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 날씨 조회용 기기 거친 위치(위도·경도) 조회 — 권한 거부·미지원 시 null 반환(도시 선택 폴백)
  static Future<({double lat, double lon})?> getCoarseLocation() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('getCoarseLocation');
      if (raw is Map) {
        final lat = (raw['lat'] as num?)?.toDouble();
        final lon = (raw['lon'] as num?)?.toDouble();
        if (lat != null && lon != null) {
          return (lat: lat, lon: lon);
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// macOS 상단 메뉴바 미니 위젯 & Android/iOS 홈 화면 위젯(일정 · 기념일/D-Day · 포모도로) 스냅샷 전달
  /// null 필드는 네이티브 측 기존 값을 보존하여 포모도로/일정 갱신 간 덮어쓰기를 방지함
  static Future<bool> updateHomeWidgetSnapshot({
    required String title,
    required String summary,
    required List<String> lines,
    List<String>? ddayLines,
    String? todayShiftLabel,
    String? pomodoroStatus,
    String? pomodoroRemaining,
    bool? pomodoroRunning,
  }) async {
    try {
      final res = await _channel.invokeMethod<bool>('updateHomeWidget', {
        'title': title,
        'summary': summary,
        'lines': lines,
        'ddayLines': ?ddayLines,
        'todayShiftLabel': ?todayShiftLabel,
        'pomodoroStatus': ?pomodoroStatus,
        'pomodoroRemaining': ?pomodoroRemaining,
        'pomodoroRunning': ?pomodoroRunning,
      });
      return res ?? false;
    } catch (_) {
      return false;
    }
  }
}
