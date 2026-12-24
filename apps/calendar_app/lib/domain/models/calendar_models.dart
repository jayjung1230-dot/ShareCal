import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'anniversary_models.dart';

export 'anniversary_models.dart';

enum CalendarSourceType {
  localOnly,
  googlePrimary,
  googleShared,
  appleEventKit,
  androidContract,
}

enum SharedCalendarRole {
  owner,
  writer,
  reader,
}

class SharedCalendarMember {
  final String email;
  final String displayName;
  final SharedCalendarRole role;
  final int invitedAtMs;
  final bool isAccepted;

  const SharedCalendarMember({
    required this.email,
    required this.displayName,
    required this.role,
    required this.invitedAtMs,
    this.isAccepted = false,
  });

  SharedCalendarMember copyWith({
    String? displayName,
    SharedCalendarRole? role,
    bool? isAccepted,
  }) {
    return SharedCalendarMember(
      email: email,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      invitedAtMs: invitedAtMs,
      isAccepted: isAccepted ?? this.isAccepted,
    );
  }

  Map<String, dynamic> toJson() => {
        'email': email,
        'displayName': displayName,
        'role': role.name,
        'invitedAtMs': invitedAtMs,
        'isAccepted': isAccepted,
      };

  factory SharedCalendarMember.fromJson(Map<String, dynamic> json) =>
      SharedCalendarMember(
        email: json['email'] as String,
        displayName: (json['displayName'] as String?) ?? (json['email'] as String),
        role: SharedCalendarRole.values.firstWhere(
          (r) => r.name == json['role'],
          orElse: () => SharedCalendarRole.writer,
        ),
        invitedAtMs: json['invitedAtMs'] as int? ?? 0,
        isAccepted: json['isAccepted'] as bool? ?? false,
      );
}

class AppCalendar {
  final String id;
  final String name;
  final CalendarSourceType sourceType;
  final String? accountEmail;
  final int colorValue;
  final bool isVisible;
  final bool isAutoDeduplicated;
  final List<SharedCalendarMember> members;
  final String? shareInviteCode;
  final String? googleCalendarId;
  final int updatedAtMs;

  const AppCalendar({
    required this.id,
    required this.name,
    required this.sourceType,
    this.accountEmail,
    required this.colorValue,
    this.isVisible = true,
    this.isAutoDeduplicated = false,
    this.members = const [],
    this.shareInviteCode,
    this.googleCalendarId,
    required this.updatedAtMs,
  });

  Color get color => Color(colorValue);

  AppCalendar copyWith({
    String? name,
    int? colorValue,
    bool? isVisible,
    bool? isAutoDeduplicated,
    List<SharedCalendarMember>? members,
    String? shareInviteCode,
    String? googleCalendarId,
    int? updatedAtMs,
  }) {
    return AppCalendar(
      id: id,
      name: name ?? this.name,
      sourceType: sourceType,
      accountEmail: accountEmail,
      colorValue: colorValue ?? this.colorValue,
      isVisible: isVisible ?? this.isVisible,
      isAutoDeduplicated: isAutoDeduplicated ?? this.isAutoDeduplicated,
      members: members ?? this.members,
      shareInviteCode: shareInviteCode ?? this.shareInviteCode,
      googleCalendarId: googleCalendarId ?? this.googleCalendarId,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sourceType': sourceType.name,
        'accountEmail': accountEmail,
        'colorValue': colorValue,
        'isVisible': isVisible,
        'isAutoDeduplicated': isAutoDeduplicated,
        'members': members.map((m) => m.toJson()).toList(),
        'shareInviteCode': shareInviteCode,
        'googleCalendarId': googleCalendarId,
        'updatedAtMs': updatedAtMs,
      };

  factory AppCalendar.fromJson(Map<String, dynamic> json) => AppCalendar(
        id: json['id'] as String,
        name: json['name'] as String,
        sourceType: CalendarSourceType.values.firstWhere(
          (e) => e.name == json['sourceType'],
          orElse: () => CalendarSourceType.localOnly,
        ),
        accountEmail: json['accountEmail'] as String?,
        colorValue: json['colorValue'] as int,
        isVisible: json['isVisible'] as bool? ?? true,
        isAutoDeduplicated: json['isAutoDeduplicated'] as bool? ?? false,
        members: ((json['members'] as List?) ?? [])
            .whereType<Map<String, dynamic>>()
            .map(SharedCalendarMember.fromJson)
            .toList(),
        shareInviteCode: json['shareInviteCode'] as String?,
        googleCalendarId: json['googleCalendarId'] as String?,
        updatedAtMs: json['updatedAtMs'] as int? ?? 0,
      );
}

class CalendarCategory {
  final String id;
  final String name;
  final int colorValue;
  final int googleColorId;
  final int updatedAtMs;
  final bool isDeleted;

