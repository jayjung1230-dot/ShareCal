import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../models/calendar_models.dart';
import '../models/project_tracker_models.dart';
import '../models/shopping_models.dart';
import '../models/shift_models.dart';
import '../models/timetable_models.dart';
import '../models/visit_counter_models.dart';

/// RFC 5545 표준 iCalendar(.ics) 내보내기 및 가져오기 엔진
class IcsService {
  static const _uuid = Uuid();

  static String _escapeIcs(String input) {
    return input
        .replaceAll('\\', '\\\\')
        .replaceAll('\n', '\\n')
        .replaceAll(',', '\\,')
        .replaceAll(';', '\\;');
  }

  static String _unescapeIcs(String input) {
    return input
        .replaceAll('\\n', '\n')
        .replaceAll('\\N', '\n')
        .replaceAll('\\,', ',')
        .replaceAll('\\;', ';')
        .replaceAll('\\\\', '\\');
  }

  static String _formatDateOnly(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y$m$day';
  }

  static String _formatDateTimeLocal(DateTime d) {
    final date = _formatDateOnly(d);
    final h = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    final s = d.second.toString().padLeft(2, '0');
    return '${date}T$h$min$s';
  }

  static String exportEventsToIcs(List<CalendarEvent> events) {
    final buf = StringBuffer()
      ..writeln('BEGIN:VCALENDAR')
      ..writeln('VERSION:2.0')
      ..writeln('PRODID:-//ShareCal//Universal Calendar//KO')
      ..writeln('CALSCALE:GREGORIAN');

    for (final ev in events) {
      if (ev.isDeleted) continue;
      buf.writeln('BEGIN:VEVENT');
      buf.writeln('UID:${ev.id}@sharecal.app');
      buf.writeln('SUMMARY:${_escapeIcs(ev.title)}');
      if (ev.isAllDay) {
        buf.writeln('DTSTART;VALUE=DATE:${_formatDateOnly(ev.startDateOnly)}');
        final exclusiveEnd = ev.endDateOnly.add(const Duration(days: 1));
        buf.writeln('DTEND;VALUE=DATE:${_formatDateOnly(exclusiveEnd)}');
      } else {
        buf.writeln('DTSTART:${_formatDateTimeLocal(ev.startAt)}');
        buf.writeln('DTEND:${_formatDateTimeLocal(ev.endAt)}');
      }
      if ((ev.locationName ?? '').isNotEmpty) {
        buf.writeln('LOCATION:${_escapeIcs(ev.locationName!)}');
      }
      if ((ev.description ?? '').isNotEmpty) {
        buf.writeln('DESCRIPTION:${_escapeIcs(ev.description!)}');
      }
      if ((ev.rrule ?? '').isNotEmpty) {
        buf.writeln('RRULE:${ev.rrule}');
      }
      buf.writeln('END:VEVENT');
    }

    buf.writeln('END:VCALENDAR');
    return buf.toString();
  }

  static (DateTime?, bool) _parseIcsDate(String raw) {
    final cleaned = raw.trim();
    if (cleaned.length == 8 && RegExp(r'^\d{8}$').hasMatch(cleaned)) {
      final y = int.parse(cleaned.substring(0, 4));
      final m = int.parse(cleaned.substring(4, 6));
      final d = int.parse(cleaned.substring(6, 8));
      return (DateTime(y, m, d), true);
    }
    final match = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)$').firstMatch(cleaned);
    if (match != null) {
      final y = int.parse(match.group(1)!);
      final m = int.parse(match.group(2)!);
      final d = int.parse(match.group(3)!);
      final hh = int.parse(match.group(4)!);
      final mm = int.parse(match.group(5)!);
      final ss = int.parse(match.group(6)!);
      final isUtc = match.group(7) == 'Z';
      final dt = isUtc ? DateTime.utc(y, m, d, hh, mm, ss).toLocal() : DateTime(y, m, d, hh, mm, ss);
      return (dt, false);
    }
    return (null, false);
  }

  static List<CalendarEvent> parseIcsEvents(
    String icsContent, {
    required String calendarId,
    required String categoryId,
  }) {
    // RFC 5545 줄 접기(CRLF + 공백/탭) 해제
    final unfolded = icsContent
        .replaceAll('\r\n ', '')
        .replaceAll('\r\n\t', '')
        .replaceAll('\n ', '')
        .replaceAll('\n\t', '');
    final lines = unfolded.split(RegExp(r'\r?\n'));
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final results = <CalendarEvent>[];

    bool inEvent = false;
    String? summary;
    DateTime? start;
    DateTime? end;
    bool isAllDay = false;
    String? location;
    String? description;
    String? rrule;

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed == 'BEGIN:VEVENT') {
        inEvent = true;
        summary = null;
        start = null;
        end = null;
        isAllDay = false;
        location = null;
        description = null;
        rrule = null;
        continue;
      }
      if (trimmed == 'END:VEVENT') {
        if (inEvent && summary != null && summary.isNotEmpty && start != null) {
          DateTime effectiveEnd;
          if (isAllDay) {
            if (end != null && end.isAfter(start)) {
              effectiveEnd = end.subtract(const Duration(days: 1));
            } else {
              effectiveEnd = start;
            }
          } else {
            effectiveEnd = end ?? start.add(const Duration(hours: 1));
            if (!effectiveEnd.isAfter(start)) {
              effectiveEnd = start.add(const Duration(hours: 1));
            }
          }
          results.add(
            CalendarEvent(
              id: 'ics_${_uuid.v4()}',
              calendarId: calendarId,
              categoryId: categoryId,
              title: summary,
              isAllDay: isAllDay,
              startAt: start,
              endAt: effectiveEnd,
              locationName: location,
              description: description,
              rrule: rrule,
              updatedAtMs: nowMs,
            ),
          );
        }
        inEvent = false;
        continue;
      }
      if (!inEvent) continue;

      final colonIdx = trimmed.indexOf(':');
      if (colonIdx <= 0) continue;
      final propKey = trimmed.substring(0, colonIdx).split(';').first.toUpperCase();
      final value = trimmed.substring(colonIdx + 1);

      switch (propKey) {
        case 'SUMMARY':
          summary = _unescapeIcs(value).trim();
          break;
        case 'DTSTART':
          final parsed = _parseIcsDate(value);
          start = parsed.$1;
          isAllDay = parsed.$2;
          break;
        case 'DTEND':
          final parsed = _parseIcsDate(value);
          end = parsed.$1;
          break;
        case 'LOCATION':
          location = _unescapeIcs(value).trim();
          break;
        case 'DESCRIPTION':
          description = _unescapeIcs(value).trim();
          break;
        case 'RRULE':
          rrule = value.trim();
          break;
      }
    }
    return results;
  }
}

