/// Google Calendar / EventKit 등에서 HTML 형태로 넘어오는 일정 설명(description)을
/// 깔끔한 줄바꿈과 일반 텍스트로 정제하는 유틸리티
class HtmlDescriptionCleaner {
  static String clean(String? raw) {
    if (raw == null) return '';
    if (raw.trim().isEmpty) return '';

    var text = raw;

    // 1) Windows 줄바꿈 통일 및 non-breaking space(\u00A0) 정리
    text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

    // 2) 블록 종료·줄바꿈 HTML 태그를 실제 개행(\n)으로 변환
    text = text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    text = text.replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n');
    text = text.replaceAll(RegExp(r'</div\s*>', caseSensitive: false), '\n');
    text = text.replaceAll(RegExp(r'</h[1-6]\s*>', caseSensitive: false), '\n');
    text = text.replaceAll(RegExp(r'</tr\s*>', caseSensitive: false), '\n');
    text = text.replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ');
    text = text.replaceAll(RegExp(r'</li\s*>', caseSensitive: false), '\n');

    // 3) 나머지 모든 HTML 태그(<p>, <b>, <span>, <a> 등) 제거
    text = text.replaceAll(RegExp(r'<[^>]+>'), '');

    // 4) HTML 엔티티 디코딩
    text = text
        .replaceAll('&nbsp;', ' ')
        .replaceAll('\u00A0', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'");

    // 5) 각 줄 앞뒤 불필요한 공백 정리 (빈 줄은 문단 구분으로 보존)
    final lines = text.split('\n').map((line) => line.trim()).toList();
    text = lines.join('\n');

    // 6) 3줄 이상 과도한 연속 빈 줄은 문단 간격(2줄 개행)으로 깔끔하게 정리
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

    return text;
  }
}
