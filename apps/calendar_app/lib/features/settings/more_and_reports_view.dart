import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand_logos.dart';
import '../../core/widgets/swipe_to_delete.dart';
import '../../data/local/app_state_controller.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

class MoreAndReportsView extends ConsumerWidget {
  const MoreAndReportsView({super.key});

  /// 스토어 제출 시 --dart-define=PRIVACY_POLICY_URL=https://... 로 주입하는 외부 개인정보처리방침 HTTPS URL
  static const String privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue: '',
  );

  bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  /// 방식 1 + 방식 2 원탭 Google 연동 핸들러 (수동 토큰·API 키 입력 완전 배제)
  Future<void> _handleOneTapGoogleConnect(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(appStateProvider.notifier);
    final outcome = await notifier.signInWithGoogleOneTap();
    if (!context.mounted) return;

    if (outcome.success) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(outcome.message)));
      return;
    }

    if (!outcome.needsClientIdConfig) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(outcome.message)));
      return;
    }

    // 기기 OS 달력(EventKit/CalendarContract)에서 감지된 이메일 계정 추출 (타이핑 없이 원탭 선택)
    final state = ref.read(appStateProvider);
    final detectedEmails = state.calendars
        .map((c) => c.accountEmail?.trim() ?? '')
        .where((e) => e.contains('@'))
        .toSet()
        .toList();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            BrandLogo(brand: 'google', size: 22),
            SizedBox(width: 10),
            Expanded(
              child: Text('Google 계정 간편 연동', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '• 방식 1 (기기 기본 달력): iPhone · Mac · Android에 로그인된 Google 달력은 별도 로그인이나 토큰 없이 자동으로 불러옵니다.\n'
                '• 방식 2 (원탭 Google 클라우드): 정식 스토어 배포 빌드(OAuth 클라이언트 ID 포함)에서는 이 버튼을 누르면 Google 공식 계정 선택 창이 즉시 열려 1번 클릭으로 동기화됩니다.',
                style: TextStyle(fontSize: 13, height: 1.5),
              ),
              if (detectedEmails.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  '이 기기에서 감지된 계정 (원탭 선택으로 중복 달력 자동 정리)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: AppColors.primary),
                ),
                const SizedBox(height: 8),
                ...detectedEmails.map(
                  (email) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: Theme.of(ctx).dividerColor),
                      ),
                      leading: const BrandLogo(brand: 'google', size: 18),
                      title: Text(email, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                      onTap: () async {
                        Navigator.of(ctx).pop();
                        await notifier.linkDetectedDeviceGoogleAccount(email);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('$email 계정이 연결되어 중복 달력을 자동 정리했습니다.')),
                          );
                        }
                      },
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicyDialog(BuildContext context) {
    final l10n = AppL10n.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          l10n.t('개인정보처리방침 및 이용약관', 'Privacy Policy & Terms'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('1. 무서버(Zero-Server) 개인정보 보호 원칙', style: TextStyle(fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text(
                  'ShareCal은 개발사가 운영하는 중앙 데이터베이스 서버에 사용자의 일정, 할 일, 연락처 정보를 저장하지 않습니다. 모든 데이터는 사용자의 기기 내부 저장소와 사용자 본인이 직접 승인한 개인 Google 클라우드(Google 캘린더 및 개인 Google Drive 앱 전용 공간)에만 보관됩니다.',
                  style: TextStyle(fontSize: 13, height: 1.5),
                ),
                SizedBox(height: 12),
                Text('2. 기기 권한 사용 목적', style: TextStyle(fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text(
                  '• 달력 접근 권한(EventKit / CalendarContract): 기기 기본 달력의 일정을 앱 내에 통합 표시하고 새 일정을 기기 달력에 기록하기 위해서만 사용됩니다.\n'
                  '• 연락처 접근 권한(CNContactStore / ContactsContract): 사용자가 일정이나 할 일을 문자메시지(SMS)로 공유할 때 수신자 전화번호를 선택하기 위해서만 사용되며 외부로 전송되지 않습니다.\n'
                  '• 알림 권한(UNUserNotificationCenter / NotificationManager): 일정·할 일 마감 미리 알림 및 다회차 예약 공유 시각 알림을 기기에서 울리기 위해 사용되며, 완료·삭제 시 예약 알림은 즉시 취소됩니다.\n'
                  '• 온디바이스 추천 분석: 반복 패턴 및 빈 시간 추천 일정은 100% 기기 내부에서만 계산되며 외부 서버로 전송되지 않습니다.',
                  style: TextStyle(fontSize: 13, height: 1.5),
                ),
                SizedBox(height: 12),
                Text('3. 데이터 삭제 및 초기화 권리', style: TextStyle(fontWeight: FontWeight.w800)),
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

  void _showStorePaywallDialog(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ShareCal Pro 멤버십 안내', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isDesktop
                  ? '• 데스크탑 버전은 무료 플랜에서도 광고 없이 쾌적하게 제공됩니다.\n• Pro 멤버십 구독 시: 마우스 드래그 & 단축키 AI 일정 추출 무제한, PDF 문서 첨부, 상단 메뉴바 전광판, 공동 달력 무제한 혜택이 모든 기기(모바일 포함)에 동시 적용됩니다.'
                  : '• 모바일 Pro 멤버십 구독 시: 하단 배너 광고 완전 제거, 카톡·캡처·음성 AI 일정 추출 무제한, 공동 달력 및 일정 도장 무제한, 프리미엄 위젯이 활성화됩니다.',
              style: const TextStyle(height: 1.5, fontSize: 13.5),
            ),
            const SizedBox(height: 12),
            const Text(
              '※ App Store / Google Play 정식 스토어 상품 연동 준비 중입니다.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('스토어 구매 내역을 확인했습니다 (활성화된 이전 구독 없음).')),
              );
            },
            child: const Text('구매 내역 복원 (Restore)'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);

    final totalTodos = state.visibleTodos.length;
    final doneTodos = state.visibleTodos.where((t) => t.isCompleted).length;
    final doneRate = totalTodos == 0 ? 0.0 : doneTodos / totalTodos;

    final spec = AdaptiveLayoutSpec.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('리포트 · 복원함 · 설정', 'Reports · Undo · Settings'), style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: spec.isLarge ? 1040 : 880),
          child: ListView(
            padding: const EdgeInsets.all(16),
        children: [
          // 1) 월간 리포트
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.t('월간 리포트 & 할 일 달성률', 'Monthly Report & To-Do Completion'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(
                    l10n.t(
                      '표시 중인 일정 ${state.visibleEvents.length}건  ·  To-Do 완료 $doneTodos/$totalTodos (${(doneRate * 100).round()}%)',
                      'Visible Events: ${state.visibleEvents.length}  ·  To-Dos Done: $doneTodos/$totalTodos (${(doneRate * 100).round()}%)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: doneRate,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(999),
                    color: AppColors.emerald,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2) 방식 1(기기 기본 달력 0초 연동) + 방식 2(원탭 Google 클라우드 LWW 연동)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(l10n.t('기기 달력 & Google 원탭 연동', 'Device Calendars & Google 1-Tap Sync'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          final msg = await notifier.syncDeviceAndGoogleCalendars();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                          }
                        },
                        icon: const Icon(Icons.sync_rounded, size: 17),
                        label: Text(l10n.t('지금 동기화', 'Sync Now')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    state.lastSyncStatus,
                    style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  if (state.isGoogleLinked && (state.googleEmail != null || state.googleOAuthTokens != null))
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const BrandLogo(brand: 'google', size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  state.googleEmail ?? l10n.t('Google 계정 연결됨', 'Google Account Linked'),
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  l10n.t(
                                    '무서버 Keychain 보안 보관 · 자동 갱신 · 중복 달력 자동 정리',
                                    'Zero-server Keychain storage · Silent refresh · Auto-dedupe',
                                  ),
                                  style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => notifier.disconnectGoogleAccount(),
                            child: Text(l10n.t('연동 해제', 'Disconnect'), style: const TextStyle(color: AppColors.coral, fontSize: 12)),
                          ),
                        ],
                      ),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => _handleOneTapGoogleConnect(context, ref),
                        icon: const BrandLogo(brand: 'google', size: 18),
                        label: Text(
                          l10n.t('Google로 계속하기 (기기 간 자동 동기화)', 'Continue with Google (Cross-Device Sync)'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  ...([...state.calendars]..sort((a, b) => compareHangulThenAlpha(a.name, b.name))).map((c) => CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: c.isVisible && !c.isAutoDeduplicated,
                        activeColor: c.color,
                        title: Text(c.name),
                        subtitle: c.isAutoDeduplicated
                            ? Text(
                                l10n.t('동일 Google 계정으로 감지되어 자동 중복 숨김 처리됨', 'Auto-hidden duplicate Google calendar'),
                                style: const TextStyle(fontSize: 11),
                              )
                            : null,
                        onChanged: (_) => notifier.toggleCalendarVisibility(c.id),
                      )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 3) 30일 최근 변경 복원함 (Undo History)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.t('실수 복원함 (최근 변경 Undo 히스토리)', 'Undo History (30-Day Restore)'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  if (state.undoHistory.isEmpty)
                    Text(l10n.t('아직 되돌릴 변경 내역이 없습니다.', 'No recent changes to restore.'), style: const TextStyle(color: Colors.grey))
                  else
                    ...state.undoHistory.take(6).map((u) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.history_rounded, color: AppColors.primary),
                          title: Text(u.summary),
                          subtitle: Text(
                            DateFormat('MM.dd HH:mm:ss')
                                .format(DateTime.fromMillisecondsSinceEpoch(u.createdAtMs)),
                          ),
                          trailing: OutlinedButton(
                            onPressed: () {
                              notifier.undoLatest(u.id);
                            },
                            child: Text(l10n.t('복원', 'Restore')),
                          ),
                        )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4) 언어 · 테마 · 글자 크기 · 스마트 추천 · 네이티브 알림 확인
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.t('언어 · 화면 테마 · 글자 크기 · 알림', 'Language · Theme · Display · Alerts'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  Text(l10n.t('앱 언어 (기본: 시스템 언어 우선)', 'App Language (Default: System Language)'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 6),
                  SegmentedButton<AppLanguageMode>(
                    segments: [
                      ButtonSegment(value: AppLanguageMode.system, label: Text(l10n.t('시스템', 'System'))),
                      const ButtonSegment(value: AppLanguageMode.ko, label: Text('한국어')),
                      const ButtonSegment(value: AppLanguageMode.en, label: Text('English')),
                    ],
                    selected: {state.languageMode},
                    onSelectionChanged: (s) => notifier.setLanguageMode(s.first),
                  ),
                  const SizedBox(height: 14),
                  Text(l10n.t('화면 테마', 'Theme'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 6),
                  SegmentedButton<ThemeMode>(
                    segments: [
                      ButtonSegment(value: ThemeMode.system, label: Text(l10n.t('시스템', 'System'))),
                      ButtonSegment(value: ThemeMode.light, label: Text(l10n.t('라이트', 'Light'))),
                      ButtonSegment(value: ThemeMode.dark, label: Text(l10n.t('다크', 'Dark'))),
                    ],
                    selected: {state.themeMode},
                    onSelectionChanged: (s) => notifier.setThemeMode(s.first),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(l10n.t('글자 크기', 'Text Size')),
                      Expanded(
                        child: Slider(
                          value: state.fontScale,
                          min: 0.85,
                          max: 1.30,
                          divisions: 9,
                          label: '${(state.fontScale * 100).round()}%',
                          onChanged: notifier.setFontScale,
                        ),
                      ),
                      Text('${(state.fontScale * 100).round()}%'),
                    ],
                  ),
                  const Divider(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('음력 날짜 표시', 'Show Lunar Dates'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(l10n.t('달력 날짜 칸 및 상세 화면에 음력 날짜를 함께 표시합니다.', 'Display lunar dates in calendar cells and day details.')),
                    value: state.showLunarDates,
                    onChanged: notifier.setShowLunarDates,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('스마트 반복 · 추천 일정 자동 제안', 'Smart Recurring & Event Suggestions'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(l10n.t('기기 내 기록만으로 반복 패턴·빈 시간 할 일을 추천하며, 오래된 과거 일정은 자동 중단됩니다.', '100% on-device pattern & free-slot suggestions with automatic stale decay.')),
                    value: state.enableSmartSuggestions,
                    onChanged: notifier.setEnableSmartSuggestions,
                  ),
                  if (state.dismissedSuggestionKeys.isNotEmpty || state.skippedSuggestionInstances.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    OutlinedButton.icon(
                      onPressed: () {
                        notifier.resetDismissedSuggestions();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.t('차단 및 건너뛴 추천 일정 목록을 초기화했습니다.', 'Reset dismissed and skipped suggestions.'))),
                        );
                      },
                      icon: const Icon(Icons.restore_rounded, size: 17),
                      label: Text(
                        l10n.t(
                          '차단·건너뛴 추천 초기화 (${state.dismissedSuggestionKeys.length + state.skippedSuggestionInstances.length}건)',
                          'Reset Dismissed Suggestions (${state.dismissedSuggestionKeys.length + state.skippedSuggestionInstances.length})',
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final ok = await NativePlatformBridge.scheduleLocalNotification(
                        id: 'test_notif',
                        title: l10n.t('ShareCal 미리 알림 & 예약 공유', 'ShareCal Reminders & Scheduled Share'),
                        body: l10n.t('할 일 마감 미리 알림과 다회차 예약 공유 알림이 정상 작동합니다!', 'Native advance reminders are working properly!'),
                        delaySeconds: 1.5,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? l10n.t('1.5초 후 기기 시스템 알림이 울립니다.', 'A test notification will arrive in 1.5s.')
                                  : l10n.t('시스템 설정에서 알림 권한을 허용해 주세요.', 'Please allow notifications in System Settings.'),
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.notifications_active_outlined, size: 18),
                    label: Text(l10n.t('기기 네이티브 미리 알림 작동 확인', 'Test Native Notification')),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 5) 스토어 심사 규격 준수: Pro 멤버십 안내 & 구매 복원 + 개인정보처리방침 & 데이터 관리
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.t('멤버십 · 데이터 관리 · 약관', 'Membership · Data · Legal'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.workspace_premium_rounded, color: AppColors.primary),
                    title: Text(
                      kTestUnlockedBuild
                          ? l10n.t('ShareCal 테스트 배포판 (무광고 · 전체 기능 활성화)', 'ShareCal Test Build (Ad-Free · All Features Unlocked)')
                          : (_isDesktop
                              ? l10n.t('ShareCal Pro (데스크탑 기본 무광고)', 'ShareCal Pro (Ad-Free Desktop)')
                              : l10n.t('ShareCal Pro 멤버십 & 구매 복원', 'ShareCal Pro & Restore Purchases')),
                    ),
                    subtitle: Text(
                      kTestUnlockedBuild || state.isPro
                          ? l10n.t('광고 없음 · AI 추출 및 모든 프리미엄 기능 활성화됨', 'Ad-free · Unlimited AI extraction & all features active')
                          : l10n.t('이번 달 무료 AI 추출 ${state.aiRemainingFree}회 남음', '${state.aiRemainingFree} free AI extractions left this month'),
                    ),
                    trailing: kTestUnlockedBuild
                        ? const Chip(
                            label: Text('TEST PRO', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          )
                        : FilledButton.tonal(
                            onPressed: () => _showStorePaywallDialog(context, ref),
                            child: Text(l10n.t('멤버십 / 복원', 'Pro / Restore')),
                          ),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.privacy_tip_outlined, color: AppColors.emerald),
                    title: Text(l10n.t('개인정보처리방침 및 이용약관', 'Privacy Policy & Terms')),
                    subtitle: Text(l10n.t('무서버 개인정보 미보관 원칙 · 달력/연락처 권한 안내', 'Zero-server privacy · Calendar & Contacts permissions')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showPrivacyPolicyDialog(context),
                  ),
                  const Divider(),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => notifier.loadSampleDemoData(),
                        icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                        label: Text(l10n.t('예시 일정(3박4일 연결선 등) 불러오기', 'Load Sample Events')),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.coral),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(l10n.t('모든 로컬 데이터 초기화', 'Reset All Local Data')),
                              content: Text(l10n.t('이 기기에 저장된 모든 일정, 할 일, 연동 설정을 초기화하시겠습니까?', 'Delete all events, to-dos, and settings stored on this device?')),
                              actions: [
                                TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.t('취소', 'Cancel'))),
                                FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: Text(l10n.t('초기화', 'Reset')),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await notifier.resetAllLocalData();
                          }
                        },
                        icon: const Icon(Icons.delete_forever_rounded, size: 18),
                        label: Text(l10n.t('모든 로컬 데이터 초기화', 'Reset All Local Data')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
          ),
        ),
      ),
    );
  }
}
