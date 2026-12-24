import 'dart:convert';
import 'dart:io';

class AiExtractedSchedule {
  final bool isTodo;
  final String title;
  final bool isAllDay;
  final DateTime startDate;
  final DateTime endDate;
  final int startHour;
  final int startMinute;
  final int endHour;
  final int endMinute;
  final String categoryId;
  final String? location;
  final String? dueTime;
  final bool hasExplicitDate;
  final bool suggestedDday;
  final String? extractedMemo;

  const AiExtractedSchedule({
    required this.isTodo,
    required this.title,
    required this.isAllDay,
    required this.startDate,
    required this.endDate,
    required this.startHour,
    required this.startMinute,
    required this.endHour,
    required this.endMinute,
    required this.categoryId,
    this.location,
    this.dueTime,
    this.hasExplicitDate = true,
    this.suggestedDday = false,
    this.extractedMemo,
  });
}

/// 온디바이스 한국어 자연어 추출 + Gemini Flash API 하이브리드 파서
class AiExtractorService {
  static Future<AiExtractedSchedule> extract({
    required String rawText,
    required DateTime referenceDate,
    String? geminiApiKey,
  }) async {
    if (geminiApiKey != null && geminiApiKey.trim().isNotEmpty) {
      final remote = await _callGeminiFlash(rawText, referenceDate, geminiApiKey.trim());
      if (remote != null) return remote;
    }
    return parseOnDeviceKoreanNlp(rawText, referenceDate);
  }

