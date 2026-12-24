import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/calendar_stickers.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/calendar_models.dart';
import '../share_and_maps/map_selector_dialog.dart';
import '../share_and_maps/smart_share_sheet.dart';
import 'event_editor_dialog.dart';

/// 데스크탑(마우스 우클릭) + 모바일(약 1초 꾹 누르기 + 햅틱 진동) 통합 컨텍스트 메뉴 트리거
class CalendarContextTrigger extends StatefulWidget {
  final Widget child;
  final void Function(Offset globalPosition) onOpenMenu;
  final Duration mobileHoldDuration;

  const CalendarContextTrigger({
    super.key,
    required this.child,
    required this.onOpenMenu,
    this.mobileHoldDuration = const Duration(milliseconds: 900),
  });

  @override
  State<CalendarContextTrigger> createState() => _CalendarContextTriggerState();
}

class _CalendarContextTriggerState extends State<CalendarContextTrigger> {
  static int _lastMenuTriggeredMs = 0;
  Timer? _holdTimer;
  Offset? _downPosition;

  bool get _isMobileOS =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  void _cancelHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _downPosition = null;
  }

  void _triggerMenuGuarded(Offset pos) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastMenuTriggeredMs < 400) return;
    _lastMenuTriggeredMs = nowMs;
    widget.onOpenMenu(pos);
  }

  @override
  Widget build(BuildContext context) {
    Widget content = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapUp: (details) {
        _triggerMenuGuarded(details.globalPosition);
      },
      child: widget.child,
    );

    if (_isMobileOS) {
      content = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _cancelHold();
          _downPosition = event.position;
          _holdTimer = Timer(widget.mobileHoldDuration, () {
            if (!mounted || _downPosition == null) return;
            final pos = _downPosition!;
            _cancelHold();
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            if (nowMs - _lastMenuTriggeredMs < 400) return;
            _lastMenuTriggeredMs = nowMs;
            HapticFeedback.mediumImpact();
            widget.onOpenMenu(pos);
          });
        },
        onPointerMove: (event) {
          if (_downPosition != null && (event.position - _downPosition!).distance > 14) {
            _cancelHold();
          }
        },
        onPointerUp: (_) => _cancelHold(),
        onPointerCancel: (_) => _cancelHold(),
        child: content,
      );
    }

    return content;
  }
}

/// 전 플랫폼 하이브리드 드래그 + 컨텍스트 메뉴 래퍼:
/// - 데스크탑(macOS/Windows): 마우스 좌클릭 즉시 드래그 이동 + 우클릭 컨텍스트 메뉴
/// - 모바일(iOS/Android): 0.45초 누른 뒤 끌면 드래그 이동(손가락 위로 카드 부상) / 움직이지 않고 0.95초 유지 시 컨텍스트 메뉴
class CalendarDraggableContextItem extends StatefulWidget {
  final String dragData;
  final Widget child;
  final Widget dragFeedback;
  final void Function(Offset globalPosition) onOpenMenu;
  final VoidCallback? onDragStarted;
  final VoidCallback? onDragEnded;

  const CalendarDraggableContextItem({
    super.key,
    required this.dragData,
    required this.child,
    required this.dragFeedback,
    required this.onOpenMenu,
    this.onDragStarted,
    this.onDragEnded,
  });

  @override
  State<CalendarDraggableContextItem> createState() => _CalendarDraggableContextItemState();
}

class _CalendarDraggableContextItemState extends State<CalendarDraggableContextItem> {
  Timer? _stationaryMenuTimer;
  Offset? _dragOrigin;
  bool _hasMovedBeyondSlop = false;

  bool get _isMobileOS =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  @override
  void dispose() {
    _stationaryMenuTimer?.cancel();
    super.dispose();
  }

  void _cancelMenuTimer() {
    _stationaryMenuTimer?.cancel();
    _stationaryMenuTimer = null;
  }

