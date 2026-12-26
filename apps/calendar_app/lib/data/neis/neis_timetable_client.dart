import 'dart:convert';
import 'dart:io';
import 'package:uuid/uuid.dart';
import '../../domain/models/timetable_models.dart';

class NeisSchoolInfo {
  final String officeCode; // ATPT_OFCDC_SC_CODE
  final String schoolCode; // SD_SCHUL_CODE
  final String schoolName; // SCHUL_NM
  final String schoolKind; // SCHUL_KND_SC_NM (초등학교/중학교/고등학교)
  final String address; // ORG_RDNMA

  const NeisSchoolInfo({
    required this.officeCode,
    required this.schoolCode,
    required this.schoolName,
    required this.schoolKind,
    required this.address,
  });

  SchoolLevel get inferredLevel {
    if (schoolKind.contains('초등')) return SchoolLevel.elementary;
    if (schoolKind.contains('중학')) return SchoolLevel.middle;
    return SchoolLevel.high;
  }

  String get timetableEndpoint {
    if (schoolKind.contains('초등')) return 'elsTimetable';
    if (schoolKind.contains('중학')) return 'misTimetable';
    return 'hisTimetable';
  }
}

/// 대한민국 교육부 나이스(NEIS) 교육정보 개방 포털 실시간 시간표 클라이언트
/// 사용자 개인 무료 API KEY(open.neis.go.kr)로 초·중·고 학교 검색 및 주간 시간표를 직접 조회한다.
class NeisTimetableClient {
  static const _uuid = Uuid();

  static Future<List<NeisSchoolInfo>> searchSchools({
    required String apiKey,
    required String schoolName,
  }) async {
    final cleanedName = schoolName.trim();
    if (cleanedName.isEmpty) return const [];

    final uri = Uri.https('open.neis.go.kr', '/hub/schoolInfo', {
      if (apiKey.trim().isNotEmpty) 'KEY': apiKey.trim(),
      'Type': 'json',
      'pIndex': '1',
      'pSize': '15',
      'SCHUL_NM': cleanedName,
    });

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode != 200) return const [];
      final body = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final list = decoded['schoolInfo'] as List?;
      if (list == null || list.length < 2) return const [];
      final rows = ((list[1] as Map<String, dynamic>)['row'] as List?) ?? const [];
      return rows.whereType<Map<String, dynamic>>().map((r) {
        return NeisSchoolInfo(
          officeCode: r['ATPT_OFCDC_SC_CODE']?.toString() ?? '',
          schoolCode: r['SD_SCHUL_CODE']?.toString() ?? '',
          schoolName: r['SCHUL_NM']?.toString() ?? '',
          schoolKind: r['SCHUL_KND_SC_NM']?.toString() ?? '',
          address: r['ORG_RDNMA']?.toString() ?? '',
        );
      }).where((s) => s.schoolCode.isNotEmpty).toList();
    } catch (_) {
      return const [];
    } finally {
      client.close();
    }
  }

  /// 특정 학교·학년·반의 이번 주(월~금) 시간표를 NEIS에서 조회하여 TimetableEntry 목록으로 변환
  static Future<List<TimetableEntry>> fetchWeeklyTimetable({
    required String apiKey,
    required NeisSchoolInfo school,
    required int grade,
    required int classNum,
    required SchoolTimetable baseTimetable,
    DateTime? referenceDate,
  }) async {
    final ref = referenceDate ?? DateTime.now();
    final monday = DateTime(ref.year, ref.month, ref.day)
        .subtract(Duration(days: ref.weekday - 1));
    final friday = monday.add(const Duration(days: 4));

    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

    final endpoint = school.timetableEndpoint;
    final uri = Uri.https('open.neis.go.kr', '/hub/$endpoint', {
      if (apiKey.trim().isNotEmpty) 'KEY': apiKey.trim(),
      'Type': 'json',
      'pIndex': '1',
      'pSize': '100',
      'ATPT_OFCDC_SC_CODE': school.officeCode,
      'SD_SCHUL_CODE': school.schoolCode,
      'GRADE': '$grade',
      'CLASS_NM': '$classNum',
      'TI_FROM_YMD': fmt(monday),
      'TI_TO_YMD': fmt(friday),
    });

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode != 200) return const [];
      final body = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final list = decoded[endpoint] as List?;
      if (list == null || list.length < 2) return const [];
      final rows = ((list[1] as Map<String, dynamic>)['row'] as List?) ?? const [];

      final slots = baseTimetable.computePeriodSlots();
      const palette = [
        0xFF2F6F55,
        0xFF3B6B8C,
        0xFF059669,
        0xFFD97706,
        0xFF7D6B5D,
        0xFFE11D48,
      ];
      final subjectColors = <String, int>{};
      final entries = <TimetableEntry>[];

      for (final r in rows.whereType<Map<String, dynamic>>()) {
        final ymd = r['ALL_TI_YMD']?.toString() ?? '';
        final perio = int.tryParse(r['PERIO']?.toString() ?? '') ?? 0;
        final subject = (r['ITRT_CNTNT']?.toString() ?? '').replaceAll('-', '').trim();
        if (!RegExp(r'^\d{8}$').hasMatch(ymd) || perio < 1 || subject.isEmpty) continue;

        final dt = DateTime(
          int.parse(ymd.substring(0, 4)),
          int.parse(ymd.substring(4, 6)),
          int.parse(ymd.substring(6, 8)),
        );
        if (dt.weekday < 1 || dt.weekday > 5) continue;

        final slot = perio <= slots.length
            ? slots[perio - 1]
            : PeriodTimeSlot(
                periodNumber: perio,
                startMinutes: baseTimetable.firstPeriodStartMinutes + (perio - 1) * 55,
                endMinutes: baseTimetable.firstPeriodStartMinutes + (perio - 1) * 55 + baseTimetable.schoolLevel.periodMinutes,
              );

        final color = subjectColors.putIfAbsent(
          subject,
          () => palette[subjectColors.length % palette.length],
        );

        entries.add(
          TimetableEntry(
            id: 'neis_${_uuid.v4()}',
            weekday: dt.weekday,
            startMinutes: slot.startMinutes,
            endMinutes: slot.endMinutes,
            periodNumber: perio,
            subject: subject,
            kind: TimetableEntryKind.regularClass,
            colorValue: color,
          ),
        );
      }
      return entries;
    } catch (_) {
      return const [];
    } finally {
      client.close();
    }
  }
}