  /// API 키나 네트워크 없이도 즉시 동작하는 정밀 한국어 날짜·시간·기간·장소·할일 파서
  static AiExtractedSchedule parseOnDeviceKoreanNlp(String text, DateTime ref) {
    final cleaned = text.trim();
    final isTodo = RegExp(r'(까지|마감|제출|입금|납부|이체|발행|완료하기|체크|할\s*일)').hasMatch(cleaned);

    DateTime startDate = DateTime(ref.year, ref.month, ref.day);
    DateTime endDate = startDate;
    bool isAllDay = false;
    bool hasExplicitDate = false;

    // 1) 상대 날짜 인식 (오늘, 내일, 모레, 다음 주 요일, 이번 주 요일)
    if (cleaned.contains('모레')) {
      startDate = startDate.add(const Duration(days: 2));
      endDate = startDate;
      hasExplicitDate = true;
    } else if (cleaned.contains('내일')) {
      startDate = startDate.add(const Duration(days: 1));
      endDate = startDate;
      hasExplicitDate = true;
    } else if (cleaned.contains('오늘')) {
      hasExplicitDate = true;
    }

    const weekdayMap = {'월': 1, '화': 2, '수': 3, '목': 4, '금': 5, '토': 6, '일': 7};
    final nextWeekMatch = RegExp(r'(다음\s*주|담주)\s*([월화수목금토일])').firstMatch(cleaned);
    final thisWeekMatch = RegExp(r'(이번\s*주)?\s*([월화수목금토일])(요일|욜)').firstMatch(cleaned);

    if (nextWeekMatch != null) {
      final targetWd = weekdayMap[nextWeekMatch.group(2)!] ?? 1;
      final daysUntilNextMonday = (8 - startDate.weekday) % 7;
      final nextMonday = startDate.add(Duration(days: daysUntilNextMonday == 0 ? 7 : daysUntilNextMonday));
      startDate = nextMonday.add(Duration(days: targetWd - 1));
      endDate = startDate;
      hasExplicitDate = true;
    } else if (thisWeekMatch != null) {
      final targetWd = weekdayMap[thisWeekMatch.group(2)!] ?? startDate.weekday;
      int diff = targetWd - startDate.weekday;
      if (diff < 0) diff += 7;
      startDate = startDate.add(Duration(days: diff));
      endDate = startDate;
      hasExplicitDate = true;
    }

    // 2) 명시적 연/월/일 및 며칠간 기간(요일 괄호 포함: 2026년 12월 9일(수) ~ 12월 15일(화), 12/2~12/5)
    final rangeMatch = RegExp(
      r'(?:(\d{4})\s*[년./-]\s*)?(\d{1,2})\s*[월/.\-]\s*(\d{1,2})\s*일?(?:\s*\([월화수목금토일]\))?\s*[~\-부터]\s*(?:(\d{4})\s*[년./-]\s*)?(?:(\d{1,2})\s*[월/.\-]\s*)?(\d{1,2})\s*일?(?:\s*\([월화수목금토일]\))?',
    ).firstMatch(cleaned);

    // 가정통신문 하단 발행일(예: "2026년 12월 4일\nOO학교장") 오인 방지를 위해 본문에서 단일 날짜 탐색
    final bodyWithoutFooterDate = cleaned.replaceAll(
      RegExp(r'\d{4}\s*년\s*\d{1,2}\s*월\s*\d{1,2}\s*일\s*\n[^\n]{0,20}(학교장|원장|교장|안내)'),
      '',
    );
    final singleDateMatch = RegExp(
      r'(?:(\d{4})\s*[년./-]\s*)?(\d{1,2})\s*[월/]\s*(\d{1,2})\s*일?',
    ).firstMatch(bodyWithoutFooterDate);

    if (rangeMatch != null) {
      final y1 = int.tryParse(rangeMatch.group(1) ?? '') ?? ref.year;
      final m1 = int.tryParse(rangeMatch.group(2)!) ?? ref.month;
      final d1 = int.tryParse(rangeMatch.group(3)!) ?? ref.day;
      final y2 = int.tryParse(rangeMatch.group(4) ?? '') ?? y1;
      final m2 = int.tryParse(rangeMatch.group(5) ?? '') ?? m1;
      final d2 = int.tryParse(rangeMatch.group(6)!) ?? d1;
      startDate = DateTime(y1, m1.clamp(1, 12), d1.clamp(1, 31));
      endDate = DateTime(y2, m2.clamp(1, 12), d2.clamp(1, 31));
      if (endDate.isBefore(startDate)) endDate = startDate;
      if (endDate.isAfter(startDate)) isAllDay = true;
      hasExplicitDate = true;
    } else if (singleDateMatch != null) {
      final y1 = int.tryParse(singleDateMatch.group(1) ?? '') ?? ref.year;
      final m1 = int.tryParse(singleDateMatch.group(2)!) ?? ref.month;
      final d1 = int.tryParse(singleDateMatch.group(3)!) ?? ref.day;
      startDate = DateTime(y1, m1.clamp(1, 12), d1.clamp(1, 31));
      endDate = startDate;
      hasExplicitDate = true;
    }

    // "N박 M일" 기간 인식
    final nightsMatch = RegExp(r'(\d+)\s*박\s*(\d+)\s*일').firstMatch(cleaned);
    if (nightsMatch != null) {
      final nights = int.tryParse(nightsMatch.group(1)!) ?? 1;
      endDate = startDate.add(Duration(days: nights));
      isAllDay = true;
      hasExplicitDate = true;
    }

    // 3) 시간 인식: 예) 오후 2시 30분, 저녁 7시, 14:30
    int startHour = 14;
    int startMinute = 0;
    final korTimeMatch = RegExp(r'(오전|아침|오후|저녁|밤)?\s*(\d{1,2})\s*시(?:\s*(\d{1,2})\s*분|\s*(반))?').firstMatch(cleaned);
    final colonTimeMatch = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(cleaned);

    if (korTimeMatch != null) {
      final ampm = korTimeMatch.group(1) ?? '';
      int h = int.tryParse(korTimeMatch.group(2)!) ?? 14;
      final m = korTimeMatch.group(4) == '반'
          ? 30
          : (int.tryParse(korTimeMatch.group(3) ?? '0') ?? 0);
      if ((ampm == '오후' || ampm == '저녁' || ampm == '밤') && h < 12) {
        h += 12;
      } else if (ampm.isEmpty && h >= 1 && h <= 7) {
        h += 12;
      }
      startHour = h.clamp(0, 23);
      startMinute = m.clamp(0, 59);
    } else if (colonTimeMatch != null) {
      startHour = (int.tryParse(colonTimeMatch.group(1)!) ?? 14).clamp(0, 23);
      startMinute = (int.tryParse(colonTimeMatch.group(2)!) ?? 0).clamp(0, 59);
    }

    final endHour = (startHour + 1).clamp(0, 23);
    final endMinute = startMinute;

    // 4) 장소(Location) 추출: "~에서", 역/카페/공항/호텔/병원/성수/강남/판교/홍대 등
    String? location;
    final atLocMatch = RegExp(r'([가-힣A-Za-z0-9\s]{2,18})(?:에서|앞에서)').firstMatch(cleaned);
    if (atLocMatch != null) {
      final candidate = atLocMatch.group(1)!.trim();
      final tokens = candidate.split(RegExp(r'\s+'));
      location = tokens.length > 3 ? tokens.sublist(tokens.length - 3).join(' ') : candidate;
    } else if (cleaned.contains('성수')) {
      location = '서울 성동구 성수이로 82';
    } else if (cleaned.contains('강남')) {
      location = '서울 강남구 강남대로 396';
    } else if (cleaned.contains('판교')) {
      location = '경기 성남시 분당구 판교역로 160';
    } else if (cleaned.contains('홍대')) {
      location = '서울 마포구 양화로 160';
    }

    // 5) 카테고리 자동 추천
    String categoryId = 'cat_personal';
    if (RegExp(r'(병원|치과|검진|약국|운동|헬스)').hasMatch(cleaned)) {
      categoryId = 'cat_health';
    } else if (RegExp(r'(입금|세금|카드|월세|이체|결제|관리비|정산)').hasMatch(cleaned)) {
      categoryId = 'cat_finance';
    } else if (RegExp(r'(여행|제주|출장|캠핑|항공|숙소|호텔)').hasMatch(cleaned)) {
      categoryId = 'cat_travel';
    } else if (RegExp(r'(가족|부모님|생신|엄마|아빠|아이|학원)').hasMatch(cleaned)) {
      categoryId = 'cat_family';
    } else if (RegExp(r'(미팅|회의|보고서|시안|업무|출근|워크숍|스프린트)').hasMatch(cleaned)) {
      categoryId = 'cat_work';
    }

    // 6) 깔끔한 제목 정리 (가정통신문 <제목> / ◆제목◆ 우선 인식)
    final bracketTitleMatch = RegExp(r'[<《〈\[◆]\s*([^>\n》〉\]◆]{4,48})\s*[>》〉\]◆]').firstMatch(cleaned);
    String cleanTitle;
    if (bracketTitleMatch != null) {
      cleanTitle = bracketTitleMatch.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim();
    } else {
      cleanTitle = cleaned
          .replaceAll(RegExp(r'(이번\s*주|다음\s*주|담주|오늘|내일|모레)\s*([월화수목금토일](요일|욜))?'), '')
          .replaceAll(RegExp(r'(오전|아침|오후|저녁|밤)?\s*\d{1,2}\s*시(\s*\d{1,2}\s*분|\s*반)?(에)?'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (cleanTitle.isEmpty) cleanTitle = cleaned;
      if (cleanTitle.length > 28) cleanTitle = cleanTitle.substring(0, 28);
    }

    final suggestedDday = RegExp(r'(기말고사|중간고사|수능|모의고사|시험|평가|발표|마감)').hasMatch(cleaned);
    final extractedMemo = cleaned.length > 40 ? cleaned : null;

    return AiExtractedSchedule(
      isTodo: isTodo,
      title: cleanTitle,
      isAllDay: isAllDay,
      startDate: startDate,
      endDate: endDate,
      startHour: startHour,
      startMinute: startMinute,
      endHour: endHour,
      endMinute: endMinute,
      categoryId: categoryId,
      location: location,
      dueTime: isTodo
          ? '${startHour.toString().padLeft(2, '0')}:${startMinute.toString().padLeft(2, '0')}'
          : null,
      hasExplicitDate: hasExplicitDate,
      suggestedDday: suggestedDday,
      extractedMemo: extractedMemo,
    );
  }

  static Future<AiExtractedSchedule?> _callGeminiFlash(
    String text,
    DateTime ref,
    String apiKey,
  ) async {
    final client = HttpClient();
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$apiKey',
      );
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      final prompt = '''
오늘 날짜는 ${ref.toIso8601String().substring(0, 10)}입니다.
다음 메시지에서 일정 또는 할 일 정보를 JSON으로만 추출하세요:
{"isTodo":bool,"title":string,"isAllDay":bool,"startDate":"YYYY-MM-DD","endDate":"YYYY-MM-DD","startHour":int,"startMinute":int,"categoryId":"cat_work|cat_family|cat_travel|cat_finance|cat_health|cat_personal","location":string|null}
메시지: $text
''';
      req.add(utf8.encode(jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': prompt}
            ]
          }
        ],
        'generationConfig': {'responseMimeType': 'application/json'}
      })));
      final resp = await req.close();
      if (resp.statusCode != 200) return null;
      final body = jsonDecode(await resp.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final candidates = (body['candidates'] as List?) ?? [];
      if (candidates.isEmpty) return null;
      final jsonText = candidates.first['content']['parts'][0]['text'] as String;
      final parsed = jsonDecode(jsonText) as Map<String, dynamic>;

      final sDate = DateTime.tryParse(parsed['startDate']?.toString() ?? '') ?? ref;
      final eDate = DateTime.tryParse(parsed['endDate']?.toString() ?? '') ?? sDate;
      final sh = (parsed['startHour'] as num?)?.toInt() ?? 14;
      final sm = (parsed['startMinute'] as num?)?.toInt() ?? 0;

      return AiExtractedSchedule(
        isTodo: parsed['isTodo'] == true,
        title: parsed['title']?.toString() ?? text,
        isAllDay: parsed['isAllDay'] == true,
        startDate: sDate,
        endDate: eDate,
        startHour: sh,
        startMinute: sm,
        endHour: (sh + 1).clamp(0, 23),
        endMinute: sm,
        categoryId: parsed['categoryId']?.toString() ?? 'cat_personal',
        location: parsed['location']?.toString(),
        dueTime: '${sh.toString().padLeft(2, '0')}:${sm.toString().padLeft(2, '0')}',
      );
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}
