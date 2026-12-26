// 더보기 탭의 지원·안내·설정 모달 다이얼로그 모음
// (개인정보처리방침 · 텍스트 가져오기 · 개발자 응원하기 Tip Jar · 피드백 보내기 · GitHub 업데이트 확인 · 선택 무료 API 키)

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/billing/tip_jar_service.dart';
import '../../data/feedback/feedback_service.dart';
import '../../data/local/app_state_controller.dart';
import '../../data/update/app_update_service.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

void showMorePrivacyPolicyDialog(
  BuildContext context, {
  required String privacyPolicyUrl,
}) {
  final l10n = AppL10n.of(context);
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        l10n.t('개인정보처리방침 및 이용약관', 'Privacy Policy & Terms'),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      content: const SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('1. 무서버(Zero-Server) 개인정보 보호 원칙', style: TextStyle(fontWeight: FontWeight.w700)),
              SizedBox(height: 4),
              Text(
                'ShareCal은 개발사가 운영하는 중앙 데이터베이스 서버에 사용자의 일정, 할 일, 연락처 정보를 저장하지 않습니다. 모든 데이터는 사용자의 기기 내부 저장소와 사용자 본인이 직접 승인한 개인 Google 클라우드(Google 캘린더 및 개인 Google Drive 앱 전용 공간)에만 보관됩니다.',
                style: TextStyle(fontSize: 13, height: 1.5),
              ),
              SizedBox(height: 12),
              Text('2. 기기 권한 사용 목적', style: TextStyle(fontWeight: FontWeight.w700)),
              SizedBox(height: 4),
              Text(
                '• 달력 접근 권한(EventKit / CalendarContract): 기기 기본 달력의 일정을 앱 내에 통합 표시하고 새 일정을 기기 달력에 기록하기 위해서만 사용됩니다.\n'
                '• 연락처 접근 권한(CNContactStore / ContactsContract): 사용자가 일정이나 할 일을 문자메시지(SMS)로 공유할 때 수신자 전화번호를 선택하기 위해서만 사용되며 외부로 전송되지 않습니다.\n'
                '• 알림 권한(UNUserNotificationCenter / NotificationManager): 일정·할 일 마감 미리 알림 및 다회차 예약 공유 시각 알림을 기기에서 울리기 위해 사용되며, 완료·삭제 시 예약 알림은 즉시 취소됩니다.\n'
                '• 온디바이스 추천 분석: 반복 패턴 및 빈 시간 추천 일정은 100% 기기 내부에서만 계산되며 외부 서버로 전송되지 않습니다.',
                style: TextStyle(fontSize: 13, height: 1.5),
              ),
              SizedBox(height: 12),
              Text('3. 데이터 삭제 및 초기화 권리', style: TextStyle(fontWeight: FontWeight.w700)),
              SizedBox(height: 4),
              Text(
                '사용자는 언제든지 [설정 > 모든 로컬 데이터 초기화 및 연동 해제] 버튼을 통해 앱 내 모든 기록과 연동 정보를 즉시 영구 삭제할 수 있습니다.',
                style: TextStyle(fontSize: 13, height: 1.5),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (privacyPolicyUrl.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () async {
              final uri = Uri.tryParse(privacyPolicyUrl);
              if (uri != null) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(l10n.t('웹에서 전문 보기', 'Open Web Policy')),
          ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(l10n.t('확인', 'OK')),
        ),
      ],
    ),
  );
}

Future<void> openMoreImportTextDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required String buttonLabel,
  required void Function(String text) onImport,
}) async {
  final ctrl = TextEditingController();
  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 460,
          child: TextField(
            controller: ctrl,
            maxLines: 8,
            decoration: InputDecoration(hintText: hint),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('취소')),
          FilledButton(
            onPressed: () {
              final raw = ctrl.text.trim();
              if (raw.isEmpty) return;
              Navigator.of(ctx).pop();
              onImport(raw);
            },
            child: Text(buttonLabel),
          ),
        ],
      ),
    );
  } finally {
    ctrl.dispose();
  }
}

