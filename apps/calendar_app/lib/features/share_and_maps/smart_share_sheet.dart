import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/html_description_cleaner.dart';
import '../../core/widgets/brand_logos.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/calendar_models.dart';
import '../../platform_bridges/contacts_bridge/device_contacts_bridge.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

/// 하이브리드 스마트 카드 공유 & 기기 연락처 연동 다회차·복수 수신자 예약 공유 시트 (일정용)
Future<void> showSmartShareSheet(BuildContext context, CalendarEvent event) async {
  await showAdaptiveModal<void>(
    context: context,
    maxWidth: 600,
    builder: (ctx) => _SmartShareSheetContent(event: event),
  );
}

/// 할 일(To-Do) 옵션 공유 시트 — 마감일 · 메모 · 완료 상태 포함 여부를 선택해 카드+텍스트 공유
Future<void> showTodoSmartShareSheet(BuildContext context, TodoItem todo) async {
  final syntheticEvent = CalendarEvent(
    id: todo.id,
    calendarId: todo.calendarId,
    categoryId: todo.categoryId,
    title: '${todo.isCompleted ? "[완료] " : ""}${todo.title}',
    isAllDay: todo.dueTime == null,
    startAt: todo.dueDate,
    endAt: todo.dueDate,
    description: todo.memo,
    updatedAtMs: todo.updatedAtMs,
  );
  await showAdaptiveModal<void>(
    context: context,
    maxWidth: 600,
    builder: (ctx) => _SmartShareSheetContent(event: syntheticEvent, sourceTodo: todo),
  );
}

class _SmartShareSheetContent extends ConsumerStatefulWidget {
  final CalendarEvent event;
  final TodoItem? sourceTodo;
  const _SmartShareSheetContent({required this.event, this.sourceTodo});

  @override
  ConsumerState<_SmartShareSheetContent> createState() => _SmartShareSheetContentState();
}

class _SmartShareSheetContentState extends ConsumerState<_SmartShareSheetContent> {
  final GlobalKey _cardBoundaryKey = GlobalKey();
  Uint8List? _cachedCardBytes;
  int _mode = 0; // 0: 지금 바로 공유, 1: 다회차 예약 공유
  bool _includeLocation = true;
  bool _includeMemo = true;
  bool _includeDueDate = true;
  bool _includeCompletionStatus = true;
  bool _includeGoogleCalendarLink = true;

  bool get _isTodoMode => widget.sourceTodo != null;

  /// 카드 미리보기 위젯을 실제 고화질 PNG 이미지 바이트로 캡처 (예약 공유 탭 전환 후에도 캐시 폴백)
  Future<Uint8List?> _captureCardImageBytes() async {
    try {
      final ctx = _cardBoundaryKey.currentContext;
      if (ctx == null) return _cachedCardBytes;
      final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return _cachedCardBytes;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData?.buffer.asUint8List();
      if (bytes != null && bytes.isNotEmpty) {
        _cachedCardBytes = bytes;
      }
      return bytes ?? _cachedCardBytes;
    } catch (_) {
      return _cachedCardBytes;
    }
  }

  // 다회차 예약 공유 선택 상태
  bool _roundWeekBefore = false;
  bool _roundDayBefore = true;
  bool _roundTwoHoursBefore = true;

  // 구조화된 수신 대상 목록 (스토어 심사 및 오발송 방지를 위해 초기 더미 전화번호 없이 빈 목록으로 시작)
  final List<ScheduledShareRecipient> _draftRecipients = [];

  /// 카드 PNG 상단 헤더에 표시할 정확한 일시/마감일 텍스트
  String _buildCardHeaderDateText() {
    if (_isTodoMode) {
      final td = widget.sourceTodo!;
      if (!_includeDueDate) return '마감일 할 일 (To-Do)';
      final dateStr = DateFormat('yyyy. MM. dd (E)', 'ko_KR').format(td.dueDate);
      return td.dueTime != null && td.dueTime!.isNotEmpty
          ? '마감일 · $dateStr ${td.dueTime}'
          : '마감일 · $dateStr';
    }
    final ev = widget.event;
    if (ev.isAllDay) {
      final startStr = DateFormat('yyyy. MM. dd (E)', 'ko_KR').format(ev.startAt);
      if (ev.isMultiDay) {
        final endStr = DateFormat('MM. dd (E)', 'ko_KR').format(ev.endAt);
        return '$startStr ~ $endStr (종일)';
      }
      return '$startStr (종일)';
    }
    return '${DateFormat('yyyy. MM. dd (E) HH:mm', 'ko_KR').format(ev.startAt)} ~ ${DateFormat('HH:mm').format(ev.endAt)}';
  }

  /// 카드 PNG 본문 제목 (할 일 완료 상태 옵션 정확 반영)
  String _buildCardTitleText() {
    if (_isTodoMode) {
      final td = widget.sourceTodo!;
      final mark = _includeCompletionStatus ? (td.isCompleted ? '☑ ' : '☐ ') : '';
      return '$mark${td.title}';
    }
    return widget.event.title;
  }