  @override
  Widget build(BuildContext context) {
    if (!_isMobileOS) {
      // 데스크탑: 좌클릭 즉시 드래그 + 우클릭 컨텍스트 메뉴
      return Draggable<String>(
        data: widget.dragData,
        onDragStarted: widget.onDragStarted,
        onDragEnd: (_) => widget.onDragEnded?.call(),
        feedback: widget.dragFeedback,
        child: CalendarContextTrigger(
          onOpenMenu: widget.onOpenMenu,
          child: widget.child,
        ),
      );
    }

    // 모바일(iOS/Android): 0.45초 들림 후 끌면 드래그 이동, 정지 상태로 +0.5초(총 0.95초) 유지 시 컨텍스트 메뉴
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        _dragOrigin = e.position;
        _hasMovedBeyondSlop = false;
      },
      child: LongPressDraggable<String>(
        data: widget.dragData,
        delay: const Duration(milliseconds: 450),
        hapticFeedbackOnStart: true,
        feedbackOffset: const Offset(0, -40),
        feedback: Transform.translate(
          offset: const Offset(0, -34),
          child: widget.dragFeedback,
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: widget.child),
        onDragStarted: () {
          widget.onDragStarted?.call();
          _cancelMenuTimer();
          _stationaryMenuTimer = Timer(const Duration(milliseconds: 500), () {
            if (!mounted || _hasMovedBeyondSlop || _dragOrigin == null) return;
            final pos = _dragOrigin!;
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            if (nowMs - _CalendarContextTriggerState._lastMenuTriggeredMs < 400) return;
            _CalendarContextTriggerState._lastMenuTriggeredMs = nowMs;
            HapticFeedback.mediumImpact();
            widget.onOpenMenu(pos);
          });
        },
        onDragUpdate: (details) {
          if (_dragOrigin != null && (details.globalPosition - _dragOrigin!).distance > 14) {
            _hasMovedBeyondSlop = true;
            _cancelMenuTimer();
          }
        },
        onDragEnd: (_) {
          _cancelMenuTimer();
          widget.onDragEnded?.call();
        },
        onDraggableCanceled: (_, _) {
          _cancelMenuTimer();
          widget.onDragEnded?.call();
        },
        child: widget.child,
      ),
    );
  }
}

RelativeRect _menuPositionFromOffset(BuildContext context, Offset globalPosition) {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  return RelativeRect.fromRect(
    Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
    Offset.zero & overlay.size,
  );
}

const List<String> _quickStickerIds = ['star', 'fire', 'plane', 'cake', 'med'];