/// ShareCal 전체 데이터 무서버 로컬 JSON 백업/복원 컨테이너
class ShareCalBackupPayload {
  final List<CalendarEvent> events;
  final List<TodoItem> todos;
  final List<CalendarCategory> categories;
  final List<FamilyProfile> profiles;
  final List<SchoolTimetable> timetables;
  final List<TrackerProject> trackerProjects;
  final List<ShoppingGroup> shoppingGroups;
  final List<ShoppingItem> shoppingItems;
  final List<String> shoppingFavorites;
  final List<VisitPlaceCounter> visitCounters;
  final List<ShiftTypePreset> shiftPresets;
  final List<ShiftAssignment> shiftAssignments;
  final ShiftPayConfig? shiftPayConfig;

  const ShareCalBackupPayload({
    required this.events,
    required this.todos,
    required this.categories,
    required this.profiles,
    required this.timetables,
    required this.trackerProjects,
    this.shoppingGroups = const [],
    this.shoppingItems = const [],
    this.shoppingFavorites = const [],
    this.visitCounters = const [],
    this.shiftPresets = const [],
    this.shiftAssignments = const [],
    this.shiftPayConfig,
  });

  String encodePrettyJson() {
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'ShareCal',
      'schemaVersion': 4,
      'exportedAt': DateTime.now().toIso8601String(),
      'events': events.map((e) => e.toJson()).toList(),
      'todos': todos.map((t) => t.toJson()).toList(),
      'categories': categories.map((c) => c.toJson()).toList(),
      'profiles': profiles.map((p) => p.toJson()).toList(),
      'timetables': timetables.map((t) => t.toJson()).toList(),
      'trackerProjects': trackerProjects.map((p) => p.toJson()).toList(),
      'shoppingGroups': shoppingGroups.map((g) => g.toJson()).toList(),
      'shoppingItems': shoppingItems.map((i) => i.toJson()).toList(),
      'shoppingFavorites': shoppingFavorites,
      'visitCounters': visitCounters.map((v) => v.toJson()).toList(),
      'shiftPresets': shiftPresets.map((p) => p.toJson()).toList(),
      'shiftAssignments': shiftAssignments.map((a) => a.toJson()).toList(),
      if (shiftPayConfig != null) 'shiftPayConfig': shiftPayConfig!.toJson(),
    });
  }

  static ShareCalBackupPayload? tryDecodeJson(String rawJson) {
    try {
      final map = jsonDecode(rawJson) as Map<String, dynamic>;
      return ShareCalBackupPayload(
        events: ((map['events'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CalendarEvent.fromJson)
            .toList(),
        todos: ((map['todos'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TodoItem.fromJson)
            .toList(),
        categories: ((map['categories'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CalendarCategory.fromJson)
            .toList(),
        profiles: (((map['profiles'] as List?) ?? (map['timetableProfiles'] as List?)) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(FamilyProfile.fromJson)
            .toList(),
        timetables: ((map['timetables'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SchoolTimetable.fromJson)
            .toList(),
        trackerProjects: ((map['trackerProjects'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TrackerProject.fromJson)
            .toList(),
        shoppingGroups: ((map['shoppingGroups'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ShoppingGroup.fromJson)
            .toList(),
        shoppingItems: ((map['shoppingItems'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ShoppingItem.fromJson)
            .toList(),
        shoppingFavorites: ((map['shoppingFavorites'] as List?) ?? const [])
            .whereType<String>()
            .toList(),
        visitCounters: ((map['visitCounters'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(VisitPlaceCounter.fromJson)
            .toList(),
        shiftPresets: ((map['shiftPresets'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ShiftTypePreset.fromJson)
            .toList(),
        shiftAssignments: ((map['shiftAssignments'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ShiftAssignment.fromJson)
            .toList(),
        shiftPayConfig: map['shiftPayConfig'] is Map<String, dynamic>
            ? ShiftPayConfig.fromJson(map['shiftPayConfig'] as Map<String, dynamic>)
            : null,
      );
    } catch (_) {
      return null;
    }
  }
}
