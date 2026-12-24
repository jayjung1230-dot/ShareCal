import 'package:intl/intl.dart';
import '../models/calendar_models.dart';
import 'spanning_layout.dart';

/// 도메인 계층이 플랫폼 브릿지에 직접 의존하지 않도록 분리한 알림 실행 게이트웨이 인터페이스
abstract class ReminderNotificationGateway {
  Future<bool> schedule({
    required String id,
    required String title,
    required String body,
    required double delaySeconds,
  });

  Future<bool> cancelByPrefix(String prefix);
}

class ScheduledNotificationSpec {
  final String id;
  final String title;
  final String body;
  final DateTime triggerAt;
  final double delaySeconds;

  const ScheduledNotificationSpec({
    required this.id,
    required this.title,
    required this.body,
    required this.triggerAt,
    required this.delaySeconds,
  });
}

/// 일정(CalendarEvent) 및 할 일(TodoItem)의 실제 시각 기반 미리 알림 계산 & 취소 연동 스케줄러
class ReminderScheduler {
  /// 앱 초기화 시 플랫폼 계층에서 주입하는 알림 실행 게이트웨이
  static ReminderNotificationGateway? gateway;

  static const List<int> timedEventPresets = [0, 10, 30, 60, 1440];
  static const List<int> allDayEventPresets = [0, 1440, 4320];
  static const List<String> todoPresets = [
    '3일 전 09:00',
    '하루 전 09:00',
    '당일 09:00',
    '1시간 전',
    '30분 전',
    '정각',
  ];

  static String formatEventReminderLabel(int minutes, {required bool isAllDay}) {
    if (isAllDay) {
      if (minutes == 0) return '당일 09:00';
      if (minutes == 1440) return '하루 전 09:00';
      if (minutes == 4320) return '3일 전 09:00';
      if (minutes % 1440 == 0) return '${minutes ~/ 1440}일 전 09:00';
      return '$minutes분 전';
    }
    if (minutes == 0) return '정시';
    if (minutes == 10) return '10분 전';
    if (minutes == 30) return '30분 전';
    if (minutes == 60) return '1시간 전';
    if (minutes == 1440) return '하루 전';
    if (minutes % 1440 == 0) return '${minutes ~/ 1440}일 전';
    if (minutes % 60 == 0) return '${minutes ~/ 60}시간 전';
    return '$minutes분 전';
  }

  /// 할 일(To-Do) 알림 라벨을 마감일·마감시간 기준 실제 발송 시각으로 변환
  static DateTime? parseTodoReminderTrigger({
    required DateTime dueDate,
    String? dueTime,
    required String label,
  }) {
    final day = DateTime(dueDate.year, dueDate.month, dueDate.day);
    int dueHour = 18;
    int dueMinute = 0;
    if (dueTime != null && dueTime.contains(':')) {
      final parts = dueTime.split(':');
      dueHour = int.tryParse(parts[0]) ?? 18;
      dueMinute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    }
    final dueMoment = DateTime(day.year, day.month, day.day, dueHour, dueMinute);

    switch (label.trim()) {
      case '3일 전 09:00':
        return DateTime(day.year, day.month, day.day - 3, 9, 0);
      case '하루 전 09:00':
        return DateTime(day.year, day.month, day.day - 1, 9, 0);
      case '당일 09:00':
        return DateTime(day.year, day.month, day.day, 9, 0);
      case '1시간 전':
        return dueMoment.subtract(const Duration(hours: 1));
      case '30분 전':
        return dueMoment.subtract(const Duration(minutes: 30));
      case '10분 전':
        return dueMoment.subtract(const Duration(minutes: 10));
      case '정각':
        return dueMoment;
      default:
        return null;
    }
  }

  /// 일정(반복 일정 포함)의 다음 예정 회차에 대한 미래 미리 알림 목록 산출
  static List<ScheduledNotificationSpec> computeEventNotifications(
    CalendarEvent event, {
    required DateTime now,
  }) {
    if (event.isDeleted || event.isCancelled || event.reminderMinutes.isEmpty) return const [];

    // 반복 일정인 경우 향후 370일 내 전개된 회차 중 미래 알림이 존재하는 가장 가까운 회차 선택
    final candidates = (event.rrule != null && event.rrule!.isNotEmpty) || event.isLunar
        ? CalendarLayoutEngine.expandRecurringEventsForRange(
            events: [event],
            rangeStart: now.subtract(const Duration(days: 1)),
            rangeEnd: now.add(const Duration(days: 370)),
          )
        : <CalendarEvent>[event];

    candidates.sort((a, b) => a.startAt.compareTo(b.startAt));

    final uniqueMinutes = event.reminderMinutes.toSet().toList()..sort();
    final specs = <ScheduledNotificationSpec>[];

    for (final occ in candidates) {
      final anchor = occ.isAllDay
          ? DateTime(occ.startAt.year, occ.startAt.month, occ.startAt.day, 9, 0)
          : occ.startAt;

      final occSpecs = <ScheduledNotificationSpec>[];
      for (final min in uniqueMinutes) {
        final triggerAt = anchor.subtract(Duration(minutes: min));
        if (!triggerAt.isAfter(now)) continue;
        final delaySec = (triggerAt.difference(now).inMilliseconds / 1000.0).clamp(1.0, 31536000.0);
        final timeText = occ.isAllDay
            ? '${DateFormat('M월 d일').format(occ.startAt)} (종일)'
            : DateFormat('M월 d일 HH:mm').format(occ.startAt);
        final locText = (occ.locationName != null && occ.locationName!.trim().isNotEmpty)
            ? ' · ${occ.locationName!.trim()}'
            : '';

        occSpecs.add(
          ScheduledNotificationSpec(
            id: 'ev_${event.id}_$min',
            title: '일정 미리 알림 · ${occ.title}',
            body: '${formatEventReminderLabel(min, isAllDay: occ.isAllDay)} ($timeText$locText)',
            triggerAt: triggerAt,
            delaySeconds: delaySec,
          ),
        );
      }

      if (occSpecs.isNotEmpty) {
        specs.addAll(occSpecs);
        break; // 가장 가까운 예정 회차 1세트 예약 (앱 실행/동기화 시 자동 갱신)
      }
    }

    return specs;
  }