  const CalendarCategory({
    required this.id,
    required this.name,
    required this.colorValue,
    this.googleColorId = 1,
    required this.updatedAtMs,
    this.isDeleted = false,
  });

  Color get color => Color(colorValue);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'colorValue': colorValue,
        'googleColorId': googleColorId,
        'updatedAtMs': updatedAtMs,
        'isDeleted': isDeleted,
      };

  factory CalendarCategory.fromJson(Map<String, dynamic> json) => CalendarCategory(
        id: json['id'] as String,
        name: json['name'] as String,
        colorValue: json['colorValue'] as int,
        googleColorId: json['googleColorId'] as int? ?? 1,
        updatedAtMs: json['updatedAtMs'] as int? ?? 0,
        isDeleted: json['isDeleted'] as bool? ?? false,
      );
}

/// Google Calendar 표준 입력 스키마 기반 일정 모델 (LWW updatedAtMs 포함)
class CalendarEvent {
  final String id;
  final String calendarId;
  final String categoryId;
  final String title;
  final bool isAllDay;
  final DateTime startAt;
  final DateTime endAt;
  final String timezone;
  final String? rrule;
  final bool isLunar;
  final String? lunarLabel;
  final String? locationName;
  final String? description;
  final String? conferenceUrl;
  final List<String> attendees;
  final List<int> reminderMinutes;
  final List<String> attachments;
  final String visibility; // default | public | private
  final String transparency; // opaque | transparent
  final bool showDday;
  final bool isMustKeep;
  final String? stickerId;
  final int? emphasisColorValue;
  final AnniversaryKind? anniversaryKind;
  final DateTime? anniversaryOriginDate;
  final List<GiftHistoryEntry> giftHistory;
  final bool isCancelled;
  final String? googleEventId;
  final int updatedAtMs;
  final bool isDeleted;

  const CalendarEvent({
    required this.id,
    required this.calendarId,
    required this.categoryId,
    required this.title,
    this.isAllDay = false,
    required this.startAt,
    required this.endAt,
    this.timezone = 'Asia/Seoul',
    this.rrule,
    this.isLunar = false,
    this.lunarLabel,
    this.locationName,
    this.description,
    this.conferenceUrl,
    this.attendees = const [],
    this.reminderMinutes = const [30],
    this.attachments = const [],
    this.visibility = 'default',
    this.transparency = 'opaque',
    this.showDday = false,
    this.isMustKeep = false,
    this.stickerId,
    this.emphasisColorValue,
    this.anniversaryKind,
    this.anniversaryOriginDate,
    this.giftHistory = const [],
    this.isCancelled = false,
    this.googleEventId,
    required this.updatedAtMs,
    this.isDeleted = false,
  });

  DateTime get startDateOnly => DateTime(startAt.year, startAt.month, startAt.day);
  DateTime get endDateOnly => DateTime(endAt.year, endAt.month, endAt.day);

  bool get isMultiDay => endDateOnly.isAfter(startDateOnly);

  int get spanDays => endDateOnly.difference(startDateOnly).inDays + 1;