  /// 수신자가 원탭으로 본인 Google 캘린더에 등록할 수 있는 무서버 공식 링크 생성
  String _buildGoogleCalendarAddUrl() {
    String fmtUtc(DateTime dt) {
      final u = dt.toUtc();
      String p2(int n) => n.toString().padLeft(2, '0');
      return '${u.year}${p2(u.month)}${p2(u.day)}T${p2(u.hour)}${p2(u.minute)}${p2(u.second)}Z';
    }

    String fmtDay(DateTime dt) {
      String p2(int n) => n.toString().padLeft(2, '0');
      return '${dt.year}${p2(dt.month)}${p2(dt.day)}';
    }

    late final String title;
    late final String datesParam;
    String? location;
    String? details;

    if (_isTodoMode) {
      final td = widget.sourceTodo!;
      title = '[할 일] ${td.title}';
      if (td.dueTime != null && td.dueTime!.contains(':')) {
        final parts = td.dueTime!.split(':');
        final h = int.tryParse(parts[0]) ?? 9;
        final m = int.tryParse(parts[1]) ?? 0;
        final start = DateTime(td.dueDate.year, td.dueDate.month, td.dueDate.day, h, m);
        datesParam = '${fmtUtc(start)}/${fmtUtc(start.add(const Duration(hours: 1)))}';
      } else {
        final start = DateTime(td.dueDate.year, td.dueDate.month, td.dueDate.day);
        datesParam = '${fmtDay(start)}/${fmtDay(start.add(const Duration(days: 1)))}';
      }
      if (_includeMemo && (td.memo?.isNotEmpty ?? false)) {
        details = td.memo;
      }
    } else {
      final ev = widget.event;
      title = ev.title;
      if (ev.isAllDay) {
        final start = DateTime(ev.startAt.year, ev.startAt.month, ev.startAt.day);
        final endExclusive = DateTime(ev.endAt.year, ev.endAt.month, ev.endAt.day)
            .add(const Duration(days: 1));
        datesParam = '${fmtDay(start)}/${fmtDay(endExclusive)}';
      } else {
        final end = ev.endAt.isAfter(ev.startAt)
            ? ev.endAt
            : ev.startAt.add(const Duration(hours: 1));
        datesParam = '${fmtUtc(ev.startAt)}/${fmtUtc(end)}';
      }
      if (_includeLocation && (ev.locationName?.isNotEmpty ?? false)) {
        location = ev.locationName;
      }
      if (_includeMemo && (ev.description?.isNotEmpty ?? false)) {
        details = HtmlDescriptionCleaner.clean(ev.description);
      }
    }

    final query = <String, String>{
      'action': 'TEMPLATE',
      'text': title,
      'dates': datesParam,
      if (location != null && location.isNotEmpty) 'location': location,
      if (details != null && details.isNotEmpty) 'details': details,
    };
    return Uri.https('calendar.google.com', '/calendar/render', query).toString();
  }

  /// URL 없이 실제 일정/할 일의 전체 텍스트 내용만 깔끔하게 생성 (+ 선택 시 Google 캘린더 바로 추가 링크 포함)
  String _buildCopyableShareText({String? prefix}) {
    final fmt = DateFormat('yyyy.MM.dd (E) HH:mm', 'ko_KR');
    final buf = StringBuffer();
    if (prefix != null && prefix.isNotEmpty) {
      buf.writeln(prefix);
    }
    if (_isTodoMode) {
      final td = widget.sourceTodo!;
      final statusMark = _includeCompletionStatus ? (td.isCompleted ? '☑ ' : '☐ ') : '';
      buf.writeln('[할 일] $statusMark${td.title}');
      if (_includeDueDate) {
        buf.writeln(
          '• 마감일: ${DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(td.dueDate)}${td.dueTime != null ? ' ${td.dueTime}' : ''}',
        );
      }
      if (_includeMemo && (td.memo?.isNotEmpty ?? false)) {
        buf.writeln('• 내용: ${td.memo}');
      }
      if (_includeGoogleCalendarLink) {
        buf.writeln('');
        buf.writeln('📅 Google 캘린더에 바로 추가:');
        buf.writeln(_buildGoogleCalendarAddUrl());
      }
      return buf.toString().trimRight();
    }

    buf.writeln('[일정] ${widget.event.title}');
    buf.writeln(
      widget.event.isAllDay
          ? '• 일시: ${DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(widget.event.startAt)} ~ ${DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(widget.event.endAt)} (종일)'
          : '• 일시: ${fmt.format(widget.event.startAt)} ~ ${DateFormat('HH:mm').format(widget.event.endAt)}',
    );
    if (_includeLocation && (widget.event.locationName?.isNotEmpty ?? false)) {
      buf.writeln('• 장소: ${widget.event.locationName}');
    }
    if (_includeMemo && (widget.event.description?.isNotEmpty ?? false)) {
      buf.writeln('• 메모:\n${HtmlDescriptionCleaner.clean(widget.event.description)}');
    }
    if (_includeGoogleCalendarLink) {
      buf.writeln('');
      buf.writeln('📅 Google 캘린더에 바로 추가:');
      buf.writeln(_buildGoogleCalendarAddUrl());
    }
    return buf.toString().trimRight();
  }

