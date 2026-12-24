/// 순수 도메인: 클립보드 텍스트에 일정·공지 패턴이 있는지 1ms 이내 사전 판별 + 중복 해시 차단
class ClipboardScheduleDetector {
  static final RegExp _relativeDateRe = RegExp(
    r'(오늘|내일|모레|이번\s*주|다음\s*주|담주|[월화수목금토일]요일)',
  );
  static final RegExp _explicitDateRe = RegExp(
    r'(\d{4}\s*[년./-]\s*\d{1,2}\s*[월./-]\s*\d{1,2})|(\d{1,2}\s*월\s*\d{1,2}\s*일)|(\d{1,2}\s*/\s*\d{1,2})',
  );
  static final RegExp _timeRe = RegExp(
    r'((오전|아침|오후|저녁|밤)\s*\d{1,2}\s*시)|(\b\d{1,2}\s*시(\s*\d{1,2}\s*분|\s*반)?)|(\b([01]?\d|2[0-3]):[0-5]\d\b)',
  );
  static final RegExp _noticeKeywordRe = RegExp(
    r'(가정통신문|기말고사|중간고사|수행평가|안내|마감|제출|약속|회식|모임|예약|등교|준비물)',
  );
  static final RegExp _pureUrlRe = RegExp(r'^https?://\S+$');

  /// 일정·할 일·학교 공지로 추출할 가치가 있는 텍스트인지 판별
  static bool looksLikeSchedule(String? raw) {
    if (raw == null) return false;
    final trimmed = raw.trim();
    if (trimmed.length < 4 || trimmed.length > 2000) return false;
    if (_pureUrlRe.hasMatch(trimmed)) return false;

    final hasDate = _relativeDateRe.hasMatch(trimmed) || _explicitDateRe.hasMatch(trimmed);
    final hasTime = _timeRe.hasMatch(trimmed);
    final hasNotice = _noticeKeywordRe.hasMatch(trimmed);

    if (hasDate) return true;
    if (hasTime && trimmed.length >= 6) return true;
    if (hasNotice && (hasTime || trimmed.contains('~') || trimmed.contains('기간'))) {
      return true;
    }
    return false;
  }

  /// 동일 클립보드 내용 중복 배너 방지용 정규화 지문
  static String contentFingerprint(String raw) {
    final normalized = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    return '${normalized.length}:${normalized.hashCode}';
  }

  /// 배너 표시용 짧은 1줄 요약
  static String previewSnippet(String raw, {int maxChars = 42}) {
    final oneLine = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (oneLine.length <= maxChars) return oneLine;
    return '${oneLine.substring(0, maxChars)}…';
  }
}