  CalendarEvent copyWith({
    String? calendarId,
    String? categoryId,
    String? title,
    bool? isAllDay,
    DateTime? startAt,
    DateTime? endAt,
    String? timezone,
    String? rrule,
    bool? isLunar,
    String? lunarLabel,
    String? locationName,
    String? description,
    String? conferenceUrl,
    List<String>? attendees,
    List<int>? reminderMinutes,
    List<String>? attachments,
    String? visibility,
    String? transparency,
    bool? showDday,
    bool? isMustKeep,
    String? stickerId,
    bool clearSticker = false,
    int? emphasisColorValue,
    bool clearEmphasisColor = false,
    AnniversaryKind? anniversaryKind,
    bool clearAnniversaryKind = false,
    DateTime? anniversaryOriginDate,
    bool clearAnniversaryOriginDate = false,
    List<GiftHistoryEntry>? giftHistory,
    bool? isCancelled,
    String? googleEventId,
    int? updatedAtMs,
    bool? isDeleted,
  }) {
    return CalendarEvent(
      id: id,
      calendarId: calendarId ?? this.calendarId,
      categoryId: categoryId ?? this.categoryId,
      title: title ?? this.title,
      isAllDay: isAllDay ?? this.isAllDay,
      startAt: startAt ?? this.startAt,
      endAt: endAt ?? this.endAt,
      timezone: timezone ?? this.timezone,
      rrule: rrule ?? this.rrule,
      isLunar: isLunar ?? this.isLunar,
      lunarLabel: lunarLabel ?? this.lunarLabel,
      locationName: locationName ?? this.locationName,
      description: description ?? this.description,
      conferenceUrl: conferenceUrl ?? this.conferenceUrl,
      attendees: attendees ?? this.attendees,
      reminderMinutes: reminderMinutes ?? this.reminderMinutes,
      attachments: attachments ?? this.attachments,
      visibility: visibility ?? this.visibility,
      transparency: transparency ?? this.transparency,
      showDday: showDday ?? this.showDday,
      isMustKeep: isMustKeep ?? this.isMustKeep,
      stickerId: clearSticker ? null : (stickerId ?? this.stickerId),
      emphasisColorValue: clearEmphasisColor ? null : (emphasisColorValue ?? this.emphasisColorValue),
      anniversaryKind: clearAnniversaryKind ? null : (anniversaryKind ?? this.anniversaryKind),
      anniversaryOriginDate: clearAnniversaryOriginDate
          ? null
          : (anniversaryOriginDate ?? this.anniversaryOriginDate),
      giftHistory: giftHistory ?? this.giftHistory,
      isCancelled: isCancelled ?? this.isCancelled,
      googleEventId: googleEventId ?? this.googleEventId,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'calendarId': calendarId,
        'categoryId': categoryId,
        'title': title,
        'isAllDay': isAllDay,
        'startAt': startAt.toIso8601String(),
        'endAt': endAt.toIso8601String(),
        'timezone': timezone,
        'rrule': rrule,
        'isLunar': isLunar,
        'lunarLabel': lunarLabel,
        'locationName': locationName,
        'description': description,
        'conferenceUrl': conferenceUrl,
        'attendees': attendees,
        'reminderMinutes': reminderMinutes,
        'attachments': attachments,
        'visibility': visibility,
        'transparency': transparency,
        'showDday': showDday,
        'isMustKeep': isMustKeep,
        'stickerId': stickerId,
        'emphasisColorValue': emphasisColorValue,
        'anniversaryKind': anniversaryKind?.name,
        'anniversaryOriginDate': anniversaryOriginDate?.toIso8601String(),
        'giftHistory': giftHistory.map((g) => g.toJson()).toList(),
        'isCancelled': isCancelled,
        'googleEventId': googleEventId,
        'updatedAtMs': updatedAtMs,
        'isDeleted': isDeleted,
      };

  factory CalendarEvent.fromJson(Map<String, dynamic> json) => CalendarEvent(
        id: json['id'] as String,
        calendarId: json['calendarId'] as String,
        categoryId: json['categoryId'] as String,
        title: json['title'] as String,
        isAllDay: json['isAllDay'] as bool? ?? false,
        startAt: DateTime.tryParse(json['startAt']?.toString() ?? '') ?? DateTime.now(),
        endAt: DateTime.tryParse(json['endAt']?.toString() ?? '') ?? DateTime.now().add(const Duration(hours: 1)),
        timezone: json['timezone'] as String? ?? 'Asia/Seoul',
        rrule: json['rrule'] as String?,
        isLunar: json['isLunar'] as bool? ?? false,
        lunarLabel: json['lunarLabel'] as String?,
        locationName: json['locationName'] as String?,
        description: json['description'] as String?,
        conferenceUrl: json['conferenceUrl'] as String?,
        attendees: (json['attendees'] as List?)?.cast<String>() ?? const [],
        reminderMinutes: (json['reminderMinutes'] as List?)?.cast<int>() ?? const [30],
        attachments: (json['attachments'] as List?)?.cast<String>() ?? const [],
        visibility: json['visibility'] as String? ?? 'default',
        transparency: json['transparency'] as String? ?? 'opaque',
        showDday: json['showDday'] as bool? ?? false,
        isMustKeep: json['isMustKeep'] as bool? ?? false,
        stickerId: json['stickerId'] as String?,
        emphasisColorValue: json['emphasisColorValue'] as int?,
        anniversaryKind: AnniversaryKind.tryParse(json['anniversaryKind']?.toString()),
        anniversaryOriginDate: json['anniversaryOriginDate'] != null
            ? DateTime.tryParse(json['anniversaryOriginDate'].toString())
            : null,
        giftHistory: ((json['giftHistory'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GiftHistoryEntry.fromJson)
            .toList(),
        isCancelled: json['isCancelled'] as bool? ?? false,
        googleEventId: json['googleEventId'] as String?,
        updatedAtMs: json['updatedAtMs'] as int? ?? 0,
        isDeleted: json['isDeleted'] as bool? ?? false,
      );
}

/// 마감일(Due Date) + 미리 알림 + 필수 강조/스티커 지원 기본 To-Do 모델
/// 포스트잇 메모 색지 6종 (null = 기본 화이트)
const List<int?> kTodoNotePaperColors = [
  null,
  0xFFFEF9C3, // 노랑
  0xFFDCFCE7, // 민트
  0xFFE0F2FE, // 스카이
  0xFFF1ECE6, // 라벤더
  0xFFFFEDD5, // 피치
];

class TodoItem {
  final String id;
  final String calendarId;
  final String categoryId;
  final String title;
  final String? memo;
  final DateTime dueDate;
  final String? dueTime; // e.g. "17:00"
  final bool autoRollover;
  /// 반복 할 일 주기 ('DAILY' | 'WEEKLY' | 'MONTHLY' | null)
  final String? repeatRule;
  /// 고정 지출·구독 리마인더용 예정 금액 (원 단위, 선택)
  final int? amountWon;
  final List<String> reminders; // e.g. ["하루 전 09:00", "1시간 전"]
  final bool isMustKeep;
  final String? stickerId;
  final int? emphasisColorValue;
  /// true면 마감일 없는 자유 메모 (달력 셀 미표시, 포스트잇 보드 및 Google Tasks 표시)
  final bool isFreeMemo;
  /// true면 리스트·메모 보드 최상단 📌 고정
  final bool isPinned;
  /// 포스트잇 색지 컬러 (kTodoNotePaperColors)
  final int? noteColorValue;
  /// Google Tasks API v1 (@default 목록) 매핑 ID
  final String? googleTaskId;
  final bool isCompleted;
  final int? completedAtMs;
  final int updatedAtMs;
  final bool isDeleted;

  const TodoItem({
    required this.id,
    required this.calendarId,
    required this.categoryId,
    required this.title,
    this.memo,
    required this.dueDate,
    this.dueTime,
    this.autoRollover = true,
    this.repeatRule,
    this.amountWon,
    this.reminders = const ['당일 09:00'],
    this.isMustKeep = false,
    this.stickerId,
    this.emphasisColorValue,
    this.isFreeMemo = false,
    this.isPinned = false,
    this.noteColorValue,
    this.googleTaskId,
    this.isCompleted = false,
    this.completedAtMs,
    required this.updatedAtMs,
    this.isDeleted = false,
  });

  DateTime get dueDateOnly => DateTime(dueDate.year, dueDate.month, dueDate.day);

  TodoItem copyWith({
    String? calendarId,
    String? categoryId,
    String? title,
    String? memo,
    DateTime? dueDate,
    String? dueTime,
    bool? autoRollover,
    String? repeatRule,
    bool clearRepeatRule = false,
    int? amountWon,
    bool clearAmountWon = false,
    List<String>? reminders,
    bool? isMustKeep,
    String? stickerId,
    bool clearSticker = false,
    int? emphasisColorValue,
    bool clearEmphasisColor = false,
    bool? isFreeMemo,
    bool? isPinned,
    int? noteColorValue,
    bool clearNoteColor = false,
    String? googleTaskId,
    bool? isCompleted,
    int? completedAtMs,
    bool clearCompletedAt = false,
    int? updatedAtMs,
    bool? isDeleted,
  }) {
    return TodoItem(
      id: id,
      calendarId: calendarId ?? this.calendarId,
      categoryId: categoryId ?? this.categoryId,
      title: title ?? this.title,
      memo: memo ?? this.memo,
      dueDate: dueDate ?? this.dueDate,
      dueTime: dueTime ?? this.dueTime,
      autoRollover: autoRollover ?? this.autoRollover,
      repeatRule: clearRepeatRule ? null : (repeatRule ?? this.repeatRule),
      amountWon: clearAmountWon ? null : (amountWon ?? this.amountWon),
      reminders: reminders ?? this.reminders,
      isMustKeep: isMustKeep ?? this.isMustKeep,
      stickerId: clearSticker ? null : (stickerId ?? this.stickerId),
      emphasisColorValue: clearEmphasisColor ? null : (emphasisColorValue ?? this.emphasisColorValue),
      isFreeMemo: isFreeMemo ?? this.isFreeMemo,
      isPinned: isPinned ?? this.isPinned,
      noteColorValue: clearNoteColor ? null : (noteColorValue ?? this.noteColorValue),
      googleTaskId: googleTaskId ?? this.googleTaskId,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAtMs: clearCompletedAt ? null : (completedAtMs ?? this.completedAtMs),
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'calendarId': calendarId,
        'categoryId': categoryId,
        'title': title,
        'memo': memo,
        'dueDate': dueDate.toIso8601String(),
        'dueTime': dueTime,
        'autoRollover': autoRollover,
        'repeatRule': repeatRule,
        if (amountWon != null) 'amountWon': amountWon,
        'reminders': reminders,
        'isMustKeep': isMustKeep,
        'stickerId': stickerId,
        'emphasisColorValue': emphasisColorValue,
        'isFreeMemo': isFreeMemo,
        'isPinned': isPinned,
        'noteColorValue': ?noteColorValue,
        'googleTaskId': ?googleTaskId,
        'isCompleted': isCompleted,
        'completedAtMs': completedAtMs,
        'updatedAtMs': updatedAtMs,
        'isDeleted': isDeleted,
      };

  factory TodoItem.fromJson(Map<String, dynamic> json) => TodoItem(
        id: json['id'] as String,
        calendarId: json['calendarId'] as String,
        categoryId: json['categoryId'] as String,
        title: json['title'] as String,
        memo: json['memo'] as String?,
        dueDate: DateTime.tryParse(json['dueDate']?.toString() ?? '') ?? DateTime.now(),
        dueTime: json['dueTime'] as String?,
        autoRollover: json['autoRollover'] as bool? ?? true,
        repeatRule: json['repeatRule'] as String?,
        amountWon: (json['amountWon'] as num?)?.toInt(),
        reminders: (json['reminders'] as List?)?.cast<String>() ?? const ['당일 09:00'],
        isMustKeep: json['isMustKeep'] as bool? ?? false,
        stickerId: json['stickerId'] as String?,
        emphasisColorValue: json['emphasisColorValue'] as int?,
        isFreeMemo: json['isFreeMemo'] as bool? ?? false,
        isPinned: json['isPinned'] as bool? ?? false,
        noteColorValue: (json['noteColorValue'] as num?)?.toInt(),
        googleTaskId: json['googleTaskId'] as String?,
        isCompleted: json['isCompleted'] as bool? ?? false,
        completedAtMs: json['completedAtMs'] as int?,
        updatedAtMs: json['updatedAtMs'] as int? ?? 0,
        isDeleted: json['isDeleted'] as bool? ?? false,
      );
}

/// 자주 쓰는 일정 도장(템플릿)
class EventTemplate {
  final String id;
  final String name;
  final bool isTodo;
  final String categoryId;
  final int defaultDurationMinutes;
  final int startHour;
  final String? locationName;

  const EventTemplate({
    required this.id,
    required this.name,
    this.isTodo = false,
    required this.categoryId,
    this.defaultDurationMinutes = 60,
    this.startHour = 19,
    this.locationName,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isTodo': isTodo,
        'categoryId': categoryId,
        'defaultDurationMinutes': defaultDurationMinutes,
        'startHour': startHour,
        'locationName': locationName,
      };

  factory EventTemplate.fromJson(Map<String, dynamic> json) => EventTemplate(
        id: json['id'] as String,
        name: json['name'] as String,
        isTodo: json['isTodo'] as bool? ?? false,
        categoryId: json['categoryId'] as String,
        defaultDurationMinutes: json['defaultDurationMinutes'] as int? ?? 60,
        startHour: json['startHour'] as int? ?? 19,
        locationName: json['locationName'] as String?,
      );
}

/// 다회차 · 복수 수신자 예약 공유 레코드
class ScheduledShareRecipient {
  final String name;
  final String channel; // kakao | sms | line | os
  final String? phone;
  final bool sent;

  const ScheduledShareRecipient({
    required this.name,
    required this.channel,
    this.phone,
    this.sent = false,
  });

  ScheduledShareRecipient copyWith({bool? sent}) => ScheduledShareRecipient(
        name: name,
        channel: channel,
        phone: phone,
        sent: sent ?? this.sent,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'channel': channel,
        'phone': phone,
        'sent': sent,
      };

  factory ScheduledShareRecipient.fromJson(Map<String, dynamic> json) =>
      ScheduledShareRecipient(
        name: json['name'] as String,
        channel: json['channel'] as String,
        phone: json['phone'] as String?,
        sent: json['sent'] as bool? ?? false,
      );
}

class ScheduledShare {
  final String id;
  final String eventId;
  final String label;
  final DateTime triggerAt;
  final String customMessage;
  final List<ScheduledShareRecipient> recipients;
  final int updatedAtMs;

  const ScheduledShare({
    required this.id,
    required this.eventId,
    required this.label,
    required this.triggerAt,
    required this.customMessage,
    required this.recipients,
    required this.updatedAtMs,
  });

  bool get allSent => recipients.isNotEmpty && recipients.every((r) => r.sent);

  ScheduledShare copyWith({
    List<ScheduledShareRecipient>? recipients,
    int? updatedAtMs,
  }) =>
      ScheduledShare(
        id: id,
        eventId: eventId,
        label: label,
        triggerAt: triggerAt,
        customMessage: customMessage,
        recipients: recipients ?? this.recipients,
        updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'eventId': eventId,
        'label': label,
        'triggerAt': triggerAt.toIso8601String(),
        'customMessage': customMessage,
        'recipients': recipients.map((r) => r.toJson()).toList(),
        'updatedAtMs': updatedAtMs,
      };

  factory ScheduledShare.fromJson(Map<String, dynamic> json) => ScheduledShare(
        id: json['id'] as String,
        eventId: json['eventId'] as String,
        label: json['label'] as String,
        triggerAt: DateTime.tryParse(json['triggerAt']?.toString() ?? '') ?? DateTime.now(),
        customMessage: json['customMessage'] as String,
        recipients: ((json['recipients'] as List?) ?? [])
            .map((e) => ScheduledShareRecipient.fromJson(e as Map<String, dynamic>))
            .toList(),
        updatedAtMs: json['updatedAtMs'] as int? ?? 0,
      );
}

/// 30일 로컬 스냅샷 기반 Undo(실행 취소) 기록
class UndoRecord {
  final String id;
  final String summary;
  final String snapshotJson;
  final int createdAtMs;

  const UndoRecord({
    required this.id,
    required this.summary,
    required this.snapshotJson,
    required this.createdAtMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'summary': summary,
        'snapshotJson': snapshotJson,
        'createdAtMs': createdAtMs,
      };

  factory UndoRecord.fromJson(Map<String, dynamic> json) => UndoRecord(
        id: json['id'] as String,
        summary: json['summary'] as String,
        snapshotJson: json['snapshotJson'] as String,
        createdAtMs: json['createdAtMs'] as int? ?? 0,
      );

  static String encodeStateSnapshot({
    required List<CalendarEvent> events,
    required List<TodoItem> todos,
  }) {
    return jsonEncode({
      'events': events.map((e) => e.toJson()).toList(),
      'todos': todos.map((t) => t.toJson()).toList(),
    });
  }
}
