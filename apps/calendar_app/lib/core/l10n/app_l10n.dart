import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// 앱 표시 언어 모드: 기본값은 OS 시스템 언어 우선(system)
enum AppLanguageMode {
  system,
  ko,
  en,
}

/// 한국어(ko) · 영어(en) 실시간 전환 경량 다국어 헬퍼
class AppL10n {
  final Locale locale;

  const AppL10n(this.locale);

  static AppL10n of(BuildContext context) {
    final loc = Localizations.maybeLocaleOf(context) ?? const Locale('en', 'US');
    return AppL10n(loc);
  }

  static Locale? resolveAppLocale(AppLanguageMode mode) {
    switch (mode) {
      case AppLanguageMode.system:
        return null; // Flutter가 OS 시스템 로케일을 우선 적용
      case AppLanguageMode.ko:
        return const Locale('ko', 'KR');
      case AppLanguageMode.en:
        return const Locale('en', 'US');
    }
  }

  /// 시스템 언어가 한국어면 ko_KR, 그 외(영어 포함)는 en_US로 깔끔하게 폴백
  static Locale resolutionCallback(Locale? deviceLocale, Iterable<Locale> supportedLocales) {
    if (deviceLocale != null && deviceLocale.languageCode.toLowerCase() == 'ko') {
      return const Locale('ko', 'KR');
    }
    return const Locale('en', 'US');
  }

  bool get isKo => locale.languageCode.toLowerCase() == 'ko';
  String get dateLocale => isKo ? 'ko_KR' : 'en_US';

  /// 한국어/영어 즉석 번역 헬퍼
  String t(String ko, String en) => isKo ? ko : en;

  List<String> get weekdaysShort =>
      isKo ? const ['일', '월', '화', '수', '목', '금', '토'] : const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  String formatYearMonth(DateTime d) =>
      isKo ? DateFormat('yyyy년 M월', 'ko_KR').format(d) : DateFormat('MMMM yyyy', 'en_US').format(d);

  String formatMonthDayWeekday(DateTime d) =>
      isKo ? DateFormat('M월 d일 (E)', 'ko_KR').format(d) : DateFormat('EEE, MMM d', 'en_US').format(d);

  String formatFullDate(DateTime d) =>
      isKo ? DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(d) : DateFormat('EEE, MMM d, yyyy', 'en_US').format(d);

  String formatMonthDayShort(DateTime d) =>
      isKo ? DateFormat('M/d').format(d) : DateFormat('MMM d', 'en_US').format(d);

  /// 기본 카테고리명 현지화 (사용자 커스텀 카테고리는 원문 유지)
  String categoryName(String rawName) {
    if (isKo) return rawName;
    const map = {
      '업무': 'Work',
      '가족': 'Family',
      '여행': 'Travel',
      '금융/결제': 'Finance',
      '건강/병원': 'Health',
      '약속/개인': 'Personal',
      '일반': 'General',
    };
    return map[rawName] ?? rawName;
  }

  /// 스티커 라벨 현지화
  String stickerLabel(String id, String fallbackKo) {
    if (isKo) return fallbackKo;
    const map = {
      'star': 'Must-Keep',
      'fire': 'Urgent',
      'plane': 'Travel',
      'cake': 'Birthday',
      'med': 'Health',
      'brief': 'Meeting',
      'target': 'Goal',
      'won': 'Finance',
      'exam': 'Exam',
      'heart': 'Special',
    };
    return map[id] ?? fallbackKo;
  }

  /// 강조 컬러 라벨 현지화
  String emphasisColorLabel(int colorValue, String fallbackKo) {
    if (isKo) return fallbackKo;
    switch (colorValue) {
      case 0xFFB91C1C:
        return 'Crimson';
      case 0xFFEA580C:
        return 'Orange';
      case 0xFFD97706:
        return 'Gold';
      case 0xFFBE185D:
        return 'Rose';
      case 0xFF4F46E5:
        return 'Indigo';
      default:
        return fallbackKo;
    }
  }

  /// 일정 미리 알림 라벨 현지화
  String eventReminderLabel(int minutes, {required bool isAllDay}) {
    if (isKo) {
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
    } else {
      if (isAllDay) {
        if (minutes == 0) return 'Day of 9:00 AM';
        if (minutes == 1440) return '1d before 9:00 AM';
        if (minutes == 4320) return '3d before 9:00 AM';
        if (minutes % 1440 == 0) return '${minutes ~/ 1440}d before 9 AM';
        return '${minutes}m before';
      }
      if (minutes == 0) return 'At time';
      if (minutes == 10) return '10m before';
      if (minutes == 30) return '30m before';
      if (minutes == 60) return '1h before';
      if (minutes == 1440) return '1 day before';
      if (minutes % 1440 == 0) return '${minutes ~/ 1440}d before';
      if (minutes % 60 == 0) return '${minutes ~/ 60}h before';
      return '${minutes}m before';
    }
  }

  /// 할 일 미리 알림 라벨 현지화
  String todoReminderLabel(String raw) {
    if (isKo) return raw;
    const map = {
      '3일 전 09:00': '3d before 9 AM',
      '하루 전 09:00': '1d before 9 AM',
      '당일 09:00': 'Day of 9 AM',
      '1시간 전': '1h before',
      '30분 전': '30m before',
      '10분 전': '10m before',
      '정각': 'At due time',
    };
    return map[raw] ?? raw;
  }
}
