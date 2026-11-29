import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand_logos.dart';
import '../../data/local/app_state_controller.dart';

class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  Future<void> _showSkipNoticeDialog(BuildContext context, WidgetRef ref) async {
    final l10n = AppL10n.of(context);
    final confirmedLocalOnly = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: Container(
          width: 56,
          height: 56,
          decoration: const BoxDecoration(
            color: AppColors.amberSoft,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.cloud_off_rounded, color: AppColors.amberDark, size: 30),
        ),
        title: Text(
          l10n.t('Google 계정 미연동 안내', 'Continue without Google Sync?'),
          style: const TextStyle(fontWeight: FontWeight.w800),
          textAlign: TextAlign.center,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t(
                'Google 계정을 연결하지 않으면 입력한 일정과 할 일이 현재 기기 내부에만 저장됩니다.',
                'Without linking a Google account, your events and to-dos are stored only on this device.',
              ),
              style: const TextStyle(height: 1.5),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.t(
                '• 다른 기기(폰 · 태블릿 · PC)와의 자동 연동 불가\n• 가족 · 커플 · 팀 공동 달력 공유 기능 사용 불가',
                '• No automatic sync across phone, tablet, and desktop\n• Shared family/couple/team calendars unavailable',
              ),
              style: const TextStyle(
                color: AppColors.coral,
                fontWeight: FontWeight.w700,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.t(
                '※ 나중에 [설정]에서 언제든 Google 계정을 연결하면 기존 기기 기록이 마지막 입력 시간 기준으로 손실 없이 자동 병합됩니다.',
                '* You can link Google anytime in Settings — your local items will merge safely using Last-Write-Wins.',
              ),
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.t('이 기기에서만 시작', 'Use on this device only')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.t('Google 계정 연결하기', 'Link Google Account')),
          ),
        ],
      ),
    );

    if (confirmedLocalOnly == true) {
      ref.read(appStateProvider.notifier).completeOnboarding(linkGoogle: false);
    } else if (confirmedLocalOnly == false) {
      ref.read(appStateProvider.notifier).completeOnboarding(linkGoogle: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppL10n.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _DeviceChip(icon: Icons.phone_iphone_rounded, label: l10n.t('모바일', 'Mobile')),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6),
                              child: Icon(Icons.sync_alt_rounded, color: AppColors.primary),
                            ),
                            _DeviceChip(icon: Icons.tablet_mac_rounded, label: l10n.t('태블릿', 'Tablet')),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6),
                              child: Icon(Icons.sync_alt_rounded, color: AppColors.primary),
                            ),
                            _DeviceChip(icon: Icons.desktop_mac_rounded, label: l10n.t('데스크탑', 'Desktop')),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.t(
                            '개발자 서버 저장 없이 내 Google 클라우드로 직접 연동',
                            'Zero developer servers — sync directly via your personal Google Cloud',
                          ),
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    l10n.t('어느 기기에서든 똑같은 내 달력', 'One Smart Calendar, Every Device'),
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.t(
                      '사생활 일정은 외부 서버를 거치지 않고,\n마지막 입력 시간 기준으로 내 기기끼리 안전하게 동기화됩니다.',
                      'Your private schedule never touches our servers.\nDevices sync safely using Last-Write-Wins.',
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  _BulletRow(l10n.t('Google 캘린더 & 기기 기본 달력 중복 없이 통합', 'Unified Google & device calendars with auto deduplication')),
                  const SizedBox(height: 10),
                  _BulletRow(l10n.t('며칠간 일정 연결선 · 마감일 To-Do · 필수 일정 스티커', 'Multi-day spanning bars · Due To-Dos · Must-Keep stickers')),
                  const SizedBox(height: 10),
                  _BulletRow(l10n.t('메시지·SNS 카드 공유 · 다회차 예약 공유 · 4대 지도', 'PNG card sharing · Scheduled multi-share · 4-Map selector')),
                  const SizedBox(height: 36),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton.icon(
                      onPressed: () async {
                        final notifier = ref.read(appStateProvider.notifier);
                        final outcome = await notifier.signInWithGoogleOneTap();
                        if (!outcome.success) {
                          notifier.completeOnboarding(linkGoogle: true);
                        }
                      },
                      icon: const BrandLogo(brand: 'google', size: 22),
                      label: Text(
                        l10n.t('Google로 계속하기 (권장)', 'Continue with Google (Recommended)'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => _showSkipNoticeDialog(context, ref),
                    child: Text(
                      l10n.t('로그인 없이 이 기기 달력으로 바로 시작 →', 'Start with device calendars only →'),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeviceChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _DeviceChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppColors.primary, size: 22),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary),
          ),
        ],
      ),
    );
  }
}

class _BulletRow extends StatelessWidget {
  final String text;
  const _BulletRow(this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        ),
      ],
    );
  }
}