/// 일정(CalendarEvent) 컨텍스트 메뉴 (기본 목록 + 카테고리 빠른 변경 + D-Day 토글)
Future<void> showEventContextMenu({
  required BuildContext context,
  required WidgetRef ref,
  required CalendarEvent event,
  required Offset globalPosition,
}) async {
  final state = ref.read(appStateProvider);
  final notifier = ref.read(appStateProvider.notifier);
  final l10n = AppL10n.of(context);
  // 반복 전개된 인스턴스라도 원본 이벤트를 정확히 조회
  final masterEvent = state.events.firstWhere(
    (e) => e.id == event.id,
    orElse: () => event,
  );
  final isRecurring = (masterEvent.rrule != null && masterEvent.rrule!.isNotEmpty) || masterEvent.isLunar;
  final hasLocation = masterEvent.locationName != null && masterEvent.locationName!.trim().isNotEmpty;

  final selected = await showMenu<String>(
    context: context,
    position: _menuPositionFromOffset(context, globalPosition),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    items: <PopupMenuEntry<String>>[
      // 헤더: 제목 + 반복 여부 안내
      PopupMenuItem<String>(
        enabled: false,
        height: 36,
        child: Row(
          children: [
            if (masterEvent.stickerId != null) ...[
              CalendarStickerBadge(stickerId: masterEvent.stickerId!, size: 18),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                masterEvent.title,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isRecurring)
              Text(
                l10n.t('반복', 'Repeat'),
                style: const TextStyle(fontSize: 10.5, color: AppColors.primary, fontWeight: FontWeight.w700),
              ),
          ],
        ),
      ),
      // ① 상단 빠른 스티커 바
      PopupMenuItem<String>(
        enabled: false,
        height: 44,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ..._quickStickerIds.map((sid) {
              final active = masterEvent.stickerId == sid;
              return InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () {
                  Navigator.of(context).pop();
                  notifier.setEventSticker(masterEvent.id, active ? null : sid);
                },
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: active ? Border.all(color: AppColors.primary, width: 2) : null,
                  ),
                  child: CalendarStickerBadge(stickerId: sid, size: 22),
                ),
              );
            }),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () {
                Navigator.of(context).pop();
                notifier.setEventSticker(masterEvent.id, null);
              },
              child: Tooltip(
                message: l10n.t('스티커 해제', 'Clear sticker'),
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Icon(Icons.close_rounded, size: 14, color: Theme.of(context).hintColor),
                ),
              ),
            ),
          ],
        ),
      ),
      const PopupMenuDivider(height: 8),
      // 1. 필수 일정 강조 토글
      PopupMenuItem<String>(
        value: 'toggle_must_keep',
        child: Row(
          children: [
            Icon(
              masterEvent.isMustKeep ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 19,
              color: const Color(0xFFDC2626),
            ),
            const SizedBox(width: 10),
            Text(
              masterEvent.isMustKeep
                  ? l10n.t('필수 일정 강조 끄기', 'Remove Must-Keep')
                  : l10n.t('★ 필수 일정으로 강조', '★ Mark as Must-Keep'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          ],
        ),
      ),
      // 1-2. 일정 취소 표시 토글 (삭제 대신 취소선 유지 · 알림 자동 해제)
      PopupMenuItem<String>(
        value: 'toggle_cancelled',
        child: Row(
          children: [
            Icon(
              masterEvent.isCancelled ? Icons.restore_rounded : Icons.event_busy_rounded,
              size: 19,
              color: masterEvent.isCancelled ? AppColors.emerald : Colors.grey,
            ),
            const SizedBox(width: 10),
            Text(
              masterEvent.isCancelled
                  ? l10n.t('일정 취소 해제 (복원)', 'Restore Cancelled Event')
                  : l10n.t('일정 취소 표시 (취소선)', 'Mark as Cancelled'),
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
      // 2. 바로 수정하기
      PopupMenuItem<String>(
        value: 'edit',
        child: Row(
          children: [
            const Icon(Icons.edit_outlined, size: 19),
            const SizedBox(width: 10),
            Text(l10n.t('바로 수정하기', 'Edit Event'), style: const TextStyle(fontSize: 13.5)),
          ],
        ),
      ),
      // 3. 내일로 미루기 (+1일)
      PopupMenuItem<String>(
        value: 'postpone_tomorrow',
        child: Row(
          children: [
            const Icon(Icons.event_repeat_rounded, size: 19, color: AppColors.primary),
            const SizedBox(width: 10),
            Text(l10n.t('내일로 미루기 (+1일)', 'Move to Next Day (+1d)'), style: const TextStyle(fontSize: 13.5)),
          ],
        ),
      ),
      // 3-2. 다른 날짜로 이동 (달력 탭 정밀 이동 모드)
      PopupMenuItem<String>(
        value: 'move_pick_date',
        child: Row(
          children: [
            const Icon(Icons.drive_file_move_outline, size: 19, color: AppColors.sky),
            const SizedBox(width: 10),
            Text(l10n.t('다른 날짜로 이동 (날짜 탭)', 'Move to Another Date'), style: const TextStyle(fontSize: 13.5)),
          ],
        ),
      ),
      // 4. 일정 복사하기 (원하는 날짜에 연속 붙여넣기)
      PopupMenuItem<String>(
        value: 'copy',
        child: Row(
          children: [
            const Icon(Icons.copy_rounded, size: 19, color: AppColors.primary),
            const SizedBox(width: 10),
            Text(l10n.t('일정 복사하기 (원하는 날짜에 붙여넣기)', 'Copy Event (Paste to any date)'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
      // 추가 3: D-Day 배지 토글
      PopupMenuItem<String>(
        value: 'toggle_dday',
        child: Row(
          children: [
            Icon(
              masterEvent.showDday ? Icons.hourglass_bottom_rounded : Icons.hourglass_empty_rounded,
              size: 19,
              color: AppColors.coral,
            ),
            const SizedBox(width: 10),
            Text(
              masterEvent.showDday ? l10n.t('D-Day 배지 끄기', 'Hide D-Day Badge') : l10n.t('D-Day 배지 표시 켜기', 'Show D-Day Badge'),
              style: const TextStyle(fontSize: 13.5),
            ),
          ],
        ),
      ),
      // 추가 2: 카테고리 빠른 변경 (인라인 도트 칩 행)
      PopupMenuItem<String>(
        enabled: false,
        height: 44,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Text(l10n.t('카테고리:', 'Category:'), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.grey)),
              const SizedBox(width: 6),
              ...state.categories.map((cat) {
                final sel = masterEvent.categoryId == cat.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      Navigator.of(context).pop();
                      notifier.changeEventCategory(masterEvent.id, cat.id);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: sel ? cat.color : cat.color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        l10n.categoryName(cat.name),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: sel ? Colors.white : cat.color,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
      // 5. 스마트 카드 공유 / 예약 공유
      PopupMenuItem<String>(
        value: 'share',
        child: Row(
          children: [
            const Icon(Icons.share_rounded, size: 19, color: AppColors.primary),
            const SizedBox(width: 10),
            Text(l10n.t('일정 공유 · 예약 발송', 'Share / Schedule Send'), style: const TextStyle(fontSize: 13.5)),
          ],
        ),
      ),
      // 6. 4대 지도 앱으로 보기 (장소 있을 때만)
      if (hasLocation)
        PopupMenuItem<String>(
          value: 'maps',
          child: Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 19, color: AppColors.emerald),
              const SizedBox(width: 10),
              Text(l10n.t('4대 지도 앱으로 보기', 'Open in Maps'), style: const TextStyle(fontSize: 13.5)),
            ],
          ),
        ),
      const PopupMenuDivider(height: 8),
      // 7. 삭제하기
      PopupMenuItem<String>(
        value: 'delete',
        child: Row(
          children: [
            const Icon(Icons.delete_outline_rounded, size: 19, color: AppColors.coral),
            const SizedBox(width: 10),
            Text(l10n.t('삭제하기', 'Delete'), style: const TextStyle(color: AppColors.coral, fontWeight: FontWeight.w700, fontSize: 13.5)),
          ],
        ),
      ),
    ],
  );

  if (selected == null || !context.mounted) return;
  switch (selected) {
    case 'toggle_must_keep':
      notifier.toggleEventMustKeep(masterEvent.id);
      break;
    case 'toggle_cancelled':
      notifier.toggleEventCancelled(masterEvent.id);
      break;
    case 'edit':
      await showEventOrTodoEditor(context, initialDate: masterEvent.startDateOnly, existingEvent: masterEvent);
      break;
    case 'postpone_tomorrow':
      notifier.moveEventToDate(masterEvent.id, masterEvent.startDateOnly.add(const Duration(days: 1)));
      break;
    case 'move_pick_date':
      notifier.startPendingMove(id: masterEvent.id, title: masterEvent.title, isTodo: false);
      break;
    case 'copy':
      notifier.copyEventToClipboard(masterEvent.id);
      break;
    case 'toggle_dday':
      notifier.toggleEventDday(masterEvent.id);
      break;
    case 'share':
      await showSmartShareSheet(context, masterEvent);
      break;
    case 'maps':
      if (hasLocation) {
        await showFourMapsSelectorDialog(context, masterEvent.locationName!);
      }
      break;
    case 'delete':
      notifier.deleteEvent(masterEvent.id);
      break;
  }
}

/// 할 일(TodoItem) 컨텍스트 메뉴 (기본 목록 + 카테고리 빠른 변경)
Future<void> showTodoContextMenu({
  required BuildContext context,
  required WidgetRef ref,
  required TodoItem todo,
  required Offset globalPosition,
}) async {
  final state = ref.read(appStateProvider);
  final notifier = ref.read(appStateProvider.notifier);

  final selected = await showMenu<String>(
    context: context,
    position: _menuPositionFromOffset(context, globalPosition),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    items: <PopupMenuEntry<String>>[
      PopupMenuItem<String>(
        enabled: false,
        height: 34,
        child: Row(
          children: [
            if (todo.stickerId != null) ...[
              CalendarStickerBadge(stickerId: todo.stickerId!, size: 18),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                todo.title,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      PopupMenuItem<String>(
        enabled: false,
        height: 44,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ..._quickStickerIds.map((sid) {
              final active = todo.stickerId == sid;
              return InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () {
                  Navigator.of(context).pop();
                  notifier.setTodoSticker(todo.id, active ? null : sid);
                },
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: active ? Border.all(color: AppColors.primary, width: 2) : null,
                  ),
                  child: CalendarStickerBadge(stickerId: sid, size: 22),
                ),
              );
            }),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () {
                Navigator.of(context).pop();
                notifier.setTodoSticker(todo.id, null);
              },
              child: CircleAvatar(
                radius: 12,
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Icon(Icons.close_rounded, size: 14, color: Theme.of(context).hintColor),
              ),
            ),
          ],
        ),
      ),
      const PopupMenuDivider(height: 8),
      PopupMenuItem<String>(
        value: 'toggle_done',
        child: Row(
          children: [
            Icon(
              todo.isCompleted ? Icons.check_box_outline_blank_rounded : Icons.check_box_rounded,
              size: 19,
              color: AppColors.emerald,
            ),
            const SizedBox(width: 10),
            Text(todo.isCompleted ? '미완료로 되돌리기' : '완료 처리하기', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
      PopupMenuItem<String>(
        value: 'toggle_must_keep',
        child: Row(
          children: [
            Icon(
              todo.isMustKeep ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 19,
              color: const Color(0xFFDC2626),
            ),
            const SizedBox(width: 10),
            Text(
              todo.isMustKeep ? '필수 할 일 강조 끄기' : '★ 필수 할 일로 강조',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          ],
        ),
      ),
      const PopupMenuItem<String>(
        value: 'edit',
        child: Row(
          children: [
            Icon(Icons.edit_outlined, size: 19),
            SizedBox(width: 10),
            Text('바로 수정하기', style: TextStyle(fontSize: 13.5)),
          ],
        ),
      ),
      const PopupMenuItem<String>(
        value: 'postpone_tomorrow',
        child: Row(
          children: [
            Icon(Icons.event_repeat_rounded, size: 19, color: AppColors.primary),
            SizedBox(width: 10),
            Text('내일로 미루기 (+1일)', style: TextStyle(fontSize: 13.5)),
          ],
        ),
      ),
      const PopupMenuItem<String>(
        value: 'move_pick_date',
        child: Row(
          children: [
            Icon(Icons.drive_file_move_outline, size: 19, color: AppColors.sky),
            SizedBox(width: 10),
            Text('다른 날짜로 이동 (날짜 탭)', style: TextStyle(fontSize: 13.5)),
          ],
        ),
      ),
      const PopupMenuItem<String>(
        value: 'copy',
        child: Row(
          children: [
            Icon(Icons.copy_rounded, size: 19, color: AppColors.primary),
            SizedBox(width: 10),
            Text('할 일 복사하기 (원하는 날짜에 붙여넣기)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
      PopupMenuItem<String>(
        enabled: false,
        height: 44,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              const Text('카테고리:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.grey)),
              const SizedBox(width: 6),
              ...state.categories.map((cat) {
                final sel = todo.categoryId == cat.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      Navigator.of(context).pop();
                      notifier.changeTodoCategory(todo.id, cat.id);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: sel ? cat.color : cat.color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        cat.name,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: sel ? Colors.white : cat.color,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
      const PopupMenuItem<String>(
        value: 'share',
        child: Row(
          children: [
            Icon(Icons.share_rounded, size: 19, color: AppColors.primary),
            SizedBox(width: 10),
            Text('할 일 카드 공유 / 예약 공유', style: TextStyle(fontSize: 13.5)),
          ],
        ),
      ),
      const PopupMenuDivider(height: 8),
      const PopupMenuItem<String>(
        value: 'delete',
        child: Row(
          children: [
            Icon(Icons.delete_outline_rounded, size: 19, color: AppColors.coral),
            SizedBox(width: 10),
            Text('삭제하기', style: TextStyle(color: AppColors.coral, fontWeight: FontWeight.w700, fontSize: 13.5)),
          ],
        ),
      ),
    ],
  );

  if (selected == null || !context.mounted) return;
  switch (selected) {
    case 'toggle_done':
      notifier.toggleTodoCompleted(todo.id);
      break;
    case 'toggle_must_keep':
      notifier.toggleTodoMustKeep(todo.id);
      break;
    case 'edit':
      await showEventOrTodoEditor(context, initialDate: todo.dueDateOnly, existingTodo: todo);
      break;
    case 'postpone_tomorrow':
      notifier.moveTodoToDate(todo.id, todo.dueDateOnly.add(const Duration(days: 1)));
      break;
    case 'move_pick_date':
      notifier.startPendingMove(id: todo.id, title: todo.title, isTodo: true);
      break;
    case 'copy':
      notifier.copyTodoToClipboard(todo.id);
      break;
    case 'share':
      await showTodoSmartShareSheet(context, todo);
      break;
    case 'delete':
      notifier.deleteTodo(todo.id);
      break;
  }
}

/// 추가 6: 달력 빈 날짜 칸 우클릭 / 모바일 약 1초 꾹 누르기 메뉴
Future<void> showEmptyDayContextMenu({
  required BuildContext context,
  required WidgetRef ref,
  required DateTime day,
  required Offset globalPosition,
}) async {
  final state = ref.read(appStateProvider);
  final notifier = ref.read(appStateProvider.notifier);
  final l10n = AppL10n.of(context);
  final dayOnly = DateTime(day.year, day.month, day.day);
  notifier.selectDate(dayOnly);

  final selected = await showMenu<String>(
    context: context,
    position: _menuPositionFromOffset(context, globalPosition),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    items: <PopupMenuEntry<String>>[
      PopupMenuItem<String>(
        enabled: false,
        height: 34,
        child: Text(
          l10n.t('${l10n.formatMonthDayWeekday(dayOnly)} 빠른 등록', 'Quick Add · ${l10n.formatMonthDayWeekday(dayOnly)}'),
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.primary),
        ),
      ),
      const PopupMenuDivider(height: 8),
      if (state.copiedItem != null) ...[
        PopupMenuItem<String>(
          value: 'paste_here',
          child: Row(
            children: [
              const Icon(Icons.content_paste_go_rounded, size: 19, color: AppColors.emerald),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.t("여기에 '${state.copiedItem!.title}' 붙여넣기", "Paste '${state.copiedItem!.title}' here"),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.emerald,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 8),
      ],
      PopupMenuItem<String>(
        value: 'new_event',
        child: Row(
          children: [
            const Icon(Icons.event_rounded, size: 19, color: AppColors.sky),
            const SizedBox(width: 10),
            Text(l10n.t('이 날짜에 새 일정 추가', 'New Event on this date'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
      PopupMenuItem<String>(
        value: 'new_todo',
        child: Row(
          children: [
            const Icon(Icons.check_box_rounded, size: 19, color: AppColors.amberDark),
            const SizedBox(width: 10),
            Text(l10n.t('이 날짜에 새 할 일 추가', 'New To-Do on this date'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
      PopupMenuItem<String>(
        value: 'new_ai',
        child: Row(
          children: [
            const Icon(Icons.content_paste_go_rounded, size: 19, color: AppColors.primary),
            const SizedBox(width: 10),
            Text(l10n.t('문장 붙여넣기로 등록', 'Paste Text to Event'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      if (state.templates.isNotEmpty) ...[
        const PopupMenuDivider(height: 8),
        PopupMenuItem<String>(
          enabled: false,
          height: 44,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text(l10n.t('도장:', 'Stamps:'), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.grey)),
                const SizedBox(width: 6),
                ...state.templates.map((tpl) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        Navigator.of(context).pop();
                        notifier.selectDate(dayOnly);
                        notifier.applyTemplateToSelectedDate(tpl);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tpl.name,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ],
    ],
  );

  if (selected == null || !context.mounted) return;
  switch (selected) {
    case 'paste_here':
      notifier.pasteCopiedItemToDate(dayOnly);
      break;
    case 'new_event':
      await showEventOrTodoEditor(context, initialDate: dayOnly);
      break;
    case 'new_todo':
      await showEventOrTodoEditor(context, initialDate: dayOnly, startAsTodo: true);
      break;
    case 'new_ai':
      await showEventOrTodoEditor(context, initialDate: dayOnly, startWithAiInput: true);
      break;
  }
}