void showMoreTipJarDialog(BuildContext context) {
  final l10n = AppL10n.of(context);
  final isDark = Theme.of(context).brightness == Brightness.dark;
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.local_cafe_outlined, color: AppColors.primary, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.t('개발자 응원하기 (Tip Jar)', 'Support the Developer (Tip Jar)'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkPrimarySoft : AppColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                l10n.t(
                  'ShareCal의 모든 기능은 이미 100% 무료·무광고로 제공됩니다. 응원은 앱 유지와 개선에 쓰이며, 결제 여부와 관계없이 기능 차이는 전혀 없습니다.',
                  'Every ShareCal feature is already 100% free and ad-free. Tips help maintain and improve the app — nothing is locked behind payment.',
                ),
                style: const TextStyle(fontSize: 12.5, height: 1.5),
              ),
            ),
            const SizedBox(height: 12),
            for (final tier in TipJarService.tiers) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? AppColors.darkBorder : AppColors.lightControlBorder,
                  ),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  title: Text(
                    l10n.isKo ? tier.titleKo : tier.titleEn,
                    style: AppTypography.cardTitle,
                  ),
                  subtitle: Text(
                    l10n.isKo ? tier.subtitleKo : tier.subtitleEn,
                    style: AppTypography.caption,
                  ),
                  trailing: FilledButton.tonal(
                    style: AppButtonStyles.toolbarFilled,
                    onPressed: () async {
                      final result = await TipJarService.requestTipPurchase(tier);
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      if (result.externalLaunchUrl != null) {
                        final uri = Uri.tryParse(result.externalLaunchUrl!);
                        if (uri != null) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      }
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.isKo ? result.messageKo : result.messageEn),
                        ),
                      );
                    },
                    child: Text(
                      l10n.isKo ? tier.priceLabelKo : tier.priceLabelEn,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              l10n.t(
                '※ 응원 버튼을 누르면 개발자 후원 페이지가 브라우저에서 열립니다. 모든 기능은 응원 여부와 관계없이 100% 무료입니다.',
                '* Tapping a tip button opens the developer support page in your browser. Every feature stays 100% free.',
              ),
              style: AppTypography.caption,
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(l10n.t('닫기', 'Close')),
        ),
      ],
    ),
  );
}

Future<void> showMoreFeedbackDialog(BuildContext context) async {
  final l10n = AppL10n.of(context);
  final titleCtrl = TextEditingController();
  final msgCtrl = TextEditingController();
  FeedbackCategory selectedCategory = FeedbackCategory.featureRequest;

  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.rate_review_outlined, color: AppColors.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.t('개발자에게 피드백 보내기', 'Send Feedback'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t(
                    '필요한 기능, 불편한 점, 버그를 자유롭게 알려주세요. ShareCal을 더 좋게 발전시키는 데 큰 도움이 됩니다.',
                    'Share feature ideas, UX suggestions, or bugs to help improve ShareCal.',
                  ),
                  style: AppTypography.caption.copyWith(height: 1.45),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: FeedbackCategory.values.map((cat) {
                    final active = selectedCategory == cat;
                    return ChoiceChip(
                      label: Text(cat.label(l10n.isKo)),
                      selected: active,
                      onSelected: (_) => setDialogState(() => selectedCategory = cat),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: l10n.t('제목 (선택)', 'Title (optional)'),
                    hintText: l10n.t('예: 주간 달력에 메모도 같이 보고 싶어요', 'e.g., Show notes in Week view'),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: msgCtrl,
                  minLines: 3,
                  maxLines: 5,
                  decoration: InputDecoration(
                    labelText: l10n.t('내용', 'Message'),
                    hintText: l10n.t(
                      '사용하면서 느끼신 점이나 재현 방법을 편하게 적어 주세요.',
                      'Describe your suggestion or steps to reproduce.',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.t(
                    '※ 개인 일정·할 일·계정 정보는 포함되지 않으며, 앱 버전(${AppUpdateService.currentVersionDisplay})과 OS 정보만 함께 전달됩니다.',
                    '* No personal events or account data are attached — only app version and OS.',
                  ),
                  style: AppTypography.caption,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final formatted = FeedbackService.buildFormattedBody(
                  category: selectedCategory,
                  message: msgCtrl.text,
                  isKo: l10n.isKo,
                );
                await Clipboard.setData(ClipboardData(text: formatted));
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n.t('피드백 내용이 클립보드에 복사되었습니다.', 'Feedback copied to clipboard.')),
                  ),
                );
              },
              child: Text(l10n.t('내용 복사', 'Copy')),
            ),
            if (FeedbackService.hasFeedbackFormUrl)
              FilledButton.icon(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  final uri = Uri.tryParse(FeedbackService.feedbackFormUrl.trim());
                  if (uri != null) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 17),
                label: Text(l10n.t('설문 폼 열기', 'Open Form')),
              )
            else if (FeedbackService.hasFeedbackEmail)
              FilledButton.icon(
                onPressed: () async {
                  final mailUri = FeedbackService.buildMailtoUri(
                    category: selectedCategory,
                    title: titleCtrl.text,
                    message: msgCtrl.text,
                    isKo: l10n.isKo,
                  );
                  Navigator.of(ctx).pop();
                  if (mailUri != null) {
                    await launchUrl(mailUri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.mail_outline_rounded, size: 17),
                label: Text(l10n.t('이메일로 보내기', 'Send Email')),
              )
            else
              FilledButton.icon(
                onPressed: () async {
                  final ghUri = FeedbackService.buildGithubIssueUri(
                    category: selectedCategory,
                    title: titleCtrl.text,
                    message: msgCtrl.text,
                    isKo: l10n.isKo,
                  );
                  Navigator.of(ctx).pop();
                  await launchUrl(ghUri, mode: LaunchMode.externalApplication);
                },
                icon: const Icon(Icons.send_rounded, size: 17),
                label: Text(l10n.t('GitHub로 보내기', 'Send via GitHub')),
              ),
          ],
        ),
      ),
    );
  } finally {
    titleCtrl.dispose();
    msgCtrl.dispose();
  }
}

