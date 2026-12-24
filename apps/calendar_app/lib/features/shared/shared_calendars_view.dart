import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/calendar_stickers.dart';
import '../../core/widgets/swipe_to_delete.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/calendar_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';
import '../calendar/event_editor_dialog.dart';
import '../share_and_maps/smart_share_sheet.dart';

String _roleLabel(SharedCalendarRole role, AppL10n l10n) {
  switch (role) {
    case SharedCalendarRole.owner:
      return l10n.t('관리자', 'Owner');
    case SharedCalendarRole.writer:
      return l10n.t('편집 가능', 'Can Edit');
    case SharedCalendarRole.reader:
      return l10n.t('보기 전용', 'View Only');
  }
}

/// 가족 · 커플 · 팀 공동 달력 메인 목록 탭
class SharedCalendarsView extends ConsumerWidget {
  const SharedCalendarsView({super.key});

  Future<void> _showCreateSharedCalendarDialog(BuildContext context, WidgetRef ref) async {
    final l10n = AppL10n.of(context);
    final nameCtrl = TextEditingController();
    final inviteEmailCtrl = TextEditingController();
    int pickedColor = AppColors.emerald.toARGB32();
    SharedCalendarRole initialRole = SharedCalendarRole.writer;

    final palette = [
      AppColors.emerald.toARGB32(),
      AppColors.primary.toARGB32(),
      AppColors.coral.toARGB32(),
      AppColors.sky.toARGB32(),
      AppColors.amber.toARGB32(),
      AppColors.violet.toARGB32(),
    ];

    String? createdId;
    try {
    createdId = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(
            l10n.t('새 공동 달력 만들기', 'New Shared Calendar'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: l10n.t('공동 달력 이름', 'Calendar Name'),
                      hintText: l10n.t('예: 우리 가족 달력, 커플 일정, 마케팅팀', 'e.g. Family, Couple, Team'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.t('달력 색상', 'Calendar Color'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    children: palette.map((c) {
                      final sel = pickedColor == c;
                      return GestureDetector(
                        onTap: () => setModalState(() => pickedColor = c),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: sel ? Border.all(color: Colors.black87, width: 2.5) : null,
                          ),
                          child: sel ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: inviteEmailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: l10n.t('초대할 멤버 Google 이메일 (선택)', 'Invite Member Email (Optional)'),
                      hintText: 'member@gmail.com',
                      prefixIcon: const Icon(Icons.mail_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<SharedCalendarRole>(
                    borderRadius: AppRadius.dropdownBorder,
                    isExpanded: true,
                    initialValue: initialRole,
                    decoration: InputDecoration(labelText: l10n.t('초대 멤버 기본 권한', 'Default Permission')),
                    items: [
                      DropdownMenuItem(
                        value: SharedCalendarRole.writer,
                        child: Text(l10n.t('편집 가능 (일정 추가·수정·삭제)', 'Can Edit (Add/Edit/Delete)')),
                      ),
                      DropdownMenuItem(
                        value: SharedCalendarRole.reader,
                        child: Text(l10n.t('보기 전용 (일정 조회만 가능)', 'View Only (Read-Only)')),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => initialRole = v);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.t('취소', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                final email = inviteEmailCtrl.text.trim();
                final initialMembers = email.contains('@')
                    ? [
                        SharedCalendarMember(
                          email: email,
                          displayName: email.split('@').first,
                          role: initialRole,
                          invitedAtMs: DateTime.now().millisecondsSinceEpoch,
                        ),
                      ]
                    : const <SharedCalendarMember>[];
                final id = ref.read(appStateProvider.notifier).createSharedCalendar(
                      name: nameCtrl.text,
                      colorValue: pickedColor,
                      initialMembers: initialMembers,
                    );
                Navigator.of(ctx).pop(id);
              },
              child: Text(l10n.t('만들기', 'Create')),
            ),
          ],
        ),
      ),
    );
    } finally {
      nameCtrl.dispose();
      inviteEmailCtrl.dispose();
    }

    final targetId = createdId;
    if (targetId != null && targetId.isNotEmpty && context.mounted) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SharedCalendarDetailPage(calendarId: targetId),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final l10n = AppL10n.of(context);
    final spec = AdaptiveLayoutSpec.of(context);
    final sharedCals = state.calendars
        .where((c) => c.sourceType == CalendarSourceType.googleShared)
        .toList()
      ..sort((a, b) => compareHangulThenAlpha(a.name, b.name));

    Widget buildCalCard(AppCalendar cal) {
      final count = state.events.where((e) => !e.isDeleted && e.calendarId == cal.id).length;
      final todoCount = state.todos.where((t) => !t.isDeleted && t.calendarId == cal.id).length;
      final memberCount = cal.members.isEmpty ? 1 : cal.members.length;
      return Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SharedCalendarDetailPage(calendarId: cal.id),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: cal.color.withValues(alpha: 0.16),
                  child: Icon(Icons.groups_rounded, color: cal.color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              cal.name,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: cal.color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              l10n.t('멤버 $memberCount명', '$memberCount members'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: cal.color,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.t(
                          '공유 일정 $count건 · 공동 할 일 $todoCount건',
                          '$count shared events · $todoCount shared to-dos',
                        ),
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.t('가족 · 커플 · 팀 공동 달력', 'Family · Couple · Team Shared Calendars'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          FilledButton.tonalIcon(
            style: AppButtonStyles.toolbarFilled,
            onPressed: () => _showCreateSharedCalendarDialog(context, ref),
            icon: const Icon(Icons.group_add_rounded, size: 16),
            label: Text(l10n.t('새 공동 달력', 'New Shared')),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final useTwoColumns =
              spec.orientation == Orientation.landscape &&
              constraints.maxWidth >= 780 &&
              sharedCals.length > 1;
          final maxContainerWidth = spec.isLarge ? 1040.0 : 880.0;

          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxContainerWidth),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (!state.isGoogleLinked)
                    Container(
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.amberSoft,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.amber),
                      ),
                      child: Text(
                        l10n.t(
                          '현재 로컬 모드입니다. Google 계정을 연결하면 Google 공유 캘린더를 통해 초대된 멤버와 일정이 실시간 동기화됩니다.',
                          'Local mode active. Link your Google account to sync shared calendars with invited members in real time.',
                        ),
                        style: const TextStyle(color: AppColors.amberDark, fontWeight: FontWeight.w600),
                      ),
                    ),
                  if (sharedCals.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            const Icon(Icons.groups_rounded, size: 42, color: AppColors.primary),
                            const SizedBox(height: 10),
                            Text(
                              l10n.t('아직 만든 공동 달력이 없습니다', 'No shared calendars yet'),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              l10n.t(
                                '우측 상단 [새 공동 달력] 버튼으로 가족·커플·팀 공간을 만들고 멤버를 초대해 보세요.',
                                'Tap [New Shared] above to create a family, couple, or team space and invite members.',
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (useTwoColumns)
                    LayoutBuilder(
                      builder: (context, inner) {
                        final colWidth = (inner.maxWidth - 12) / 2;
                        return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: sharedCals
                              .map((cal) => SizedBox(width: colWidth, child: buildCalCard(cal)))
                              .toList(),
                        );
                      },
                    )
                  else
                    ...sharedCals.map(
                      (cal) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: buildCalCard(cal),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 개별 공동 달력 전용 상세 화면 (일정 · 공동 할 일 · 멤버 초대 · 보기/편집 권한 관리)
class SharedCalendarDetailPage extends ConsumerWidget {
  final String calendarId;
  const SharedCalendarDetailPage({super.key, required this.calendarId});

  Future<void> _showInviteMemberDialog(BuildContext context, WidgetRef ref, AppCalendar cal) async {
    final l10n = AppL10n.of(context);
    final emailCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    SharedCalendarRole role = SharedCalendarRole.writer;

    try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(
            l10n.t('멤버 이메일 초대', 'Invite Member by Email'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: emailCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: l10n.t('Google 이메일 주소 (필수)', 'Google Email (Required)'),
                    hintText: 'friend@gmail.com',
                    prefixIcon: const Icon(Icons.mail_outline_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.t('이름 / 별명 (선택)', 'Nickname (Optional)'),
                    hintText: l10n.t('예: 엄마, 민수, 디자인팀', 'e.g. Mom, Alex'),
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<SharedCalendarRole>(
                  borderRadius: AppRadius.dropdownBorder,
                  isExpanded: true,
                  initialValue: role,
                  decoration: InputDecoration(labelText: l10n.t('권한 설정', 'Permission')),
                  items: [
                    DropdownMenuItem(
                      value: SharedCalendarRole.writer,
                      child: Text(l10n.t('편집 가능 (일정 추가·수정·삭제)', 'Can Edit (Add/Edit/Delete)')),
                    ),
                    DropdownMenuItem(
                      value: SharedCalendarRole.reader,
                      child: Text(l10n.t('보기 전용 (일정 조회만 가능)', 'View Only')),
                    ),
                    DropdownMenuItem(
                      value: SharedCalendarRole.owner,
                      child: Text(l10n.t('관리자 (멤버 초대·권한 변경 가능)', 'Owner (Manage Members)')),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => role = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.t('취소', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                final email = emailCtrl.text.trim();
                if (!email.contains('@')) return;
                ref.read(appStateProvider.notifier).inviteSharedMember(
                      cal.id,
                      email: email,
                      displayName: nameCtrl.text,
                      role: role,
                    );
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      l10n.t(
                        '$email 님을 [${_roleLabel(role, l10n)}] 권한으로 추가했습니다. 초대 링크를 보내 참여를 안내해 보세요.',
                        'Added $email as ${_roleLabel(role, l10n)}. Send the invite link to notify them.',
                      ),
                    ),
                  ),
                );
              },
              child: Text(l10n.t('초대 추가', 'Invite')),
            ),
          ],
        ),
      ),
    );
    } finally {
      emailCtrl.dispose();
      nameCtrl.dispose();
    }
  }

  Future<void> _shareInviteLink(BuildContext context, AppCalendar cal) async {
    final l10n = AppL10n.of(context);
    final code = cal.shareInviteCode ?? cal.id;
    final gcalUrl = 'https://calendar.google.com/calendar/u/0/r/settings/addbyurl';
    final inviteMsg = l10n.t(
      "[ShareCal 공동 달력 초대]\n"
      "• 달력 이름: ${cal.name}\n"
      "• 초대 코드: $code\n"
      "• 참여 방법: ShareCal 앱에서 동일한 Google 계정으로 동기화하거나 아래 Google 캘린더 설정에서 공유 캘린더를 추가해 주세요.\n"
      "$gcalUrl",
      "[ShareCal Shared Calendar Invite]\n"
      "• Calendar: ${cal.name}\n"
      "• Invite Code: $code\n"
      "• How to join: Sync with your Google account in ShareCal or open Google Calendar settings:\n"
      "$gcalUrl",
    );
    await Clipboard.setData(ClipboardData(text: inviteMsg));
    await NativePlatformBridge.openNativeShareSheet(inviteMsg);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final l10n = AppL10n.of(context);
    final cal = state.calendars.where((c) => c.id == calendarId).firstOrNull;

    if (cal == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.t('공동 달력', 'Shared Calendar'))),
        body: Center(child: Text(l10n.t('삭제되었거나 존재하지 않는 달력입니다.', 'Calendar not found.'))),
      );
    }

    final calEvents = state.events
        .where((e) => !e.isDeleted && e.calendarId == cal.id)
        .toList()
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
    final calTodos = state.todos
        .where((t) => !t.isDeleted && t.calendarId == cal.id)
        .toList()
      ..sort((a, b) => a.dueDateOnly.compareTo(b.dueDateOnly));

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(color: cal.color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                cal.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.t('초대 링크 공유', 'Share Invite Link'),
            icon: const Icon(Icons.share_rounded),
            onPressed: () => _shareInviteLink(context, cal),
          ),
          IconButton(
            tooltip: l10n.t('공동 달력 삭제', 'Delete Shared Calendar'),
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.coral),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(l10n.t('공동 달력 삭제', 'Delete Shared Calendar')),
                  content: Text(
                    l10n.t(
                      "'${cal.name}' 공동 달력을 목록에서 삭제하시겠습니까?",
                      "Remove '${cal.name}' from your shared calendars?",
                    ),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.t('취소', 'Cancel'))),
                    FilledButton(
                      style: AppButtonStyles.dangerFilled,
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: Text(l10n.t('삭제', 'Delete')),
                    ),
                  ],
                ),
              );
              if (ok == true && context.mounted) {
                notifier.deleteSharedCalendar(cal.id);
                Navigator.of(context).pop();
              }
            },
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 1) 멤버 초대 & 보기/편집 권한 관리 카드
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Text(
                            l10n.t(
                              '참여 멤버 및 권한 (${cal.members.isEmpty ? 1 : cal.members.length}명)',
                              'Members & Permissions (${cal.members.isEmpty ? 1 : cal.members.length})',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: () => _showInviteMemberDialog(context, ref, cal),
                                icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                                label: Text(l10n.t('이메일 초대', 'Invite Email')),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _shareInviteLink(context, cal),
                                icon: const Icon(Icons.link_rounded, size: 17),
                                label: Text(l10n.t('초대 링크 공유', 'Share Invite')),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (cal.members.isEmpty)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: cal.color.withValues(alpha: 0.16),
                            child: Icon(Icons.person_rounded, color: cal.color),
                          ),
                          title: Text(
                            state.googleEmail ?? l10n.t('나 (관리자)', 'Me (Owner)'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(l10n.t('관리자 · 상단 [이메일 초대]로 가족·팀원을 추가하세요', 'Owner · Tap [Invite Email] to add members')),
                        )
                      else
                        ...cal.members.map((m) {
                          final isOwner = m.role == SharedCalendarRole.owner;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: cal.color.withValues(alpha: 0.14),
                                  child: Text(
                                    m.displayName.isNotEmpty ? m.displayName.substring(0, 1).toUpperCase() : '?',
                                    style: TextStyle(color: cal.color, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        m.displayName,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        '${m.email} · ${m.isAccepted ? l10n.t('참여 중', 'Active') : l10n.t('초대됨', 'Invited')}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Theme.of(context).textTheme.bodySmall?.color,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                DropdownButton<SharedCalendarRole>(
                                  borderRadius: AppRadius.dropdownBorder,
                                  value: m.role,
                                  underline: const SizedBox.shrink(),
                                  items: SharedCalendarRole.values
                                      .map(
                                        (r) => DropdownMenuItem(
                                          value: r,
                                          child: Text(
                                            _roleLabel(r, l10n),
                                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (r) {
                                    if (r != null) {
                                      notifier.updateSharedMemberRole(cal.id, m.email, r);
                                    }
                                  },
                                ),
                                if (!isOwner)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: l10n.t('멤버 제외', 'Remove Member'),
                                    icon: const Icon(Icons.close_rounded, size: 18),
                                    onPressed: () => notifier.removeSharedMember(cal.id, m.email),
                                  ),
                              ],
                            ),
                          );
                        }),
                      const Divider(height: 20),
                      Row(
                        children: [
                          const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.primary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              l10n.t(
                                '편집 권한 멤버가 Google 캘린더에 등록·수정한 일정은 모든 멤버 기기에 자동 반영됩니다.',
                                'Events added/edited by members with Edit permission sync automatically via Google Calendar.',
                              ),
                              style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
                            ),
                          ),
                          TextButton(
                            onPressed: () => launchUrl(
                              Uri.parse('https://calendar.google.com/calendar/u/0/r/settings'),
                              mode: LaunchMode.externalApplication,
                            ),
                            child: Text(l10n.t('Google 설정', 'Google Settings'), style: const TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 2) 이 공동 달력의 공유 일정 목록
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.t('공유 일정 (${calEvents.length})', 'Shared Events (${calEvents.length})'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => showEventOrTodoEditor(
                      context,
                      initialDate: state.selectedDate,
                      initialCalendarId: cal.id,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(l10n.t('일정 추가', 'Add Event')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (calEvents.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    l10n.t('등록된 공유 일정이 없습니다.', 'No shared events yet.'),
                    style: const TextStyle(color: Colors.grey),
                  ),
                )
              else
                ...calEvents.map((ev) {
                  final dateLabel = ev.isAllDay
                      ? '${DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(ev.startAt)} (종일)'
                      : '${DateFormat('yyyy.MM.dd (E) HH:mm', 'ko_KR').format(ev.startAt)} ~ ${DateFormat('HH:mm').format(ev.endAt)}';
                  return SwipeToDeleteWrapper(
                    dismissKey: ValueKey('swipe_shared_ev_${ev.id}'),
                    itemTitle: ev.title,
                    isTodo: false,
                    onConfirmedDelete: () => notifier.deleteEvent(ev.id),
                    child: Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: ev.stickerId != null
                            ? CalendarStickerBadge(stickerId: ev.stickerId!, size: 24)
                            : Icon(Icons.event_rounded, color: cal.color),
                        title: Text(ev.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          ev.locationName != null && ev.locationName!.isNotEmpty
                              ? '$dateLabel · ${ev.locationName}'
                              : dateLabel,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.share_rounded, size: 19),
                              onPressed: () => showSmartShareSheet(context, ev),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.edit_outlined, size: 19),
                              onPressed: () => showEventOrTodoEditor(
                                context,
                                initialDate: ev.startDateOnly,
                                existingEvent: ev,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              const SizedBox(height: 16),

              // 3) 이 공동 달력의 공동 할 일 목록
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.t('공동 할 일 (${calTodos.length})', 'Shared To-Dos (${calTodos.length})'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => showEventOrTodoEditor(
                      context,
                      initialDate: state.selectedDate,
                      initialCalendarId: cal.id,
                      startAsTodo: true,
                    ),
                    icon: const Icon(Icons.add_task_rounded, size: 18),
                    label: Text(l10n.t('할 일 추가', 'Add To-Do')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (calTodos.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    l10n.t('등록된 공동 할 일이 없습니다.', 'No shared to-dos yet.'),
                    style: const TextStyle(color: Colors.grey),
                  ),
                )
              else
                ...calTodos.map((td) => SwipeToDeleteWrapper(
                      dismissKey: ValueKey('swipe_shared_td_${td.id}'),
                      itemTitle: td.title,
                      isTodo: true,
                      backgroundMargin: const EdgeInsets.only(bottom: 8),
                      onConfirmedDelete: () => notifier.deleteTodo(td.id),
                      child: Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Checkbox(
                            value: td.isCompleted,
                            onChanged: (_) => notifier.toggleTodoCompleted(td.id),
                          ),
                          title: Text(
                            td.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              decoration: td.isCompleted ? TextDecoration.lineThrough : null,
                            ),
                          ),
                          subtitle: Text(
                            '${l10n.t('마감일', 'Due')}: ${DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(td.dueDate)}${td.dueTime != null ? ' ${td.dueTime}' : ''}',
                          ),
                          trailing: IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.edit_outlined, size: 19),
                            onPressed: () => showEventOrTodoEditor(
                              context,
                              initialDate: td.dueDateOnly,
                              existingTodo: td,
                            ),
                          ),
                        ),
                      ),
                    )),
            ],
          ),
        ),
      ),
    );
  }
}
