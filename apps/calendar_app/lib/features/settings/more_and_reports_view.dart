import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand_logos.dart';
import '../../core/widgets/swipe_to_delete.dart';
import '../../data/local/app_state_controller.dart';
import '../../data/update/app_update_service.dart';
import '../../domain/models/project_tracker_models.dart';
import '../../domain/models/weather_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';
import 'anniversary_report_card.dart';
import 'more_support_dialogs.dart';
import 'visit_counter_report_card.dart';

class MoreAndReportsView extends ConsumerWidget {
  const MoreAndReportsView({super.key});

  /// 스토어 제출 시 --dart-define=PRIVACY_POLICY_URL=https://... 로 주입하는 외부 개인정보처리방침 HTTPS URL
  static const String privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue: '',
  );

  /// 기기 OS 달력(accountEmail + 달력 이름)에서 이메일 주소를 빠짐없이 추출
  List<String> _extractDetectedEmails(AppState state) {
    final regex = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');
    final found = <String>{};
    for (final c in state.calendars) {
      for (final raw in [c.accountEmail ?? '', c.name]) {
        for (final m in regex.allMatches(raw)) {
          final email = m.group(0)?.trim();
          if (email != null && email.isNotEmpty) found.add(email);
        }
      }
    }
    return found.toList()..sort();
  }

  /// 기기 기본 달력에서 현재 연동 중인 소스 요약(예: Google, iCloud 등)
  List<String> _extractDeviceSources(AppState state) {
    final sources = <String>{};
    for (final c in state.calendars) {
      if (!c.id.startsWith('ek_')) continue;
      final src = (c.accountEmail ?? '').trim();
      if (src.isNotEmpty) sources.add(src);
    }
    return sources.toList()..sort();
  }

  /// 방식 1 + 방식 2 원탭 Google 연동 핸들러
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

    final state = ref.read(appStateProvider);
    final detectedEmails = _extractDetectedEmails(state);
    final deviceSources = _extractDeviceSources(state);
    final manualEmailCtrl = TextEditingController(
      text: detectedEmails.isNotEmpty ? detectedEmails.first : '',
    );

    try {
      await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            BrandLogo(brand: 'google', size: 22),
            SizedBox(width: 10),
            Expanded(
              child: Text('Google 계정 연결', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (deviceSources.isNotEmpty || detectedEmails.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldSoft.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.emerald.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '✓ 이 기기에서 이미 자동 연동 중인 달력 계정',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: AppColors.emerald),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          detectedEmails.isNotEmpty
                              ? detectedEmails.join(', ')
                              : '감지된 OS 달력 소스: ${deviceSources.join(', ')}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                const Text(
                  '• 방식 1 (기기 기본 달력): Mac · iPhone · Android에 로그인된 Google 달력은 별도 로그인 없이 이미 자동으로 불러오고 있습니다.\n'
                  '• 방식 2 (원탭 Google 클라우드): 정식 스토어 배포 빌드(macOS/iOS OAuth 클라이언트 ID 포함)에서 Google 공식 계정 선택 창이 열립니다.',
                  style: TextStyle(fontSize: 12.5, height: 1.5),
                ),
                if (detectedEmails.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    '감지된 계정으로 바로 표시 연결 (원탭)',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: AppColors.primary),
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
                              SnackBar(content: Text('$email 계정이 연결되었습니다.')),
                            );
                          }
                        },
                      ),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 14),
                  TextField(
                    controller: manualEmailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: '사용 중인 Google 이메일 주소 (연동 표시용)',
                      hintText: 'example@gmail.com',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          if (detectedEmails.isEmpty)
            FilledButton(
              onPressed: () async {
                final email = manualEmailCtrl.text.trim();
                if (!email.contains('@')) return;
                Navigator.of(ctx).pop();
                await notifier.linkDetectedDeviceGoogleAccount(email);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('$email 계정이 연결되었습니다.')),
                  );
                }
              },
              child: const Text('이메일 연결'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
    } finally {
      manualEmailCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);

    final totalTodos = state.visibleTodos.length;
    final doneTodos = state.visibleTodos.where((t) => t.isCompleted).length;
    final doneRate = totalTodos == 0 ? 0.0 : doneTodos / totalTodos;

    // 최근 7일 / 30일 포모도로 누적 집중 시간 + 활성 프로젝트 달성률 계산
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    int focus7d = 0;
    int focus30d = 0;
    for (int i = 0; i < 30; i++) {
      final d = DateTime(today.year, today.month, today.day - i);
      int daySum = 0;
      for (final proj in state.trackerProjects) {
        daySum += proj.totalFocusMinutesOn(referenceDate: d);
      }
      focus30d += daySum;
      if (i < 7) focus7d += daySum;
    }
    final activeProjects = state.trackerProjects.where((p) => !p.isArchived).toList();
    final plannedFixedExpenseWon = state.visibleTodos
        .where((t) => !t.isCompleted)
        .fold<int>(0, (sum, t) => sum + (t.amountWon ?? 0));

    final spec = AdaptiveLayoutSpec.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('리포트 · 설정', 'Reports & Settings'), style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: spec.isLarge ? 1040 : 880),
          child: ListView(
            padding: const EdgeInsets.all(16),
        children: [
          // 1) 통합 월간 리포트 (일정 · 할 일 · 포모도로 집중 시간 · 프로젝트 달성률)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.t('통합 리포트 · 할 일 & 집중 달성률', 'Unified Report · To-Do & Focus Progress'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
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
                  if (activeProjects.isNotEmpty || focus30d > 0 || plannedFixedExpenseWon > 0) ...[
                    const Divider(height: 22),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        if (focus30d > 0 || activeProjects.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '⏱ ${l10n.t('최근 7일 집중', '7d Focus')}: ${formatFocusMinutesKo(focus7d)}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primary),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.emeraldSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${l10n.t('최근 30일 집중', '30d Focus')}: ${formatFocusMinutesKo(focus30d)}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.emerald),
                            ),
                          ),
                        ],
                        if (plannedFixedExpenseWon > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.amberSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${l10n.t('예정 고정 지출', 'Planned Fixed')}: ${NumberFormat('#,###').format(plannedFixedExpenseWon)}원',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.amberDark),
                            ),
                          ),
                      ],
                    ),
                    if (activeProjects.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      ...activeProjects.take(4).map((proj) {
                        final pRate = proj.overallProgress(referenceDate: today);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(proj.category.icon, size: 14, color: AppColors.primary),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${proj.title} (${proj.dDayLabel(referenceDate: today)})',
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    '${(pRate * 100).round()}%',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              LinearProgressIndicator(
                                value: pRate,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(999),
                                color: AppColors.primary,
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const VisitCounterReportCard(),
          const AnniversaryReportCard(),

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
                        child: Text(l10n.t('기기 달력 & Google 원탭 연동', 'Device Calendars & Google 1-Tap Sync'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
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
                    Builder(
                      builder: (ctx) {
                        final isDark = Theme.of(ctx).brightness == Brightness.dark;
                        final hasOAuth = state.googleOAuthTokens != null &&
                            state.googleOAuthTokens!.accessToken.isNotEmpty;
                        final needsTasksReauth = state.lastSyncStatus.contains('재연결') ||
                            state.lastSyncStatus.contains('다시 로그인') ||
                            state.lastSyncStatus.contains('Tasks API') ||
                            state.lastSyncStatus.contains('Tasks 조회 실패');

                        Widget statusPill({
                          required String label,
                          required Color fg,
                          required Color bg,
                          VoidCallback? onTap,
                        }) {
                          final pill = Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: fg.withValues(alpha: 0.35)),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: fg,
                              ),
                            ),
                          );
                          return onTap != null
                              ? InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: onTap,
                                  child: pill,
                                )
                              : pill;
                        }

                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.darkPrimarySoft.withValues(alpha: 0.45)
                                : AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: (isDark ? AppColors.darkPrimary : AppColors.primary)
                                  .withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const BrandLogo(brand: 'google', size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          state.googleEmail ?? l10n.t('Google 계정 연결됨', 'Google Account Linked'),
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          hasOAuth
                                              ? l10n.t(
                                                  '편집 후 5초 자동 동기화 · 앱 복귀 시 최신 유지',
                                                  'Auto-sync 5s after edits · Syncs on resume',
                                                )
                                              : l10n.t(
                                                  '기기 OS 달력 연동 중 · 중복 달력 자동 정리',
                                                  'Device OS calendar active · Auto-dedupe',
                                                ),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isDark ? AppColors.darkPrimaryLight : AppColors.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => notifier.disconnectGoogleAccount(),
                                    child: Text(
                                      l10n.t('연동 해제', 'Disconnect'),
                                      style: const TextStyle(color: AppColors.coral, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  statusPill(
                                    label: l10n.t('캘린더 ON', 'Calendar ON'),
                                    fg: isDark ? const Color(0xFF6EE7B7) : AppColors.emerald,
                                    bg: isDark
                                        ? AppColors.emerald.withValues(alpha: 0.2)
                                        : AppColors.emeraldSoft,
                                  ),
                                  statusPill(
                                    label: hasOAuth
                                        ? l10n.t('Drive 동기화', 'Drive Sync')
                                        : l10n.t('Drive 대기 (탭해 로그인)', 'Drive Standby'),
                                    fg: hasOAuth
                                        ? (isDark ? AppColors.darkPrimaryLight : AppColors.primary)
                                        : Theme.of(ctx).hintColor,
                                    bg: hasOAuth
                                        ? (isDark
                                            ? AppColors.darkPrimary.withValues(alpha: 0.2)
                                            : Colors.white.withValues(alpha: 0.85))
                                        : Theme.of(ctx).colorScheme.surfaceContainerHighest,
                                    onTap: hasOAuth ? null : () => _handleOneTapGoogleConnect(context, ref),
                                  ),
                                  if (hasOAuth && needsTasksReauth)
                                    statusPill(
                                      label: l10n.t('Tasks 재연결 필요', 'Reconnect Tasks'),
                                      fg: isDark ? const Color(0xFFFCD34D) : AppColors.amberDark,
                                      bg: isDark
                                          ? AppColors.amber.withValues(alpha: 0.2)
                                          : const Color(0xFFFEF3C7),
                                      onTap: () => _handleOneTapGoogleConnect(context, ref),
                                    )
                                  else
                                    statusPill(
                                      label: hasOAuth
                                          ? l10n.t('Tasks 연동됨', 'Tasks Synced')
                                          : l10n.t('Tasks 대기 (탭해 로그인)', 'Tasks Standby'),
                                      fg: hasOAuth
                                          ? (isDark ? const Color(0xFF6EE7B7) : AppColors.emerald)
                                          : Theme.of(ctx).hintColor,
                                      bg: hasOAuth
                                          ? (isDark
                                              ? AppColors.emerald.withValues(alpha: 0.2)
                                              : AppColors.emeraldSoft)
                                          : Theme.of(ctx).colorScheme.surfaceContainerHighest,
                                      onTap: hasOAuth ? null : () => _handleOneTapGoogleConnect(context, ref),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    )
                  else ...[
                    Builder(
                      builder: (ctx) {
                        final detectedEmails = _extractDetectedEmails(state);
                        final deviceSources = _extractDeviceSources(state);
                        if (detectedEmails.isEmpty && deviceSources.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        return Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.emeraldSoft.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.emerald.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_outline_rounded, size: 16, color: AppColors.emerald),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  detectedEmails.isNotEmpty
                                      ? l10n.t(
                                          '기기 달력 자동 연동 중: ${detectedEmails.join(', ')}',
                                          'Device calendar synced: ${detectedEmails.join(', ')}',
                                        )
                                      : l10n.t(
                                          '기기 기본 달력 자동 연동 중 (${deviceSources.join(', ')})',
                                          'Device calendar synced (${deviceSources.join(', ')})',
                                        ),
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.emerald),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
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
                  ],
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

          // 3) 언어 · 테마 · 글자 크기 · 스마트 추천 · 네이티브 알림 확인
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.t('언어 · 화면 테마 · 글자 크기 · 알림', 'Language · Theme · Display · Alerts'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Text(l10n.t('앱 언어 (기본: 시스템 언어 우선)', 'App Language (Default: System Language)'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 6),
                  SegmentedButton<AppLanguageMode>(
                    showSelectedIcon: false,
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
                    showSelectedIcon: false,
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
                    title: Text(l10n.t('달력에 날씨 표시', 'Show Weather on Calendar'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      l10n.t(
                        '월간 셀 배경 워시와 주간·일간 날씨 정보를 표시합니다. (기본 OFF · MET Norway)',
                        'Show subtle weather washes in month view and weather info in week/day views.',
                      ),
                    ),
                    value: state.weatherSettings.enabled,
                    onChanged: (v) => notifier.updateWeatherSettings(
                      state.weatherSettings.copyWith(enabled: v),
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: state.weatherSettings.enabled
                        ? Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Theme.of(context).dividerColor),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    SizedBox(
                                      height: 36,
                                      child: SegmentedButton<bool>(
                                        showSelectedIcon: false,
                                        style: AppButtonStyles.toolbarSegmented,
                                        segments: [
                                          ButtonSegment(
                                            value: false,
                                            label: Text(l10n.t('도시 선택', 'City')),
                                          ),
                                          ButtonSegment(
                                            value: true,
                                            label: Text(l10n.t('현재 위치', 'Location')),
                                          ),
                                        ],
                                        selected: {state.weatherSettings.useCurrentLocation},
                                        onSelectionChanged: (s) => notifier.updateWeatherSettings(
                                          state.weatherSettings.copyWith(useCurrentLocation: s.first),
                                        ),
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      style: AppButtonStyles.toolbarOutlined,
                                      onPressed: () => notifier.refreshWeatherForecast(force: true),
                                      icon: const Icon(Icons.refresh_rounded, size: 15),
                                      label: Text(l10n.t('날씨 새로고침', 'Refresh')),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                DropdownButtonFormField<String>(
                                  borderRadius: AppRadius.dropdownBorder,
                                  isExpanded: true,
                                  initialValue: findWeatherCityPreset(state.weatherSettings.cityId).id,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    labelText: state.weatherSettings.useCurrentLocation
                                        ? l10n.t('기본 폴백 도시 (위치 미허용 시)', 'Fallback City')
                                        : l10n.t('표시할 도시 선택', 'Select City'),
                                  ),
                                  items: kWeatherCityPresets
                                      .map(
                                        (c) => DropdownMenuItem<String>(
                                          value: c.id,
                                          child: Text(l10n.t(c.nameKo, c.nameEn)),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      notifier.updateWeatherSettings(
                                        state.weatherSettings.copyWith(cityId: v),
                                      );
                                    }
                                  },
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  l10n.t('표시할 날씨 정보 선택', 'Weather Details to Display'),
                                  style: AppTypography.caption.copyWith(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    FilterChip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(l10n.t('월간 셀 배경', 'Month Cell Tint')),
                                      selected: state.weatherSettings.showMonthBackground,
                                      onSelected: (v) => notifier.updateWeatherSettings(
                                        state.weatherSettings.copyWith(showMonthBackground: v),
                                      ),
                                    ),
                                    FilterChip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(l10n.t('기온 (현재·최고/최저)', 'Temperature')),
                                      selected: state.weatherSettings.showTemperature,
                                      onSelected: (v) => notifier.updateWeatherSettings(
                                        state.weatherSettings.copyWith(showTemperature: v),
                                      ),
                                    ),
                                    FilterChip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(l10n.t('습도 (%)', 'Humidity')),
                                      selected: state.weatherSettings.showHumidity,
                                      onSelected: (v) => notifier.updateWeatherSettings(
                                        state.weatherSettings.copyWith(showHumidity: v),
                                      ),
                                    ),
                                    FilterChip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(l10n.t('예상 강우·강설량', 'Rain / Snow')),
                                      selected: state.weatherSettings.showPrecipitation,
                                      onSelected: (v) => notifier.updateWeatherSettings(
                                        state.weatherSettings.copyWith(showPrecipitation: v),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${l10n.t('현재 표시 지역', 'Location')}: ${state.weatherLocationLabel} · Data from MET Norway (CC BY 4.0)'
                                  '${state.weatherStatusNote != null ? '\n${state.weatherStatusNote}' : ''}',
                                  style: AppTypography.caption.copyWith(
                                    fontSize: 11,
                                    color: Theme.of(context).hintColor,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('스마트 반복 · 추천 일정 자동 제안', 'Smart Recurring & Event Suggestions'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(l10n.t('기기 내 기록만으로 반복 패턴·빈 시간 할 일을 추천하며, 오래된 과거 일정은 자동 중단됩니다.', '100% on-device pattern & free-slot suggestions with automatic stale decay.')),
                    value: state.enableSmartSuggestions,
                    onChanged: notifier.setEnableSmartSuggestions,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('학교 · 가족 시간표 탭 사용', 'Enable School & Family Timetable Tab'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      l10n.t(
                        '초·중·고·대학생 및 학부모용 독립 시간표 탭을 활성화합니다. (과거 학기 보관 · 다자녀 빈 시간 찾기)',
                        'Show the dedicated Timetable tab for students and parents (past archive & multi-child overlay).',
                      ),
                    ),
                    value: state.enableTimetableTab,
                    onChanged: (v) {
                      notifier.setEnableTimetableTab(v);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            v
                                ? l10n.t('시간표 탭이 활성화되었습니다. 메인 메뉴에서 시간표를 확인하세요.', 'Timetable tab enabled.')
                                : l10n.t('시간표 탭이 숨겨졌습니다. 언제든 더보기에서 다시 켤 수 있습니다.', 'Timetable tab hidden. Re-enable anytime in More.'),
                          ),
                        ),
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('교대 · 유연 근무표 탭 사용', 'Enable Shift Schedule Tab'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      l10n.t(
                        '주/월별 교대·유연 근무를 도장으로 찍고, 식사·휴게시간 공제 및 근로기준법 기준 주간·연장·심야시간과 예상 수당을 월별 집계합니다.',
                        'Track variable shift schedules with 1-tap stamps, meal/break deduction, and monthly labor-hour & pay summaries.',
                      ),
                    ),
                    value: state.enableShiftTab,
                    onChanged: (v) {
                      notifier.setEnableShiftTab(v);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            v
                                ? l10n.t('근무표 탭이 활성화되었습니다. 메인 메뉴에서 확인하세요.', 'Shift Schedule tab enabled.')
                                : l10n.t('근무표 탭이 숨겨졌습니다. 언제든 더보기에서 다시 켤 수 있습니다.', 'Shift Schedule tab hidden.'),
                          ),
                        ),
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('기념일 전용 탭 사용', 'Enable Dedicated Anniversary Tab'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      l10n.t(
                        '기념일만 따로 모아 시작 시기 기준 N주년·D-Day를 보고, 카드를 접었다 펼쳐 식사·선물 추억 메모를 관리합니다.',
                        'Dedicated tab for anniversaries with N-th year milestones, D-Day countdown, and collapsible meal & gift logs.',
                      ),
                    ),
                    value: state.enableAnniversaryTab,
                    onChanged: (v) {
                      notifier.setEnableAnniversaryTab(v);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            v
                                ? l10n.t('기념일 전용 탭이 활성화되었습니다. 메인 메뉴에서 확인하세요.', 'Anniversary tab enabled.')
                                : l10n.t('기념일 전용 탭이 숨겨졌습니다. 언제든 더보기에서 다시 켤 수 있습니다.', 'Anniversary tab hidden.'),
                          ),
                        ),
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('가족 · 팀 공동 달력 탭 사용', 'Enable Shared Calendars Tab'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      l10n.t(
                        '가족·팀과 함께 보는 공동 달력 탭을 표시합니다. 개인 일정만 사용한다면 꺼서 메뉴를 더 단순하게 유지할 수 있습니다.',
                        'Show the Shared Calendars tab for family/team calendars. Turn off for a simpler solo layout.',
                      ),
                    ),
                    value: state.enableSharedCalendarsTab,
                    onChanged: (v) {
                      notifier.setEnableSharedCalendarsTab(v);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            v
                                ? l10n.t('공동 달력 탭이 활성화되었습니다.', 'Shared Calendars tab enabled.')
                                : l10n.t('공동 달력 탭이 숨겨졌습니다. 언제든 더보기에서 다시 켤 수 있습니다.', 'Shared Calendars tab hidden.'),
                          ),
                        ),
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('학습 · 루틴 프로젝트 트래커 탭 사용', 'Enable Study & Routine Project Tracker Tab'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      l10n.t(
                        '날짜 기준 공부·운동·독서·업무 루틴 달성 여부를 3단계(☑/△/☐)로 관리하는 독립 탭을 활성화합니다.',
                        'Show the dedicated date-based Project & Habit Tracker tab with 3-state progress checkboxes.',
                      ),
                    ),
                    value: state.enableTrackerTab,
                    onChanged: (v) {
                      notifier.setEnableTrackerTab(v);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            v
                                ? l10n.t('프로젝트 트래커 탭이 활성화되었습니다. 메인 메뉴에서 확인하세요.', 'Project Tracker tab enabled.')
                                : l10n.t('프로젝트 트래커 탭이 숨겨졌습니다. 언제든 더보기에서 다시 켤 수 있습니다.', 'Project Tracker tab hidden. Re-enable anytime in More.'),
                          ),
                        ),
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('쇼핑 · 장보기 리스트 사용', 'Enable Shopping & Grocery List'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      l10n.t(
                        '할 일 탭 상단에 가벼운 쇼핑 리스트(장보기·문구·교재·의류·온라인 + 자주 사는 물건 1탭 담기)를 표시합니다.',
                        'Show a lightweight shopping & grocery checklist inside the To-Do tab.',
                      ),
                    ),
                    value: state.enableShoppingList,
                    onChanged: (v) {
                      notifier.setEnableShoppingList(v);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            v
                                ? l10n.t('쇼핑 리스트가 활성화되었습니다. 할 일 탭 상단에서 전환해 사용하세요.', 'Shopping list enabled in To-Do tab.')
                                : l10n.t('쇼핑 리스트가 숨겨졌습니다. 언제든 더보기에서 다시 켤 수 있습니다.', 'Shopping list hidden.'),
                          ),
                        ),
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('방문 카운터 사용', 'Enable Place Visit Counter'), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      l10n.t(
                        '커피숍·외식·운동 등을 1탭(+1)으로 기록하고 주·월·연 방문 통계와 추정 소비를 그래프로 확인합니다.',
                        '1-tap daily visit counter with weekly, monthly, and yearly graph statistics.',
                      ),
                    ),
                    value: state.enableVisitCounter,
                    onChanged: (v) {
                      notifier.setEnableVisitCounter(v);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            v
                                ? l10n.t('방문 카운터가 활성화되었습니다. 달력 상단 바에서 1탭으로 기록하세요.', 'Visit counter enabled on Calendar.')
                                : l10n.t('방문 카운터가 숨겨졌습니다.', 'Visit counter hidden.'),
                          ),
                        ),
                      );
                    },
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
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('매일 아침 오늘의 브리핑 알림', 'Daily Morning Briefing Alert'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      l10n.t(
                        '지정한 시각(${state.morningBriefingTime})에 오늘 일정·마감 할 일·준비물·프로젝트 D-Day를 1줄로 요약해 알려드립니다.',
                        'Daily summary notification at ${state.morningBriefingTime} for events, to-dos, supplies, and D-Day.',
                      ),
                    ),
                    value: state.enableMorningBriefing,
                    onChanged: notifier.setEnableMorningBriefing,
                  ),
                  if (state.enableMorningBriefing)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final parts = state.morningBriefingTime.split(':');
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: TimeOfDay(
                                  hour: int.tryParse(parts.isNotEmpty ? parts[0] : '8') ?? 8,
                                  minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
                                ),
                              );
                              if (picked != null) {
                                final hhmm =
                                    '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                                notifier.setMorningBriefingTime(hhmm);
                              }
                            },
                            icon: const Icon(Icons.schedule_rounded, size: 17),
                            label: Text('${l10n.t('브리핑 시각', 'Time')}: ${state.morningBriefingTime}'),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () async {
                              await notifier.scheduleMorningBriefingNotification(testImmediately: true);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('미리보기: ${notifier.buildMorningBriefingBody()}')),
                                );
                              }
                            },
                            icon: const Icon(Icons.notifications_active_rounded, size: 16),
                            label: Text(l10n.t('지금 브리핑 테스트', 'Preview Briefing')),
                          ),
                        ],
                      ),
                    ),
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

          // 5) 100% 무료·무광고 안내 & 개발자 응원하기(Tip Jar) + 초기 설정 마법사 + 개인정보처리방침 & 데이터 관리
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.t('응원 · 초기 설정 · 데이터 관리', 'Support · Setup · Data'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.local_cafe_outlined, color: AppColors.primary),
                    title: Text(l10n.t('개발자 응원하기 (Tip Jar)', 'Support the Developer (Tip Jar)')),
                    subtitle: Text(
                      l10n.t(
                        '모든 기능 100% 무료·무광고 · 커피 한 잔으로 앱 유지를 응원해 주세요',
                        '100% free & ad-free · Optional tip to support ongoing updates',
                      ),
                    ),
                    trailing: FilledButton.tonal(
                      style: AppButtonStyles.toolbarFilled,
                      onPressed: () => showMoreTipJarDialog(context),
                      child: Text(l10n.t('응원하기', 'Tip Jar')),
                    ),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.rate_review_outlined, color: AppColors.primary),
                    title: Text(l10n.t('피드백 보내기 (기능 제안 · 버그 제보)', 'Send Feedback & Ideas')),
                    subtitle: Text(
                      l10n.t(
                        '개선 아이디어나 불편한 점을 개발자에게 직접 전달해 주세요',
                        'Share feature ideas, UX suggestions, or bugs directly',
                      ),
                    ),
                    trailing: FilledButton.tonal(
                      style: AppButtonStyles.toolbarFilled,
                      onPressed: () => showMoreFeedbackDialog(context),
                      child: Text(l10n.t('의견 보내기', 'Feedback')),
                    ),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.tune_rounded, color: AppColors.primary),
                    title: Text(l10n.t('초기 설정 마법사 다시 열기', 'Reopen Setup Wizard')),
                    subtitle: Text(
                      l10n.t(
                        '생활 패턴 프리셋 · Google 연동 · 편의 기능을 3단계로 한 번에 설정',
                        '3-step lifestyle, Google sync & preference setup',
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: notifier.reopenOnboardingWizard,
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.vpn_key_outlined, color: AppColors.primary),
                    title: Text(l10n.t('선택 무료 API 키 설정 (NEIS · Gemini)', 'Optional Free API Keys (NEIS · Gemini)')),
                    subtitle: Text(
                      (state.geminiApiKey != null && state.geminiApiKey!.isNotEmpty)
                          ? l10n.t('Gemini 키 저장됨 · 기기 보안 저장소에 안전 보관', 'Gemini key saved securely on device')
                          : l10n.t('학교 시간표(NEIS) · 고급 AI(Gemini) 개인 무료 키 관리', 'Manage personal free NEIS / Gemini keys'),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showMoreOptionalApiKeysDialog(context, ref),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.system_update_alt_rounded, color: AppColors.primary),
                    title: Text(l10n.t('앱 버전 및 업데이트 확인', 'App Version & Updates')),
                    subtitle: Text(
                      AppUpdateService.isSelfUpdateEnabled
                          ? l10n.t(
                              'ShareCal ${AppUpdateService.currentVersionDisplay} · GitHub Releases 자동 확인',
                              'ShareCal ${AppUpdateService.currentVersionDisplay} · GitHub Releases',
                            )
                          : 'ShareCal ${AppUpdateService.currentVersionDisplay}',
                    ),
                    trailing: AppUpdateService.isSelfUpdateEnabled
                        ? FilledButton.tonal(
                            style: AppButtonStyles.toolbarFilled,
                            onPressed: () => checkAndShowAppUpdateDialog(context),
                            child: Text(l10n.t('업데이트 확인', 'Check Update')),
                          )
                        : null,
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.privacy_tip_outlined, color: AppColors.emerald),
                    title: Text(l10n.t('개인정보처리방침 및 이용약관', 'Privacy Policy & Terms')),
                    subtitle: Text(l10n.t('무서버 개인정보 미보관 원칙 · 달력/연락처 권한 안내', 'Zero-server privacy · Calendar & Contacts permissions')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showMorePrivacyPolicyDialog(context, privacyPolicyUrl: privacyPolicyUrl),
                  ),
                  const Divider(),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(top: 6, bottom: 4),
                    shape: const Border(),
                    collapsedShape: const Border(),
                    leading: const Icon(Icons.storage_rounded, color: AppColors.primary),
                    title: Text(
                      l10n.t('데이터 백업 · 가져오기 · 고급 관리', 'Backup, Import & Advanced'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    subtitle: Text(
                      l10n.t('.ics 일정 · 전체 JSON 백업/복원 · 예시 데이터 · 초기화', '.ics, Full JSON backup/restore, samples & reset'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final ics = notifier.exportEventsIcs();
                          await Clipboard.setData(ClipboardData(text: ics));
                          await NativePlatformBridge.openNativeShareSheet(ics);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.t('표준 .ics 일정이 복사/공유되었습니다.', 'Standard .ics exported.'))),
                            );
                          }
                        },
                        icon: const Icon(Icons.file_upload_outlined, size: 17),
                        label: Text(l10n.t('.ics 일정 내보내기', 'Export .ics')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => openMoreImportTextDialog(
                          context,
                          title: l10n.t('.ics 일정 가져오기', 'Import .ics Events'),
                          hint: 'BEGIN:VCALENDAR\nBEGIN:VEVENT\nSUMMARY:...\nEND:VEVENT\nEND:VCALENDAR',
                          buttonLabel: l10n.t('일정 가져오기', 'Import'),
                          onImport: (raw) {
                            final count = notifier.importEventsFromIcs(raw);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  count > 0
                                      ? l10n.t('$count건의 .ics 일정을 가져왔습니다.', 'Imported $count .ics events.')
                                      : l10n.t('가져올 수 있는 VEVENT가 없습니다.', 'No valid VEVENT found.'),
                                ),
                              ),
                            );
                          },
                        ),
                        icon: const Icon(Icons.file_download_outlined, size: 17),
                        label: Text(l10n.t('.ics 일정 가져오기', 'Import .ics')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final jsonStr = notifier.exportFullBackupJson();
                          await Clipboard.setData(ClipboardData(text: jsonStr));
                          await NativePlatformBridge.openNativeShareSheet(jsonStr);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.t('전체 데이터 JSON 백업이 복사/공유되었습니다.', 'Full JSON backup exported.'))),
                            );
                          }
                        },
                        icon: const Icon(Icons.backup_outlined, size: 17),
                        label: Text(l10n.t('전체 JSON 백업', 'Export JSON Backup')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => openMoreImportTextDialog(
                          context,
                          title: l10n.t('전체 JSON 백업 복원', 'Restore JSON Backup'),
                          hint: l10n.t('백업한 ShareCal JSON 텍스트를 붙여넣으세요.', 'Paste ShareCal backup JSON here.'),
                          buttonLabel: l10n.t('복원하기', 'Restore'),
                          onImport: (raw) {
                            final ok = notifier.importFullBackupJson(raw);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? l10n.t('백업 데이터가 기존 기록과 안전하게 병합 복원되었습니다.', 'Backup restored and merged cleanly.')
                                      : l10n.t('올바른 ShareCal JSON 백업 형식이 아닙니다.', 'Invalid ShareCal JSON backup.'),
                                ),
                              ),
                            );
                          },
                        ),
                        icon: const Icon(Icons.restore_page_outlined, size: 17),
                        label: Text(l10n.t('JSON 백업 복원', 'Restore JSON')),
                      ),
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
                                  style: AppButtonStyles.dangerFilled,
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