Future<void> checkAndShowAppUpdateDialog(BuildContext context) async {
  final l10n = AppL10n.of(context);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 2),
      content: Text(l10n.t('최신 버전(GitHub Releases)을 확인하는 중...', 'Checking GitHub Releases for updates...')),
    ),
  );
  final info = await AppUpdateService.checkForUpdate();
  if (!context.mounted) return;

  if (!info.hasUpdate) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(l10n.isKo ? info.statusMessageKo : info.statusMessageEn)),
      );
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.system_update_alt_rounded, color: AppColors.primary, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.t('새 버전 업데이트 안내', 'Update Available'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t(
                '현재 v${info.currentVersion} → 최신 ${info.latestVersion}',
                'Current v${info.currentVersion} → Latest ${info.latestVersion}',
              ),
              style: AppTypography.cardTitle.copyWith(color: AppColors.primary),
            ),
            const SizedBox(height: 10),
            if (info.releaseNotes.isNotEmpty) ...[
              Text(
                info.releaseNotes.length > 500
                    ? '${info.releaseNotes.substring(0, 500)}...'
                    : info.releaseNotes,
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 10),
            ],
            Text(
              l10n.t(
                '새 설치 파일을 내려받아 덮어쓰기하면 기존 일정과 설정이 그대로 유지됩니다.',
                'Download and install over the existing app to keep all your schedules and settings.',
              ),
              style: AppTypography.caption,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(l10n.t('나중에', 'Later')),
        ),
        FilledButton.icon(
          onPressed: () async {
            Navigator.of(ctx).pop();
            final uri = Uri.tryParse(info.downloadUrl);
            if (uri != null) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          },
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(l10n.t('새 버전 다운로드', 'Download Update')),
        ),
      ],
    ),
  );
}

Future<void> showMoreOptionalApiKeysDialog(BuildContext context, WidgetRef ref) async {
  final l10n = AppL10n.of(context);
  final notifier = ref.read(appStateProvider.notifier);
  final savedNeis = await NativePlatformBridge.readSecureValue('neis_api_key');
  final savedGemini = ref.read(appStateProvider).geminiApiKey ?? '';
  if (!context.mounted) return;
  final neisCtrl = TextEditingController(text: savedNeis ?? '');
  final geminiCtrl = TextEditingController(text: savedGemini);

  try {
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          l10n.t('선택 무료 API 키 설정', 'Optional Free API Keys'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t(
                  '키를 입력하지 않아도 모든 기본 기능과 내장 오프라인 AI 분석기가 100% 무료로 작동합니다. 입력한 키는 기기 보안 저장소(Keychain/Keystore)에만 암호화 보관됩니다.',
                  'All core features and built-in offline parsing work 100% free without keys. Any key entered stays encrypted in device secure storage only.',
                ),
                style: AppTypography.caption.copyWith(height: 1.45),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.t('NEIS 초·중·고 시간표 무료 API 키 (open.neis.go.kr)', 'NEIS K-12 Timetable Key (open.neis.go.kr)'),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: neisCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.t('비워두면 저장된 키 삭제', 'Leave blank to clear'),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.t('Gemini 무료 AI API 키 (aistudio.google.com/apikey)', 'Gemini Free API Key (aistudio.google.com/apikey)'),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: geminiCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.t('AIza... (비워두면 내장 분석기 사용)', 'AIza... (leave blank for built-in parser)'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.t('취소', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.t('안전하게 저장', 'Save Securely')),
          ),
        ],
      ),
    );

    if (saved == true) {
      final neisTrim = neisCtrl.text.trim();
      if (neisTrim.isEmpty) {
        await NativePlatformBridge.deleteSecureValue('neis_api_key');
      } else {
        await NativePlatformBridge.saveSecureValue('neis_api_key', neisTrim);
      }
      await notifier.setGeminiApiKey(geminiCtrl.text.trim());
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.t('API 키 설정이 기기 보안 저장소에 반영되었습니다.', 'API keys updated in secure storage.')),
          ),
        );
      }
    }
  } finally {
    neisCtrl.dispose();
    geminiCtrl.dispose();
  }
}