  /// 전화번호 목록으로 OS 기본 문자메시지(Google 메시지 · 삼성 메시지 · iMessage) 작성창 호출
  Future<void> _launchSmsWithPhones(List<String> phones, {String? prefix}) async {
    final cleaned = phones
        .map((p) => p.replaceAll(RegExp(r'[^0-9+]'), ''))
        .where((p) => p.isNotEmpty)
        .toList();
    final rawText = _buildCopyableShareText(prefix: prefix);
    await Clipboard.setData(ClipboardData(text: rawText));

    if (cleaned.isNotEmpty) {
      final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
      if (isAndroid) {
        final opened = await NativePlatformBridge.composeSms(
          phones: cleaned,
          body: rawText,
        );
        if (opened) return;
      }

      final encodedBody = Uri.encodeComponent(rawText);
      final uri = isAndroid
          ? Uri.parse('smsto:${cleaned.join(';')}?body=$encodedBody')
          : (cleaned.length > 1
              ? Uri.parse('sms:/open?addresses=${cleaned.join(',')}&body=$encodedBody')
              : Uri.parse('sms:${cleaned.first}?body=$encodedBody'));
      try {
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
          return;
        }
      } catch (_) {}
    }
    await _copyShareText('문자메시지(${cleaned.join(', ')})');
  }

  Future<void> _pickContactsAndSendSmsNow() async {
    final picked = await showDeviceContactsPickerDialog(context);
    if (picked == null || picked.isEmpty) return;
    await _launchSmsWithPhones(picked.map((c) => c.phone).toList());
  }

  Future<void> _pickContactsForScheduledList() async {
    final picked = await showDeviceContactsPickerDialog(context);
    if (picked == null || picked.isEmpty) return;
    setState(() {
      for (final c in picked) {
        final exists = _draftRecipients.any((r) => r.phone == c.phone && r.channel == 'sms');
        if (!exists) {
          _draftRecipients.add(
            ScheduledShareRecipient(name: c.name, channel: 'sms', phone: c.phone),
          );
        }
      }
    });
  }

  Future<void> _showManualPhoneDialog() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    ScheduledShareRecipient? added;
    try {
      added = await showDialog<ScheduledShareRecipient>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('문자 수신 전화번호 직접 입력', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '전화번호 (필수)',
                hintText: '010-1234-5678',
                prefixIcon: Icon(Icons.phone_rounded),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: '수신자 이름 / 메모 (선택)',
                hintText: '예: 거래처 박실장님',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('취소')),
          FilledButton(
            onPressed: () {
              final formatted = DeviceContactsBridge.formatPhoneNumber(phoneCtrl.text);
              final digits = formatted.replaceAll(RegExp(r'[^0-9]'), '');
              if (digits.length < 8) return;
              final name = nameCtrl.text.trim().isEmpty ? formatted : nameCtrl.text.trim();
              Navigator.of(ctx).pop(
                ScheduledShareRecipient(name: name, channel: 'sms', phone: formatted),
              );
            },
            child: const Text('추가'),
          ),
        ],
      ),
    );
    } finally {
      nameCtrl.dispose();
      phoneCtrl.dispose();
    }

    if (added != null && mounted) {
      setState(() => _draftRecipients.add(added!));
    }
  }

  Future<void> _showMessengerTargetDialog() async {
    String channel = 'kakao';
    final targetCtrl = TextEditingController();
    ScheduledShareRecipient? added;
    try {
      added = await showDialog<ScheduledShareRecipient>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('메신저 · DM 대상 추가', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                borderRadius: AppRadius.dropdownBorder,
                isExpanded: true,
                initialValue: channel,
                decoration: const InputDecoration(labelText: '전송할 메신저 앱'),
                items: const [
                  DropdownMenuItem(value: 'kakao', child: Text('카카오톡')),
                  DropdownMenuItem(value: 'line', child: Text('LINE (라인)')),
                  DropdownMenuItem(value: 'os', child: Text('Instagram DM / 페북 메신저')),
                ],
                onChanged: (v) {
                  if (v != null) setModalState(() => channel = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: targetCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '보낼 사람 / 단톡방 메모',
                  hintText: '예: 가족 단톡방, 해외 파트너 스티브',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('취소')),
            FilledButton(
              onPressed: () {
                final name = targetCtrl.text.trim();
                if (name.isEmpty) return;
                Navigator.of(ctx).pop(ScheduledShareRecipient(name: name, channel: channel));
              },
              child: const Text('추가'),
            ),
          ],
        ),
      ),
    );
    } finally {
      targetCtrl.dispose();
    }

    if (added != null && mounted) {
      setState(() => _draftRecipients.add(added!));
    }
  }

  /// 실제 텍스트 내용 + 캡처된 실제 카드 이미지(PNG)를 함께 전달
  Future<void> _copyShareText(String label, {String? prefix, bool alsoOpenNativeSheet = true}) async {
    final text = _buildCopyableShareText(prefix: prefix);
    final imageBytes = await _captureCardImageBytes();
    await Clipboard.setData(ClipboardData(text: text));
    if (alsoOpenNativeSheet) {
      await NativePlatformBridge.openNativeShareSheet(text, imageBytes: imageBytes);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 340,
        content: Text('$label: 실제 텍스트와 카드 이미지가 준비되었습니다.', textAlign: TextAlign.center),
      ),
    );
  }

  Future<void> _launchChannel(String urlStr, String fallbackLabel) async {
    final text = _buildCopyableShareText();
    await Clipboard.setData(ClipboardData(text: text));
    final uri = Uri.parse(urlStr);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}
    await _copyShareText(fallbackLabel);
  }

  bool get _isDesktopOS =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  /// 4대 SNS(Instagram · Facebook · Threads · X) 공통 다중 전달 방식 선택 팝업
  Future<void> _showSnsShareOptionsDialog({
    required String brandKey,
    required String brandTitle,
    required List<({String id, IconData icon, Color bg, Color fg, String title, String subtitle})> options,
    required Future<void> Function(String optionId) onSelected,
  }) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            BrandLogo(brand: brandKey, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$brandTitle 공유 방식 선택',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: options
              .map(
                (opt) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    leading: CircleAvatar(
                      backgroundColor: opt.bg,
                      child: Icon(opt.icon, color: opt.fg),
                    ),
                    title: Text(opt.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(opt.subtitle),
                    onTap: () => Navigator.of(ctx).pop(opt.id),
                  ),
                ),
              )
              .toList(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('취소')),
        ],
      ),
    );

    if (choice == null || !mounted) return;
    await onSelected(choice);
  }

  Future<void> _showInstagramShareOptionsDialog() async {
    await _showSnsShareOptionsDialog(
      brandKey: 'instagram',
      brandTitle: 'Instagram',
      options: const [
        (
          id: 'story',
          icon: Icons.amp_stories_rounded,
          bg: Color(0xFFFCE7F3),
          fg: Color(0xFFDB2777),
          title: '스크린 (스토리)',
          subtitle: '일정 카드 이미지를 스토리 화면으로 공유',
        ),
        (
          id: 'post',
          icon: Icons.grid_on_rounded,
          bg: Color(0xFFEFECE8),
          fg: Color(0xFF7D6B5D),
          title: '포스트 (피드)',
          subtitle: '카드 이미지와 본문 텍스트를 게시물로 공유',
        ),
        (
          id: 'dm',
          icon: Icons.send_rounded,
          bg: Color(0xFFE0F2FE),
          fg: Color(0xFF3B6B8C),
          title: '메시지 (DM)',
          subtitle: '특정 친구·그룹에게 다이렉트 메시지로 전달',
        ),
      ],
      onSelected: (choice) async {
        switch (choice) {
          case 'story':
            await _shareSocialWithWebFallback(
              label: 'Instagram 스크린(스토리)',
              androidTarget: 'instagram_story',
              appScheme: 'instagram-stories://share',
              desktopWebUrl: 'https://www.instagram.com/',
              mobileWebUrl: 'https://www.instagram.com/',
            );
            break;
          case 'post':
            await _shareSocialWithWebFallback(
              label: 'Instagram 포스트(피드)',
              androidTarget: 'instagram_post',
              appScheme: 'instagram://app',
              desktopWebUrl: 'https://www.instagram.com/',
              mobileWebUrl: 'https://www.instagram.com/',
            );
            break;
          case 'dm':
            await _shareSocialWithWebFallback(
              label: 'Instagram 메시지(DM)',
              androidTarget: 'instagram_dm',
              appScheme: 'instagram://app',
              desktopWebUrl: 'https://www.instagram.com/direct/inbox/',
              mobileWebUrl: 'https://www.instagram.com/direct/inbox/',
            );
            break;
        }
      },
    );
  }

  Future<void> _showFacebookShareOptionsDialog() async {
    await _showSnsShareOptionsDialog(
      brandKey: 'facebook',
      brandTitle: 'Facebook',
      options: const [
        (
          id: 'story',
          icon: Icons.amp_stories_rounded,
          bg: Color(0xFFDBEAFE),
          fg: Color(0xFF1D4ED8),
          title: '스토리 (스크린)',
          subtitle: '일정 카드 이미지를 Facebook 스토리로 공유',
        ),
        (
          id: 'post',
          icon: Icons.article_outlined,
          bg: Color(0xFFE0E7FF),
          fg: Color(0xFF2F6F55),
          title: '포스트 (피드)',
          subtitle: '카드 이미지와 전체 내용을 타임라인 게시물로 공유',
        ),
        (
          id: 'messenger',
          icon: Icons.forum_rounded,
          bg: Color(0xFFE0F2FE),
          fg: Color(0xFF3B6B8C),
          title: 'Messenger (메시지)',
          subtitle: 'Facebook Messenger 대화방으로 바로 전달',
        ),
      ],
      onSelected: (choice) async {
        switch (choice) {
          case 'story':
            await _shareSocialWithWebFallback(
              label: 'Facebook 스토리',
              androidTarget: 'facebook_story',
              appScheme: 'facebook-stories://share',
              desktopWebUrl: 'https://www.facebook.com/stories/create/',
              mobileWebUrl: 'https://m.facebook.com/',
            );
            break;
          case 'post':
            await _shareSocialWithWebFallback(
              label: 'Facebook 포스트',
              androidTarget: 'facebook_post',
              appScheme: 'fb://',
              desktopWebUrl: 'https://www.facebook.com/',
              mobileWebUrl: 'https://m.facebook.com/',
            );
            break;
          case 'messenger':
            await _shareSocialWithWebFallback(
              label: 'Facebook Messenger',
              androidTarget: 'facebook_messenger',
              appScheme: 'fb-messenger://',
              desktopWebUrl: 'https://www.messenger.com/',
              mobileWebUrl: 'https://www.messenger.com/',
            );
            break;
        }
      },
    );
  }

  Future<void> _showThreadsShareOptionsDialog() async {
    await _showSnsShareOptionsDialog(
      brandKey: 'threads',
      brandTitle: 'Threads',
      options: const [
        (
          id: 'post',
          icon: Icons.edit_note_rounded,
          bg: Color(0xFFF1F5F9),
          fg: Color(0xFF0F172A),
          title: '포스트 (텍스트 자동 입력)',
          subtitle: 'Threads 새 글쓰기 창에 일정 내용을 바로 채워 열기',
        ),
        (
          id: 'card',
          icon: Icons.image_outlined,
          bg: Color(0xFFEFECE8),
          fg: Color(0xFF6B5B4E),
          title: '카드 이미지 + 텍스트 공유',
          subtitle: '일정 카드 PNG 이미지와 내용을 OS 공유로 첨부',
        ),
        (
          id: 'dm',
          icon: Icons.send_rounded,
          bg: Color(0xFFE0F2FE),
          fg: Color(0xFF3B6B8C),
          title: '메시지 (DM)',
          subtitle: '대화방에 붙여넣어 보낼 수 있도록 메시지함 열기',
        ),
      ],
      onSelected: (choice) async {
        switch (choice) {
          case 'post':
            await _shareSocialWithWebFallback(
              label: 'Threads 포스트',
              androidTarget: 'threads_post',
              appScheme: 'barcelona://',
              desktopWebUrl: 'https://www.threads.net/intent/post?text=${Uri.encodeComponent(_buildCopyableShareText())}',
              mobileWebUrl: 'https://www.threads.net/intent/post?text=${Uri.encodeComponent(_buildCopyableShareText())}',
            );
            break;
          case 'card':
            await _shareSocialWithWebFallback(
              label: 'Threads 카드 이미지',
              androidTarget: 'threads_card',
              appScheme: 'barcelona://',
              desktopWebUrl: 'https://www.threads.net/intent/post?text=${Uri.encodeComponent(_buildCopyableShareText())}',
              mobileWebUrl: 'https://www.threads.net/intent/post?text=${Uri.encodeComponent(_buildCopyableShareText())}',
            );
            break;
          case 'dm':
            await _shareSocialWithWebFallback(
              label: 'Threads 메시지',
              androidTarget: 'threads_dm',
              appScheme: 'barcelona://',
              desktopWebUrl: 'https://www.threads.net/',
              mobileWebUrl: 'https://www.threads.net/',
            );
            break;
        }
      },
    );
  }

  Future<void> _showXShareOptionsDialog() async {
    await _showSnsShareOptionsDialog(
      brandKey: 'x',
      brandTitle: 'X',
      options: const [
        (
          id: 'post',
          icon: Icons.edit_note_rounded,
          bg: Color(0xFFF1F5F9),
          fg: Color(0xFF000000),
          title: '포스트 (게시물 자동 입력)',
          subtitle: 'X 글쓰기 창에 일정 텍스트를 자동으로 채워 열기',
        ),
        (
          id: 'card',
          icon: Icons.image_outlined,
          bg: Color(0xFFE0E7FF),
          fg: Color(0xFF2F6F55),
          title: '카드 이미지 + 텍스트 공유',
          subtitle: '일정 카드 PNG 이미지와 내용을 OS 공유로 전달',
        ),
        (
          id: 'dm',
          icon: Icons.mail_outline_rounded,
          bg: Color(0xFFE0F2FE),
          fg: Color(0xFF3B6B8C),
          title: '메시지 (DM)',
          subtitle: 'X 다이렉트 메시지 작성 화면 열기 (+텍스트 복사)',
        ),
      ],
      onSelected: (choice) async {
        switch (choice) {
          case 'post':
            await _shareSocialWithWebFallback(
              label: 'X 포스트',
              androidTarget: 'x_post',
              appScheme: 'twitter://',
              desktopWebUrl: 'https://x.com/intent/post?text=${Uri.encodeComponent(_buildCopyableShareText())}',
              mobileWebUrl: 'https://x.com/intent/post?text=${Uri.encodeComponent(_buildCopyableShareText())}',
            );
            break;
          case 'card':
            await _shareSocialWithWebFallback(
              label: 'X 카드 이미지',
              androidTarget: 'x_card',
              appScheme: 'twitter://',
              desktopWebUrl: 'https://x.com/intent/post?text=${Uri.encodeComponent(_buildCopyableShareText())}',
              mobileWebUrl: 'https://x.com/intent/post?text=${Uri.encodeComponent(_buildCopyableShareText())}',
            );
            break;
          case 'dm':
            await _shareSocialWithWebFallback(
              label: 'X 메시지(DM)',
              androidTarget: 'x_dm',
              appScheme: 'twitter://messages',
              desktopWebUrl: 'https://x.com/messages/compose',
              mobileWebUrl: 'https://x.com/messages/compose',
            );
            break;
        }
      },
    );
  }

  /// Instagram / Facebook / Threads / X: Android는 전용 Intent 직접 실행, iOS는 OS 공유 시트, 데스크탑·미설치 시 웹 폴백
  Future<void> _shareSocialWithWebFallback({
    required String label,
    String? androidTarget,
    required String appScheme,
    required String desktopWebUrl,
    required String mobileWebUrl,
  }) async {
    final text = _buildCopyableShareText();
    final imageBytes = await _captureCardImageBytes();
    await Clipboard.setData(ClipboardData(text: text));

    if (_isDesktopOS) {
      final webUri = Uri.parse(desktopWebUrl);
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 360,
          content: Text('$label 웹이 열렸습니다. 복사된 내용을 붙여넣어 공유하세요.', textAlign: TextAlign.center),
        ),
      );
      return;
    }

    // Android 및 iOS 스토리 전용 Intent / Pasteboard 직접 호출
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    if (androidTarget != null &&
        (isAndroid ||
            (isIOS &&
                (androidTarget == 'instagram_story' ||
                    androidTarget == 'facebook_story')))) {
      final openedDirect = await NativePlatformBridge.shareToTargetApp(
        target: androidTarget,
        text: text,
        imageBytes: imageBytes,
      );
      if (openedDirect) {
        if (mounted &&
            (androidTarget.startsWith('instagram_') ||
                androidTarget.startsWith('facebook_'))) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              width: 360,
              content: Text(
                '$label 화면을 열었습니다. 본문 텍스트는 클립보드에 복사되어 붙여넣기할 수 있습니다.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return;
      }
    }

    // 모바일(iOS/Android 폴백): 앱 설치 여부 확인
    bool appInstalled = false;
    try {
      appInstalled = await canLaunchUrl(Uri.parse(appScheme));
    } catch (_) {}

    if (appInstalled) {
      await NativePlatformBridge.openNativeShareSheet(text, imageBytes: imageBytes);
      return;
    }

    // 모바일에 앱이 미설치된 경우 모바일 웹 브라우저로 바로 이동
    await launchUrl(Uri.parse(mobileWebUrl), mode: LaunchMode.externalApplication);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 360,
        content: Text('$label 앱이 없어 웹으로 열었습니다. 복사된 내용을 붙여넣으세요.', textAlign: TextAlign.center),
      ),
    );
  }

  /// 카카오톡: Android는 카카오톡 채팅방 선택 화면으로 카드+텍스트 직접 전달, iOS는 OS 공유 시트, 미설치 시 스토어 안내
  Future<void> _shareKakaoSmart() async {
    final text = _buildCopyableShareText();
    final imageBytes = await _captureCardImageBytes();
    await Clipboard.setData(ClipboardData(text: text));

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final openedDirect = await NativePlatformBridge.shareToTargetApp(
        target: 'kakao',
        text: text,
        imageBytes: imageBytes,
      );
      if (openedDirect) return;
    }

    bool kakaoInstalled = false;
    try {
      kakaoInstalled = await canLaunchUrl(Uri.parse('kakaotalk://'));
    } catch (_) {}

    if (_isDesktopOS) {
      if (kakaoInstalled) {
        await launchUrl(Uri.parse('kakaotalk://'), mode: LaunchMode.externalApplication);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            width: 360,
            content: Text('PC 카카오톡을 열었습니다. 복사된 일정을 붙여넣어 공유하세요.', textAlign: TextAlign.center),
          ),
        );
      } else {
        await NativePlatformBridge.openNativeShareSheet(text, imageBytes: imageBytes);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            width: 360,
            content: Text('PC 카카오톡이 없어 공유 메뉴를 열었습니다 (텍스트 복사 완료).', textAlign: TextAlign.center),
          ),
        );
      }
      return;
    }

    if (kakaoInstalled) {
      await NativePlatformBridge.openNativeShareSheet(text, imageBytes: imageBytes);
      return;
    }

    // 모바일 미설치 시(카카오톡은 웹 버전 없음) App Store / Play 스토어 다운로드 페이지 안내
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final storeUrl = isIOS
        ? 'https://apps.apple.com/app/id362057947'
        : 'https://play.google.com/store/apps/details?id=com.kakao.talk';
    await launchUrl(Uri.parse(storeUrl), mode: LaunchMode.externalApplication);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 360,
        content: Text('카카오톡이 설치되어 있지 않아 스토어 페이지로 안내했습니다.', textAlign: TextAlign.center),
      ),
    );
  }

  void _saveMultiRoundSchedule() {
    if (_draftRecipients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 300,
          content: Text('보낼 수신 대상을 1명 이상 추가해 주세요.', textAlign: TextAlign.center),
        ),
      );
      return;
    }
    if (!_roundWeekBefore && !_roundDayBefore && !_roundTwoHoursBefore) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 300,
          content: Text('예약할 공유 시점을 1개 이상 선택해 주세요.', textAlign: TextAlign.center),
        ),
      );
      return;
    }

    final notifier = ref.read(appStateProvider.notifier);
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    int count = 0;
    int skippedPast = 0;

    void addRound(String label, DateTime triggerAt, String msg) {
      if (!triggerAt.isAfter(now)) {
        skippedPast++;
        return;
      }
      notifier.saveScheduledShare(
        ScheduledShare(
          id: const Uuid().v4(),
          eventId: widget.event.id,
          label: label,
          triggerAt: triggerAt,
          customMessage: msg,
          recipients: [..._draftRecipients],
          updatedAtMs: nowMs,
        ),
      );
      count++;
    }

    if (_roundWeekBefore) {
      addRound(
        '1주일 전 (D-7) 리마인드 공유',
        widget.event.startAt.subtract(const Duration(days: 7)),
        '다가오는 일정을 미리 공유드립니다.',
      );
    }
    if (_roundDayBefore) {
      addRound(
        '하루 전 (D-1) 확인 공유',
        widget.event.startAt.subtract(const Duration(days: 1)),
        '내일 예정된 일정 잊지 마세요!',
      );
    }
    if (_roundTwoHoursBefore) {
      addRound(
        '당일 2시간 전 최종 안내',
        widget.event.startAt.subtract(const Duration(hours: 2)),
        '오늘 곧 만나요! 시간과 장소를 확인해 주세요.',
      );
    }

    if (count == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 340,
          content: Text('선택한 예약 시점이 모두 이미 지났습니다. 미래 시점을 선택해 주세요.', textAlign: TextAlign.center),
        ),
      );
      return;
    }

    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 360,
        content: Text(
          skippedPast > 0
              ? '$count회차 예약 공유 저장됨 (이미 지난 $skippedPast개 시점 제외)'
              : '$count회차 예약 공유 (${_draftRecipients.length}명) 저장됨',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  String _channelLabel(String ch) {
    switch (ch) {
      case 'sms':
        return '문자';
      case 'kakao':
        return '카톡';
      case 'line':
        return 'LINE';
      default:
        return 'DM/공유';
    }
  }

  Color _channelBg(String ch) {
    switch (ch) {
      case 'sms':
        return AppColors.skySoft;
      case 'kakao':
        return AppColors.kakaoYellow;
      case 'line':
        return AppColors.emeraldSoft;
      default:
        return AppColors.primarySoft;
    }
  }

  Color _channelFg(String ch) {
    switch (ch) {
      case 'sms':
        return const Color(0xFF0369A1);
      case 'kakao':
        return AppColors.kakaoBrown;
      case 'line':
        return const Color(0xFF047857);
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final shares = ref
        .watch(appStateProvider)
        .scheduledShares
        .where((s) => s.eventId == widget.event.id)
        .toList();

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, label: Text('지금 바로 공유'), icon: Icon(Icons.send_rounded)),
                ButtonSegment(value: 1, label: Text('예약 공유 (다회차)'), icon: Icon(Icons.schedule_send_rounded)),
              ],
              selected: {_mode},
              onSelectionChanged: (set) async {
                final nextMode = set.first;
                if (nextMode == 1 && _mode == 0) {
                  // 예약 공유 탭으로 전환하기 직전 최신 카드 PNG 이미지를 캐시해 [전송] 시 이미지 누락 방지
                  await _captureCardImageBytes();
                }
                if (mounted) setState(() => _mode = nextMode);
              },
            ),
            const SizedBox(height: 16),
            if (_mode == 0) ...[
              // 실제 이미지로 캡처되어 전달되는 그래픽 카드 영역
              RepaintBoundary(
                key: _cardBoundaryKey,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.primary, width: 1.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        color: AppColors.primary,
                        child: Text(
                          _buildCardHeaderDateText(),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _buildCardTitleText(),
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                            ),
                            if (_includeLocation && (widget.event.locationName?.isNotEmpty ?? false)) ...[
                              const SizedBox(height: 6),
                              Text('📍 ${widget.event.locationName}'),
                            ],
                            if (_includeMemo && (widget.event.description?.isNotEmpty ?? false)) ...[
                              const SizedBox(height: 6),
                              Text(
                                HtmlDescriptionCleaner.clean(widget.event.description),
                                style: TextStyle(
                                  color: Theme.of(context).textTheme.bodySmall?.color,
                                  height: 1.45,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            const Text(
                              'ShareCal  ·  일정/할 일 카드',
                              style: TextStyle(
                                color: AppColors.primary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (_isTodoMode) ...[
                    FilterChip(
                      label: const Text('마감일 포함'),
                      selected: _includeDueDate,
                      onSelected: (v) => setState(() => _includeDueDate = v),
                    ),
                    FilterChip(
                      label: const Text('완료 상태(☐/☑) 포함'),
                      selected: _includeCompletionStatus,
                      onSelected: (v) => setState(() => _includeCompletionStatus = v),
                    ),
                  ] else
                    FilterChip(
                      label: const Text('장소 포함'),
                      selected: _includeLocation,
                      onSelected: (v) => setState(() => _includeLocation = v),
                    ),
                  FilterChip(
                    label: const Text('메모 포함'),
                    selected: _includeMemo,
                    onSelected: (v) => setState(() => _includeMemo = v),
                  ),
                  FilterChip(
                    label: const Text('구글 캘린더 링크 포함'),
                    selected: _includeGoogleCalendarLink,
                    onSelected: (v) => setState(() => _includeGoogleCalendarLink = v),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 8개 공유 버튼 통합 그리드: 데스크탑(4x2 컴팩트) / 스마트폰(2x4 균일 크기·간격)
              LayoutBuilder(
                builder: (context, constraints) {
                  final isDesktopLayout = (!kIsWeb &&
                          (defaultTargetPlatform == TargetPlatform.macOS ||
                              defaultTargetPlatform == TargetPlatform.windows)) ||
                      constraints.maxWidth >= 560;
                  final crossCount = isDesktopLayout ? 4 : 2;

                  final items = <_UniformShareButtonData>[
                    _UniformShareButtonData(
                      label: '카카오톡',
                      icon: const BrandLogo(brand: 'kakao', size: 20),
                      bg: AppColors.kakaoYellow,
                      fg: AppColors.kakaoBrown,
                      onTap: _shareKakaoSmart,
                    ),
                    _UniformShareButtonData(
                      label: '문자메시지',
                      icon: const Icon(Icons.sms_rounded, size: 20, color: AppColors.primary),
                      bg: AppColors.primarySoft,
                      fg: AppColors.primary,
                      onTap: _pickContactsAndSendSmsNow,
                    ),
                    _UniformShareButtonData(
                      label: 'Instagram',
                      icon: const BrandLogo(brand: 'instagram', size: 20),
                      onTap: _showInstagramShareOptionsDialog,
                    ),
                    _UniformShareButtonData(
                      label: 'Facebook',
                      icon: const BrandLogo(brand: 'facebook', size: 20),
                      onTap: _showFacebookShareOptionsDialog,
                    ),
                    _UniformShareButtonData(
                      label: 'Threads',
                      icon: const BrandLogo(brand: 'threads', size: 20),
                      onTap: _showThreadsShareOptionsDialog,
                    ),
                    _UniformShareButtonData(
                      label: 'X',
                      icon: const BrandLogo(brand: 'x', size: 20),
                      onTap: _showXShareOptionsDialog,
                    ),
                    _UniformShareButtonData(
                      label: 'LINE',
                      icon: const BrandLogo(brand: 'line', size: 20),
                      onTap: () async {
                        final text = _buildCopyableShareText();
                        final imageBytes = await _captureCardImageBytes();
                        await Clipboard.setData(ClipboardData(text: text));
                        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
                          final ok = await NativePlatformBridge.shareToTargetApp(
                            target: 'line',
                            text: text,
                            imageBytes: imageBytes,
                          );
                          if (ok) return;
                        }
                        await _launchChannel(
                          'https://line.me/R/msg/text/?${Uri.encodeComponent(text)}',
                          'LINE',
                        );
                      },
                    ),
                    _UniformShareButtonData(
                      label: '텍스트+카드',
                      icon: const Icon(Icons.share_rounded, size: 20, color: AppColors.primary),
                      bg: AppColors.primarySoft,
                      fg: AppColors.primary,
                      onTap: () => _copyShareText('텍스트 + 카드 이미지'),
                    ),
                  ];

                  return GridView.builder(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: items.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossCount,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      mainAxisExtent: 48,
                    ),
                    itemBuilder: (_, i) => _UniformShareButton(data: items[i]),
                  );
                },
              ),
            ] else ...[
              const Text(
                '1. 공유 시점 다회차 예약 (나에게 알람 + 카드 발송)',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              Builder(
                builder: (context) {
                  final now = DateTime.now();
                  final weekPast = !widget.event.startAt.subtract(const Duration(days: 7)).isAfter(now);
                  final dayPast = !widget.event.startAt.subtract(const Duration(days: 1)).isAfter(now);
                  final twoHrPast = !widget.event.startAt.subtract(const Duration(hours: 2)).isAfter(now);
                  return Column(
                    children: [
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: weekPast ? false : _roundWeekBefore,
                        onChanged: weekPast ? null : (v) => setState(() => _roundWeekBefore = v ?? false),
                        title: const Text('1주일 전 (D-7) 미리 공유'),
                        subtitle: Text(
                          weekPast ? '이미 지난 시점입니다' : '인사말: 다가오는 일정을 미리 공유드립니다.',
                        ),
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: dayPast ? false : _roundDayBefore,
                        onChanged: dayPast ? null : (v) => setState(() => _roundDayBefore = v ?? true),
                        title: const Text('하루 전 (D-1) 리마인드 공유'),
                        subtitle: Text(
                          dayPast ? '이미 지난 시점입니다' : '인사말: 내일 예정된 일정 잊지 마세요!',
                        ),
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: twoHrPast ? false : _roundTwoHoursBefore,
                        onChanged: twoHrPast ? null : (v) => setState(() => _roundTwoHoursBefore = v ?? true),
                        title: const Text('당일 2시간 전 최종 안내'),
                        subtitle: Text(
                          twoHrPast ? '이미 지난 시점입니다' : '인사말: 오늘 곧 만나요! 시간과 장소를 확인해 주세요.',
                        ),
                      ),
                    ],
                  );
                },
              ),
              const Divider(height: 20),

              // 2. 기기 연락처 선택 + 전화번호 직접 입력 + 메신저 대상 추가
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '2. 보낼 수신 대상 (${_draftRecipients.length}명)',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _pickContactsForScheduledList,
                    icon: const Icon(Icons.contacts_rounded, size: 17),
                    label: const Text('기기 연락처에서 선택 (문자)'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _showManualPhoneDialog,
                    icon: const Icon(Icons.dialpad_rounded, size: 17),
                    label: const Text('전화번호 직접 입력'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _showMessengerTargetDialog,
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
                    label: const Text('카톡 · LINE · DM 추가'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_draftRecipients.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('연락처에서 불러오거나 전화번호/메신저 대상을 추가해 주세요.', style: TextStyle(color: Colors.grey)),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _draftRecipients.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final r = entry.value;
                    final label = r.phone != null ? '${r.name} (${r.phone})' : r.name;
                    return InputChip(
                      avatar: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: _channelBg(r.channel),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _channelLabel(r.channel),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: _channelFg(r.channel),
                          ),
                        ),
                      ),
                      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      onDeleted: () => setState(() => _draftRecipients.removeAt(idx)),
                    );
                  }).toList(),
                ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _saveMultiRoundSchedule,
                  icon: const Icon(Icons.alarm_add_rounded),
                  label: const Text('다회차 예약 공유 저장하기', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),

              if (shares.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Divider(),
                const Text(
                  '등록된 예약 공유 발송 보드 (체크리스트)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                const SizedBox(height: 8),
                ...shares.map((s) {
                  final pendingSmsPhones = s.recipients
                      .where((r) => !r.sent && r.channel == 'sms' && (r.phone?.isNotEmpty ?? false))
                      .map((r) => r.phone!)
                      .toList();

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${s.label}  ·  ${DateFormat('MM.dd HH:mm').format(s.triggerAt)}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary),
                                ),
                              ),
                              if (pendingSmsPhones.length >= 2)
                                FilledButton.tonalIcon(
                                  onPressed: () async {
                                    await _launchSmsWithPhones(pendingSmsPhones, prefix: s.customMessage);
                                    for (int i = 0; i < s.recipients.length; i++) {
                                      if (s.recipients[i].channel == 'sms') {
                                        ref.read(appStateProvider.notifier).markRecipientSent(s.id, i);
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.sms_rounded, size: 15),
                                  label: Text('문자 ${pendingSmsPhones.length}명 일괄'),
                                ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: '예약 공유 삭제',
                                icon: const Icon(Icons.delete_outline_rounded, size: 19, color: AppColors.coral),
                                onPressed: () => ref.read(appStateProvider.notifier).deleteScheduledShare(s.id),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ...s.recipients.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final r = entry.value;
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                r.sent ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                color: r.sent ? AppColors.emerald : AppColors.primary,
                              ),
                              title: Text(
                                r.phone != null ? '${r.name} (${r.phone})' : r.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  decoration: r.sent ? TextDecoration.lineThrough : null,
                                ),
                              ),
                              subtitle: Text(_channelLabel(r.channel)),
                              trailing: FilledButton.tonal(
                                onPressed: r.sent
                                    ? null
                                    : () async {
                                        if (r.channel == 'sms' && (r.phone?.isNotEmpty ?? false)) {
                                          await _launchSmsWithPhones([r.phone!], prefix: s.customMessage);
                                        } else if (!kIsWeb &&
                                            defaultTargetPlatform == TargetPlatform.android &&
                                            (r.channel == 'kakao' || r.channel == 'line')) {
                                          final text = _buildCopyableShareText(prefix: s.customMessage);
                                          final bytes = await _captureCardImageBytes();
                                          await Clipboard.setData(ClipboardData(text: text));
                                          final ok = await NativePlatformBridge.shareToTargetApp(
                                            target: r.channel,
                                            text: text,
                                            imageBytes: bytes,
                                          );
                                          if (!ok) {
                                            await _copyShareText(r.name, prefix: s.customMessage);
                                          }
                                        } else {
                                          await _copyShareText(r.name, prefix: s.customMessage);
                                        }
                                        ref.read(appStateProvider.notifier).markRecipientSent(s.id, idx);
                                      },
                                child: Text(r.sent ? '완료' : '전송'),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _UniformShareButtonData {
  final String label;
  final Widget icon;
  final Color? bg;
  final Color? fg;
  final VoidCallback onTap;

  const _UniformShareButtonData({
    required this.label,
    required this.icon,
    this.bg,
    this.fg,
    required this.onTap,
  });
}

class _UniformShareButton extends StatelessWidget {
  final _UniformShareButtonData data;
  const _UniformShareButton({required this.data});

  @override
  Widget build(BuildContext context) {
    final bgColor = data.bg ?? Theme.of(context).cardColor;
    final fgColor = data.fg ?? Theme.of(context).textTheme.bodyMedium?.color;
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: data.onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: data.bg == null ? Border.all(color: Theme.of(context).dividerColor) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(width: 20, height: 20, child: Center(child: data.icon)),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  data.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: fgColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
