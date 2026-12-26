import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand_logos.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/weather_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _neisSecureKeyName = 'neis_api_key';
  static const _neisPortalUrl = 'https://open.neis.go.kr/';
  static const _geminiStudioUrl = 'https://aistudio.google.com/apikey';

  int _step = 0; // 0: 생활 패턴, 1: Google 연결, 2: 편의 기능 & 선택 API 키
  String _selectedPreset = 'personal';
  bool _isConnectingGoogle = false;
  bool _isFinishing = false;

  final _neisKeyCtrl = TextEditingController();
  final _geminiKeyCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSavedOptionalKeys();
  }

  Future<void> _loadSavedOptionalKeys() async {
    try {
      final neis = await NativePlatformBridge.readSecureValue(_neisSecureKeyName);
      final gemini = ref.read(appStateProvider).geminiApiKey;
      if (!mounted) return;
      if (neis != null && neis.trim().isNotEmpty) {
        _neisKeyCtrl.text = neis.trim();
      }
      if (gemini != null && gemini.trim().isNotEmpty) {
        _geminiKeyCtrl.text = gemini.trim();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _neisKeyCtrl.dispose();
    _geminiKeyCtrl.dispose();
    super.dispose();
  }

  void _goToStep2() {
    ref.read(appStateProvider.notifier).applyOnboardingLifestylePreset(_selectedPreset);
    setState(() => _step = 1);
  }

  Future<void> _connectGoogleInWizard() async {
    if (_isConnectingGoogle) return;
    setState(() => _isConnectingGoogle = true);
    try {
      final notifier = ref.read(appStateProvider.notifier);
      final outcome = await notifier.signInWithGoogleOneTap(completeOnboardingNow: false);
      if (!mounted) return;
      if (outcome.success) {
        setState(() => _step = 2);
      } else {
        final l10n = AppL10n.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              outcome.message.isNotEmpty
                  ? outcome.message
                  : l10n.t('Google 연결이 취소되었습니다. 나중에 더보기에서도 연결할 수 있습니다.', 'Google sign-in cancelled. You can link later in More.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isConnectingGoogle = false);
      }
    }
  }

  Future<void> _finishWizard({bool skipAll = false}) async {
    if (_isFinishing) return;
    setState(() => _isFinishing = true);
    try {
      final notifier = ref.read(appStateProvider.notifier);
      if (skipAll) {
        notifier.applyOnboardingLifestylePreset(_selectedPreset);
      } else {
        final neisKey = _neisKeyCtrl.text.trim();
        if (neisKey.isNotEmpty) {
          await NativePlatformBridge.saveSecureValue(_neisSecureKeyName, neisKey);
        }
        final geminiKey = _geminiKeyCtrl.text.trim();
        if (geminiKey.isNotEmpty) {
          await notifier.setGeminiApiKey(geminiKey);
        }
      }
      if (!mounted) return;
      final current = ref.read(appStateProvider);
      notifier.completeOnboarding(
        linkGoogle: current.isGoogleLinked,
        email: current.googleEmail,
      );
    } finally {
      if (mounted) {
        setState(() => _isFinishing = false);
      }
    }
  }

  Future<void> _copyUrl(String url, String label) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    final l10n = AppL10n.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.t('$label 주소가 복사되었습니다: $url', '$label URL copied: $url')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppL10n.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? AppColors.darkPrimaryLight : AppColors.primary;

    final stepTitles = [
      l10n.t('1. 생활 패턴', '1. Lifestyle'),
      l10n.t('2. Google 동기화', '2. Google Sync'),
      l10n.t('3. 편의 기능', '3. Preferences'),
    ];

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                // 상단 단계 인디케이터 + 건너뛰기
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'ShareCal',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isDark ? AppColors.darkPrimarySoft : AppColors.primarySoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    l10n.t('100% 무료 · 무광고', '100% Free · Ad-Free'),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: List.generate(3, (idx) {
                                final active = idx <= _step;
                                return Expanded(
                                  child: Container(
                                    height: 4,
                                    margin: EdgeInsets.only(right: idx < 2 ? 6 : 0),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? AppColors.primary
                                          : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                );
                              }),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              stepTitles[_step],
                              style: AppTypography.caption.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _isFinishing ? null : () => _finishWizard(skipAll: true),
                        child: Text(
                          l10n.t('건너뛰기', 'Skip'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),

                // 본문 스크롤 영역
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: switch (_step) {
                        0 => _buildStep1Lifestyle(context, isDark),
                        1 => _buildStep2GoogleSync(context, isDark),
                        _ => _buildStep3PreferencesAndKeys(context, isDark),
                      },
                    ),
                  ),
                ),

                // 하단 고정 CTA 바
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                  decoration: BoxDecoration(
                    color: theme.scaffoldBackgroundColor,
                    border: Border(
                      top: BorderSide(
                        color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                      ),
                    ),
                  ),
                  child: _buildBottomActions(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep1Lifestyle(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final l10n = AppL10n.of(context);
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
      (
        'all',
        Icons.apps_rounded,
        l10n.t('전체 기능 켜기', 'Enable All Features'),
        l10n.t('근무표 · 시간표 · 기념일 · 프로젝트 · 공동 달력 · 방문/쇼핑 모두 ON', 'Turn on every tab, Visit Counter & Shopping List'),
      ),
    ];

    return Column(
      key: const ValueKey('step_1'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.t('어떤 일상을 관리하시나요?', 'How will you use ShareCal?'),
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.t(
            '필요한 탭만 깔끔하게 켜고 시작합니다. 모든 기능은 무료이며 언제든 [더보기]에서 바꿀 수 있어요.',
            'Pick a setup to enable the tabs you need. Every feature is free and changeable anytime in More.',
          ),
          style: AppTypography.caption.copyWith(height: 1.45),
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
                        Text(p.$3, style: AppTypography.cardTitle),
                        const SizedBox(height: 2),
                        Text(p.$4, style: AppTypography.caption),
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
      ],
    );
  }

  Widget _buildStep2GoogleSync(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final l10n = AppL10n.of(context);
    final state = ref.watch(appStateProvider);
    final accent = isDark ? AppColors.darkPrimaryLight : AppColors.primary;

    return Column(
      key: const ValueKey('step_2'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.t('Google 계정으로 기기 간 자동 연동', 'Sync across devices with Google'),
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.t(
            '개발자 서버에 데이터를 저장하지 않고, 내 Google 계정 클라우드에만 직접 안전하게 동기화합니다.',
            'Zero developer servers — your data syncs directly with your own Google account.',
          ),
          style: AppTypography.caption.copyWith(height: 1.45),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkPrimarySoft : AppColors.primarySoft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 8,
                children: [
                  _DeviceChip(icon: Icons.phone_iphone_rounded, label: l10n.t('모바일', 'Mobile')),
                  const Icon(Icons.sync_alt_rounded, color: AppColors.primary, size: 18),
                  _DeviceChip(icon: Icons.tablet_mac_rounded, label: l10n.t('태블릿', 'Tablet')),
                  const Icon(Icons.sync_alt_rounded, color: AppColors.primary, size: 18),
                  _DeviceChip(icon: Icons.desktop_mac_rounded, label: l10n.t('데스크탑', 'Desktop')),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                l10n.t(
                  'Drive 비공개 백업 · Google 캘린더 · Google Tasks 양방향 동기화',
                  'Private Drive backup · Google Calendar · Google Tasks sync',
                ),
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (state.isGoogleLinked)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.emerald.withValues(alpha: isDark ? 0.18 : 0.09),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.emerald.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: AppColors.emerald, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.t('Google 계정이 연결되었습니다', 'Google account connected'),
                        style: AppTypography.cardTitle,
                      ),
                      if (state.googleEmail != null && state.googleEmail!.isNotEmpty)
                        Text(state.googleEmail!, style: AppTypography.caption),
                    ],
                  ),
                ),
              ],
            ),
          )
        else ...[
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              onPressed: _isConnectingGoogle ? null : _connectGoogleInWizard,
              icon: _isConnectingGoogle
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const BrandLogo(brand: 'google', size: 20),
              label: Text(
                _isConnectingGoogle
                    ? l10n.t('Google 인증 진행 중...', 'Connecting Google...')
                    : l10n.t('Google 계정 연결하기 (권장)', 'Connect Google Account (Recommended)'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              ),
            ),
            child: Text(
              l10n.t(
                '연결하지 않아도 현재 기기에서 모든 기능을 바로 사용할 수 있으며, 나중에 [더보기]에서 연결하면 기존 기록이 안전하게 병합됩니다.',
                'You can skip this for now and use everything offline. Linking later in More merges local data safely.',
              ),
              style: AppTypography.caption.copyWith(height: 1.45),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStep3PreferencesAndKeys(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final l10n = AppL10n.of(context);
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final weather = state.weatherSettings;

    return Column(
      key: const ValueKey('step_3'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.t('편의 기능 & 선택 설정', 'Preferences & Optional Keys'),
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.t(
            '자주 쓸 기능만 켜두고 바로 시작하세요. 아래 설정은 모두 언제든 [더보기]에서 변경할 수 있습니다.',
            'Toggle the helpers you want. Everything can be changed later in More.',
          ),
          style: AppTypography.caption.copyWith(height: 1.45),
        ),
        const SizedBox(height: 14),

        // 편의 기능 카드
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.wb_sunny_outlined, color: AppColors.primary),
                  title: Text(l10n.t('달력 날씨 표시', 'Calendar Weather'), style: AppTypography.cardTitle),
                  subtitle: Text(
                    l10n.t('MET Norway 무료 예보 (기본 OFF)', 'Free MET Norway forecast (Default OFF)'),
                    style: AppTypography.caption,
                  ),
                  value: weather.enabled,
                  onChanged: (v) => notifier.updateWeatherSettings(weather.copyWith(enabled: v)),
                ),
                if (weather.enabled) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: const EdgeInsets.only(left: 12),
                          dense: true,
                          title: Text(l10n.t('현재 위치 자동 감지', 'Use current location')),
                          value: weather.useCurrentLocation,
                          onChanged: (v) => notifier.updateWeatherSettings(
                            weather.copyWith(useCurrentLocation: v),
                          ),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: kWeatherCityPresets.any((c) => c.id == weather.cityId)
                              ? weather.cityId
                              : kWeatherCityPresets.first.id,
                          borderRadius: AppRadius.dropdownBorder,
                          decoration: InputDecoration(
                            labelText: l10n.t('기본 도시 선택', 'Default City'),
                            isDense: true,
                          ),
                          items: kWeatherCityPresets
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c.id,
                                  child: Text(l10n.isKo ? c.nameKo : c.nameEn),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val == null) return;
                            notifier.updateWeatherSettings(weather.copyWith(cityId: val));
                          },
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.pin_drop_outlined, color: AppColors.primary),
                  title: Text(l10n.t('방문 카운터', 'Visit Counter'), style: AppTypography.cardTitle),
                  subtitle: Text(
                    l10n.t('헬스장·병원 등 장소별 방문 횟수 기록', 'Track visits to gym, clinic, etc.'),
                    style: AppTypography.caption,
                  ),
                  value: state.enableVisitCounter,
                  onChanged: notifier.setEnableVisitCounter,
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.shopping_bag_outlined, color: AppColors.primary),
                  title: Text(l10n.t('쇼핑 리스트', 'Shopping List'), style: AppTypography.cardTitle),
                  subtitle: Text(
                    l10n.t('할 일 탭에서 장보기 체크리스트 함께 관리', 'Manage grocery checklists in To-Do'),
                    style: AppTypography.caption,
                  ),
                  value: state.enableShoppingList,
                  onChanged: notifier.setEnableShoppingList,
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.nightlight_outlined, color: AppColors.primary),
                  title: Text(l10n.t('음력 날짜 표시', 'Lunar Calendar Dates'), style: AppTypography.cardTitle),
                  subtitle: Text(
                    l10n.t('달력 날짜 칸에 음력 보조 표기', 'Show lunar dates on calendar cells'),
                    style: AppTypography.caption,
                  ),
                  value: state.showLunarDates,
                  onChanged: notifier.setShowLunarDates,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 접이식 고급 무료 API 키 (선택)
        Card(
          margin: EdgeInsets.zero,
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            shape: const Border(),
            collapsedShape: const Border(),
            leading: const Icon(Icons.vpn_key_outlined, color: AppColors.primary),
            title: Text(
              l10n.t('고급 무료 API 키 (선택)', 'Optional Free API Keys'),
              style: AppTypography.cardTitle,
            ),
            subtitle: Text(
              l10n.t('입력하지 않아도 모든 기본 기능이 작동합니다', 'Completely optional — skip anytime'),
              style: AppTypography.caption,
            ),
            children: [
              Text(
                l10n.t(
                  '발급받은 개인 무료 키는 외부로 전송되지 않고 기기 보안 저장소(Keychain/Keystore)에만 안전하게 보관됩니다.',
                  'Your personal free keys stay encrypted in device secure storage only.',
                ),
                style: AppTypography.caption.copyWith(height: 1.45),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.t('1) NEIS 초·중·고 시간표 무료 키', '1) NEIS K-12 Timetable Key'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _copyUrl(_neisPortalUrl, 'NEIS'),
                    child: Text(l10n.t('발급 주소 복사', 'Copy URL'), style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              TextField(
                controller: _neisKeyCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.t('open.neis.go.kr 무료 인증키 (선택)', 'Optional NEIS API key'),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.t('2) Gemini AI 무료 키 (고급 문장 분석)', '2) Gemini Free API Key (Optional)'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _copyUrl(_geminiStudioUrl, 'Google AI Studio'),
                    child: Text(l10n.t('발급 주소 복사', 'Copy URL'), style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              TextField(
                controller: _geminiKeyCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.t('AIza... (미입력 시 내장 무료 분석기 사용)', 'Optional AIza... key (built-in parser works offline)'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBottomActions(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(appStateProvider);

    if (_step == 0) {
      return SizedBox(
        width: double.infinity,
        height: 48,
        child: FilledButton(
          onPressed: _goToStep2,
          child: Text(
            l10n.t('다음 단계로 →', 'Next →'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    if (_step == 1) {
      return Row(
        children: [
          OutlinedButton(
            onPressed: () => setState(() => _step = 0),
            child: Text(l10n.t('이전', 'Back')),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 48,
              child: state.isGoogleLinked
                  ? FilledButton(
                      onPressed: () => setState(() => _step = 2),
                      child: Text(
                        l10n.t('다음 단계로 →', 'Next →'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    )
                  : FilledButton.tonal(
                      onPressed: () => setState(() => _step = 2),
                      child: Text(
                        l10n.t('나중에 연결하고 계속 →', 'Continue without Google →'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        OutlinedButton(
          onPressed: _isFinishing ? null : () => setState(() => _step = 1),
          child: Text(l10n.t('이전', 'Back')),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: _isFinishing ? null : () => _finishWizard(skipAll: false),
              child: Text(
                l10n.t('ShareCal 시작하기', 'Start ShareCal'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: accent, size: 20),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: accent),
          ),
        ],
      ),
    );
  }
}