  /// 할 일(To-Do)의 마감일·마감시간 기준 미래 미리 알림 목록 산출
  static List<ScheduledNotificationSpec> computeTodoNotifications(
    TodoItem todo, {
    required DateTime now,
  }) {
    if (todo.isDeleted || todo.isCompleted || todo.isFreeMemo || todo.reminders.isEmpty) {
      return const [];
    }

    final specs = <ScheduledNotificationSpec>[];
    final uniqueLabels = todo.reminders.toSet().toList();
    for (int i = 0; i < uniqueLabels.length; i++) {
      final label = uniqueLabels[i];
      final triggerAt = parseTodoReminderTrigger(
        dueDate: todo.dueDate,
        dueTime: todo.dueTime,
        label: label,
      );
      if (triggerAt == null || !triggerAt.isAfter(now)) continue;
      final delaySec = (triggerAt.difference(now).inMilliseconds / 1000.0).clamp(1.0, 31536000.0);
      final dueStr =
          '${DateFormat('M월 d일').format(todo.dueDate)}${todo.dueTime != null ? " ${todo.dueTime}" : ""}';

      specs.add(
        ScheduledNotificationSpec(
          id: 'todo_${todo.id}_$i',
          title: '할 일 미리 알림 · ${todo.title}',
          body: '$label 알림 · 마감: $dueStr',
          triggerAt: triggerAt,
          delaySeconds: delaySec,
        ),
      );
    }
    return specs;
  }

  /// 단일 일정 알림 취소 후 재등록
  static Future<void> syncEventReminders(CalendarEvent event) async {
    final gw = gateway;
    if (gw == null) return;
    await gw.cancelByPrefix('ev_${event.id}_');
    if (event.isDeleted || event.isCancelled) return;
    final specs = computeEventNotifications(event, now: DateTime.now());
    for (final s in specs) {
      await gw.schedule(
        id: s.id,
        title: s.title,
        body: s.body,
        delaySeconds: s.delaySeconds,
      );
    }
  }

  static Future<void> cancelEventReminders(String eventId) async {
    await gateway?.cancelByPrefix('ev_${eventId}_');
  }

  /// 단일 할 일 알림 취소 후 재등록 (완료/삭제 시 기존 예약 알림 즉시 제거)
  static Future<void> syncTodoReminders(TodoItem todo) async {
    final gw = gateway;
    if (gw == null) return;
    await gw.cancelByPrefix('todo_${todo.id}_');
    if (todo.isDeleted || todo.isCompleted || todo.isFreeMemo) return;
    final specs = computeTodoNotifications(todo, now: DateTime.now());
    for (final s in specs) {
      await gw.schedule(
        id: s.id,
        title: s.title,
        body: s.body,
        delaySeconds: s.delaySeconds,
      );
    }
  }

  static Future<void> cancelTodoReminders(String todoId) async {
    await gateway?.cancelByPrefix('todo_${todoId}_');
  }

  /// Undo 복원 또는 클라우드 동기화 직후 전체 알림 큐 정합성 재동기화
  static Future<void> resyncAllReminders({
    required List<CalendarEvent> events,
    required List<TodoItem> todos,
  }) async {
    final gw = gateway;
    if (gw == null) return;
    await gw.cancelByPrefix('ev_');
    await gw.cancelByPrefix('todo_');
    final now = DateTime.now();
    for (final ev in events) {
      if (ev.isDeleted || ev.isCancelled) continue;
      for (final s in computeEventNotifications(ev, now: now)) {
        await gw.schedule(
          id: s.id,
          title: s.title,
          body: s.body,
          delaySeconds: s.delaySeconds,
        );
      }
    }
    for (final td in todos) {
      if (td.isDeleted || td.isCompleted || td.isFreeMemo) continue;
      for (final s in computeTodoNotifications(td, now: now)) {
        await gw.schedule(
          id: s.id,
          title: s.title,
          body: s.body,
          delaySeconds: s.delaySeconds,
        );
      }
    }
  }
}
