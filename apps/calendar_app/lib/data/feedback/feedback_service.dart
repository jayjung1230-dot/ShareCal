// 무서버(0원) 사용자 피드백 전달 서비스.
// 개인 일정·할 일·이메일을 일절 포함하지 않고, 사용자가 작성한 의견과 앱 버전/OS 정보만 안전하게 전달한다.

import 'package:flutter/foundation.dart';
import '../update/app_update_service.dart';

enum FeedbackCategory {
  featureRequest,
  bugReport,
  uiUx,
  general,
}

extension FeedbackCategoryMeta on FeedbackCategory {
  String label(bool isKo) => switch (this) {
        FeedbackCategory.featureRequest => isKo ? '기능 제안' : 'Feature Idea',
        FeedbackCategory.bugReport => isKo ? '버그 제보' : 'Bug Report',
        FeedbackCategory.uiUx => isKo ? '디자인 · UX' : 'Design / UX',
        FeedbackCategory.general => isKo ? '기타 의견' : 'General',
      };

  String get githubLabel => switch (this) {
        FeedbackCategory.featureRequest => 'enhancement',
        FeedbackCategory.bugReport => 'bug',
        FeedbackCategory.uiUx => 'ui-ux',
        FeedbackCategory.general => 'feedback',
      };

  String titlePrefix(bool isKo) => switch (this) {
        FeedbackCategory.featureRequest => isKo ? '[기능 제안]' : '[Feature]',
        FeedbackCategory.bugReport => isKo ? '[버그 제보]' : '[Bug]',
        FeedbackCategory.uiUx => isKo ? '[디자인/UX]' : '[UI/UX]',
        FeedbackCategory.general => isKo ? '[의견]' : '[Feedback]',
      };
}

class FeedbackService {
  FeedbackService._();

  /// 선택형 외부 설문 폼 URL (--dart-define=FEEDBACK_FORM_URL=https://forms.gle/...)
  static const String feedbackFormUrl = String.fromEnvironment(
    'FEEDBACK_FORM_URL',
    defaultValue: '',
  );

  /// 선택형 개발자 피드백 수신 이메일 (--dart-define=FEEDBACK_EMAIL=...)
  static const String feedbackEmail = String.fromEnvironment(
    'FEEDBACK_EMAIL',
    defaultValue: '',
  );

  static bool get hasFeedbackFormUrl =>
      feedbackFormUrl.trim().startsWith('https://') ||
      feedbackFormUrl.trim().startsWith('http://');

  static bool get hasFeedbackEmail => feedbackEmail.trim().contains('@');

  static String platformLabel([TargetPlatform? override]) {
    if (kIsWeb) return 'Web';
    return switch (override ?? defaultTargetPlatform) {
      TargetPlatform.macOS => 'macOS',
      TargetPlatform.android => 'Android',
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.windows => 'Windows',
      TargetPlatform.linux => 'Linux',
      TargetPlatform.fuchsia => 'Fuchsia',
    };
  }

  /// 비민감 환경 정보(앱 버전·OS)만 포함한 깔끔한 피드백 본문 생성
  static String buildFormattedBody({
    required FeedbackCategory category,
    required String message,
    bool isKo = true,
    TargetPlatform? platformOverride,
  }) {
    final cleanedMsg = message.trim();
    final os = platformLabel(platformOverride);
    final ver = AppUpdateService.currentVersionDisplay;
    if (isKo) {
      return [
        '### 구분: ${category.label(true)}',
        '',
        cleanedMsg.isEmpty ? '(내용을 입력해 주세요)' : cleanedMsg,
        '',
        '---',
        '- 앱 버전: ShareCal $ver',
        '- 플랫폼: $os',
      ].join('\n');
    }
    return [
      '### Category: ${category.label(false)}',
      '',
      cleanedMsg.isEmpty ? '(Please describe your feedback)' : cleanedMsg,
      '',
      '---',
      '- App Version: ShareCal $ver',
      '- Platform: $os',
    ].join('\n');
  }

  /// GitHub Issues 새 글 작성 URL 생성 (사전 입력된 제목·본문·라벨 포함)
  static Uri buildGithubIssueUri({
    required FeedbackCategory category,
    required String title,
    required String message,
    bool isKo = true,
    TargetPlatform? platformOverride,
  }) {
    final cleanedTitle = title.trim();
    final fullTitle = cleanedTitle.isEmpty
        ? '${category.titlePrefix(isKo)} ShareCal'
        : '${category.titlePrefix(isKo)} $cleanedTitle';
    final body = buildFormattedBody(
      category: category,
      message: message,
      isKo: isKo,
      platformOverride: platformOverride,
    );
    return Uri.https(
      'github.com',
      '/${AppUpdateService.githubRepo}/issues/new',
      <String, String>{
        'title': fullTitle,
        'body': body,
        'labels': category.githubLabel,
      },
    );
  }

  /// 선택형 이메일(mailto:) URI 생성
  static Uri? buildMailtoUri({
    required FeedbackCategory category,
    required String title,
    required String message,
    bool isKo = true,
    TargetPlatform? platformOverride,
  }) {
    if (!hasFeedbackEmail) return null;
    final cleanedTitle = title.trim();
    final subject = cleanedTitle.isEmpty
        ? '${category.titlePrefix(isKo)} ShareCal 피드백'
        : '${category.titlePrefix(isKo)} $cleanedTitle';
    final body = buildFormattedBody(
      category: category,
      message: message,
      isKo: isKo,
      platformOverride: platformOverride,
    );
    return Uri(
      scheme: 'mailto',
      path: feedbackEmail.trim(),
      queryParameters: <String, String>{
        'subject': subject,
        'body': body,
      },
    );
  }
}
