import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand_logos.dart';
import '../../data/local/app_state_controller.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  String _selectedPreset = 'personal';

  Future<void> _showSkipNoticeDialog(BuildContext context) async {
    final l10n = AppL10n.of(context);
    final confirmedLocalOnly = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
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
          style: const TextStyle(fontWeight: FontWeight.w700),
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
      final notifier = ref.read(appStateProvider.notifier);
      notifier.applyOnboardingLifestylePreset(_selectedPreset);
      notifier.completeOnboarding(linkGoogle: false);
    } else if (confirmedLocalOnly == false) {
      final notifier = ref.read(appStateProvider.notifier);
      notifier.applyOnboardingLifestylePreset(_selectedPreset);
      notifier.completeOnboarding(linkGoogle: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppL10n.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final presets = <(String key, IconData icon, String title, String subtitle)>[
      (
        'personal',
        Icons.work_outline_rounded,
        l10n.t('직장인 · 개인', 'Work & Personal'),
        l10n.t('달력 · 할 일 · 자유 메모로 심플하게', 'Calendar, To-Do & Notes only'),
      ),
      (
        'shift',
        Icons.badge_outlined,
        l10n.t('교대 · 유연 근무', 'Shift Worker'),
        l10n.t('근무표 도장 · 식사 공제 · 급여 계산 ON', 'Shift stamps, break & pay tab ON'),
      ),
      (
        'studentParent',
        Icons.view_week_outlined,
        l10n.t('학생 · 학부모', 'Student & Parent'),
        l10n.t('가족 시간표 · 프로젝트 · 공동 달력 ON', 'Timetable, Tracker & Shared ON'),
      ),
      (
        'familyAnniversary',
        Icons.cake_outlined,
        l10n.t('가족 · 기념일', 'Family & Anniv'),
        l10n.t('기념일 전용 탭(N주년·D-Day) · 공동 달력 ON', 'Anniversary & Shared tabs ON'),
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkPrimarySoft : AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(24),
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
                        const SizedBox(height: 10),
                        Text(
                          l10n.t(
                            '개발자 서버 저장 없이 내 Google 클라우드로 직접 연동',
                            'Zero developer servers — sync via your personal Google Cloud',
                          ),
                          style: TextStyle(
                            color: isDark ? AppColors.darkPrimaryLight : AppColors.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    l10n.t('어떤 일상을 관리하시나요?', 'How will you use ShareCal?'),
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.t(
                      '하나만 고르면 필요한 탭만 켜고 깔끔하게 시작합니다. (언제든 더보기에서 변경)',
                      'Pick one to auto-enable only the tabs you need (changeable anytime).',
                    ),
                    style: AppTypography.caption,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  for (final p in presets) ...[
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => setState(() => _selectedPreset = p.$1),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: _selectedPreset == p.$1
                              ? AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.08)
                              : (isDark ? AppColors.darkSurface : AppColors.lightSurface),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _selectedPreset == p.$1
                                ? AppColors.primary
                                : (isDark ? AppColors.darkBorder : AppColors.lightControlBorder),
                            width: _selectedPreset == p.$1 ? 1.8 : 1.2,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: _selectedPreset == p.$1
                                    ? AppColors.primary.withValues(alpha: isDark ? 0.30 : 0.14)
                                    : (isDark ? AppColors.darkBg : const Color(0xFFF6F1EA)),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                p.$2,
                                size: 20,
                                color: _selectedPreset == p.$1
                                    ? (isDark ? AppColors.darkPrimaryLight : AppColors.primary)
                                    : (isDark ? AppColors.darkOnSurface : AppColors.lightOnSurface),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.$3,
                                    style: AppTypography.cardTitle,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    p.$4,
                                    style: AppTypography.caption,
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              _selectedPreset == p.$1
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: _selectedPreset == p.$1
                                  ? AppColors.primary
                                  : (isDark ? AppColors.darkControlBorder : AppColors.lightControlBorder),
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: () async {
                        final notifier = ref.read(appStateProvider.notifier);
                        notifier.applyOnboardingLifestylePreset(_selectedPreset);
                        final outcome = await notifier.signInWithGoogleOneTap();
                        if (!outcome.success) {
                          notifier.completeOnboarding(linkGoogle: true);
                        }
                      },
                      icon: const BrandLogo(brand: 'google', size: 22),
                      label: Text(
                        l10n.t('Google로 계속하기 (권장)', 'Continue with Google (Recommended)'),
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => _showSkipNoticeDialog(context),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppColors.darkPrimaryLight : AppColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: accent, size: 22),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: accent),
          ),
        ],
      ),
    );
  }
}
