import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/html_description_cleaner.dart';
import '../../core/widgets/calendar_stickers.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/calendar_engine/reminder_scheduler.dart';
import '../../domain/calendar_engine/smart_suggestion_engine.dart';
import '../../domain/calendar_engine/spanning_layout.dart';
import '../../domain/models/calendar_models.dart';
import '../ai_capture/ai_extractor_service.dart';
import '../settings/anniversary_report_card.dart';
import '../share_and_maps/smart_share_sheet.dart';
import '../tracker/reverse_planner_sheet.dart';

/// Google Calendar 표준 일정 입력 + To-Do(마감일·미리 알림) + AI 텍스트 빠른 파싱 다이얼로그
Future<void> showEventOrTodoEditor(
  BuildContext context, {
  required DateTime initialDate,
  CalendarEvent? existingEvent,
  TodoItem? existingTodo,
  String? initialCalendarId,
  String? initialCategoryId,
  String? initialTitle,
  String? initialDescription,
  String? initialAiText,
  TimeOfDay? initialStartTime,
  TimeOfDay? initialEndTime,
  bool startAsTodo = false,
  bool startWithAiInput = false,
}) async {
  final shareTarget = await showAdaptiveModal<({CalendarEvent? event, TodoItem? todo})?>(
    context: context,
    maxWidth: 600,
    builder: (ctx) => _EditorSheet(
      initialDate: initialDate,
      existingEvent: existingEvent,
      existingTodo: existingTodo,
      initialCalendarId: initialCalendarId,
      initialCategoryId: initialCategoryId,
      initialTitle: initialTitle,
      initialDescription: initialDescription,
      initialAiText: initialAiText,
      initialStartTime: initialStartTime,
      initialEndTime: initialEndTime,
      startAsTodo: startAsTodo,
      startWithAiInput: startWithAiInput,
    ),
  );
  if (shareTarget == null || !context.mounted) return;
  if (shareTarget.event != null) {
    await showSmartShareSheet(context, shareTarget.event!);
  } else if (shareTarget.todo != null) {
    await showTodoSmartShareSheet(context, shareTarget.todo!);
  }
}

class _EditorSheet extends ConsumerStatefulWidget {
  final DateTime initialDate;
  final CalendarEvent? existingEvent;
  final TodoItem? existingTodo;
  final String? initialCalendarId;
  final String? initialCategoryId;
  final String? initialTitle;
  final String? initialDescription;
  final String? initialAiText;
  final TimeOfDay? initialStartTime;
  final TimeOfDay? initialEndTime;
  final bool startAsTodo;
  final bool startWithAiInput;

  const _EditorSheet({
    required this.initialDate,
    this.existingEvent,
    this.existingTodo,
    this.initialCalendarId,
    this.initialCategoryId,
    this.initialTitle,
    this.initialDescription,
    this.initialAiText,
    this.initialStartTime,
    this.initialEndTime,
    required this.startAsTodo,
    required this.startWithAiInput,
  });

  @override
  ConsumerState<_EditorSheet> createState() => _EditorSheetState();
}

class _EditorSheetState extends ConsumerState<_EditorSheet> {
  late bool _isTodo;
  late TextEditingController _titleCtrl;
  late TextEditingController _locationCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _aiPasteCtrl;

  late bool _isAllDay;
  late DateTime _startDate;
  late DateTime _endDate;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late String _calendarId;
  late String _categoryId;
  late bool _isLunar;
  late bool _showDday;
  late bool _isMustKeep;
  String? _stickerId;
  late int _emphasisColorValue;
  AnniversaryKind? _anniversaryKind;
  DateTime? _anniversaryOriginDate;
  late List<GiftHistoryEntry> _giftHistory;
  late bool _isCancelled;
  late String _rrule;
  late List<int> _eventReminders;
  late List<String> _todoReminders;
  String? _todoDueTime;
  late String _todoRepeatRule;
  late bool _todoAutoRollover;
  late TextEditingController _todoAmountCtrl;

  @override
  void initState() {
    super.initState();
    final state = ref.read(appStateProvider);
    _isTodo = widget.existingTodo != null || widget.startAsTodo;

    final ev = widget.existingEvent;
    final td = widget.existingTodo;

    _titleCtrl = TextEditingController(text: ev?.title ?? td?.title ?? widget.initialTitle ?? '');
    _titleCtrl.addListener(_onTitleChanged);
    _locationCtrl = TextEditingController(text: ev?.locationName ?? '');
    _descCtrl = TextEditingController(
      text: HtmlDescriptionCleaner.clean(ev?.description ?? td?.memo ?? widget.initialDescription),
    );
    _aiPasteCtrl = TextEditingController(text: widget.initialAiText ?? '');

    _isAllDay = ev?.isAllDay ?? false;
    _startDate = ev?.startDateOnly ?? td?.dueDateOnly ?? widget.initialDate;
    _endDate = ev?.endDateOnly ?? widget.initialDate;
    _startTime = ev != null
        ? TimeOfDay(hour: ev.startAt.hour, minute: ev.startAt.minute)
        : (widget.initialStartTime ?? const TimeOfDay(hour: 14, minute: 0));
    _endTime = ev != null
        ? TimeOfDay(hour: ev.endAt.hour, minute: ev.endAt.minute)
        : (widget.initialEndTime ?? const TimeOfDay(hour: 15, minute: 30));

    final visibleCalendars = state.calendars.where((c) => !c.isAutoDeduplicated).toList();
    final fallbackCalId = state.calendars.isNotEmpty ? state.calendars.first.id : 'cal_google_primary';
    final rawCalId = ev?.calendarId ?? td?.calendarId ?? widget.initialCalendarId ?? fallbackCalId;
    _calendarId = visibleCalendars.any((c) => c.id == rawCalId)
        ? rawCalId
        : (visibleCalendars.isNotEmpty ? visibleCalendars.first.id : fallbackCalId);

    final fallbackCatId = state.categories.isNotEmpty ? state.categories.first.id : 'cat_personal';
    final rawCatId = ev?.categoryId ?? td?.categoryId ?? widget.initialCategoryId ?? fallbackCatId;
    _categoryId = state.categories.any((c) => c.id == rawCatId)
        ? rawCatId
        : fallbackCatId;

    _isLunar = ev?.isLunar ?? false;
    _showDday = ev?.showDday ?? false;
    _isMustKeep = ev?.isMustKeep ?? td?.isMustKeep ?? false;
    _stickerId = ev?.stickerId ?? td?.stickerId;
    _emphasisColorValue = ev?.emphasisColorValue ??
        td?.emphasisColorValue ??
        CalendarStickerCatalog.defaultMustKeepColorValue;
    _anniversaryKind = ev?.anniversaryKind;
    _anniversaryOriginDate = ev?.anniversaryOriginDate;
    _giftHistory = [...(ev?.giftHistory ?? const [])];
    _isCancelled = ev?.isCancelled ?? false;
    _rrule = (ev?.rrule != null && ev!.rrule!.trim().isNotEmpty) ? ev.rrule! : 'NONE';
    _eventReminders = [...(ev?.reminderMinutes ?? const [30])];
    _todoReminders = [...(td?.reminders ?? ['하루 전 09:00', '당일 09:00'])];
    _todoDueTime = td?.dueTime;
    _todoRepeatRule = td?.repeatRule ?? 'NONE';
    _todoAutoRollover = td?.autoRollover ?? true;
    _todoAmountCtrl = TextEditingController(
      text: td?.amountWon != null ? '${td!.amountWon}' : '',
    );
  }

  void _onTitleChanged() {
    if (mounted && widget.existingEvent == null && widget.existingTodo == null) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _titleCtrl.removeListener(_onTitleChanged);
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _descCtrl.dispose();
    _aiPasteCtrl.dispose();
    _todoAmountCtrl.dispose();
    super.dispose();
  }

  /// 온디바이스 한국어 NLP + Gemini Flash 하이브리드 AI 추출 실행
  Future<void> _runLocalAiExtraction() async {
    final text = _aiPasteCtrl.text.trim();
    if (text.isEmpty) return;

    final state = ref.read(appStateProvider);
    final extracted = await AiExtractorService.extract(
      rawText: text,
      referenceDate: state.selectedDate,
      geminiApiKey: state.geminiApiKey,
    );

    if (!mounted) return;
    setState(() {
      _isTodo = extracted.isTodo;
      _titleCtrl.text = extracted.title;
      _isAllDay = extracted.isAllDay;
      _startDate = extracted.startDate;
      _endDate = extracted.endDate;
      _startTime = TimeOfDay(hour: extracted.startHour, minute: extracted.startMinute);
      _endTime = TimeOfDay(hour: extracted.endHour, minute: extracted.endMinute);
      if (state.categories.any((c) => c.id == extracted.categoryId)) {
        _categoryId = extracted.categoryId;
      }
      if (extracted.location != null) {
        _locationCtrl.text = extracted.location!;
      }
      _todoDueTime = extracted.dueTime;
      _descCtrl.text = '메시지 원문: $text';
    });

    ref.read(appStateProvider.notifier).consumeAiUsage();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('AI가 날짜 · 시간 · 장소 · 카테고리를 자동으로 채웠습니다.')),
    );
  }

  DateTime _combine(DateTime d, TimeOfDay t) => DateTime(d.year, d.month, d.day, t.hour, t.minute);

  void _save({bool shareAfterSave = false}) {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('제목을 입력해 주세요.')),
      );
      return;
    }

    final notifier = ref.read(appStateProvider.notifier);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    CalendarEvent? savedEvent;
    TodoItem? savedTodo;

    if (_isTodo) {
      final todo = TodoItem(
        id: widget.existingTodo?.id ?? const Uuid().v4(),
        calendarId: _calendarId,
        categoryId: _categoryId,
        title: title,
        memo: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        dueDate: _startDate,
        dueTime: _todoDueTime,
        autoRollover: _todoAutoRollover,
        repeatRule: _todoRepeatRule == 'NONE' ? null : _todoRepeatRule,
        amountWon: int.tryParse(_todoAmountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')),
        reminders: _todoReminders,
        isMustKeep: _isMustKeep,
        stickerId: _stickerId,
        emphasisColorValue: _isMustKeep ? _emphasisColorValue : null,
        isCompleted: widget.existingTodo?.isCompleted ?? false,
        updatedAtMs: nowMs,
      );
      notifier.saveTodo(todo);
      savedTodo = todo;
    } else {
      final startAt = _isAllDay ? _startDate : _combine(_startDate, _startTime);
      var endAt = _isAllDay ? _endDate : _combine(_endDate, _endTime);
      if (endAt.isBefore(startAt)) {
        endAt = _isAllDay ? startAt : startAt.add(const Duration(hours: 1));
      }
      final event = CalendarEvent(
        id: widget.existingEvent?.id ?? const Uuid().v4(),
        calendarId: _calendarId,
        categoryId: _categoryId,
        title: title,
        isAllDay: _isAllDay,
        startAt: startAt,
        endAt: endAt,
        rrule: _rrule == 'NONE' ? null : _rrule,
        isLunar: _isLunar,
        lunarLabel: _isLunar ? '음력 반복' : null,
        locationName: _locationCtrl.text.trim().isEmpty ? null : _locationCtrl.text.trim(),
        description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        reminderMinutes: _eventReminders,
        showDday: _showDday,
        isMustKeep: _isMustKeep,
        stickerId: _stickerId,
        emphasisColorValue: _isMustKeep ? _emphasisColorValue : null,
        anniversaryKind: _anniversaryKind,
        anniversaryOriginDate: _anniversaryKind != null ? _anniversaryOriginDate : null,
        giftHistory: _anniversaryKind != null ? _giftHistory : const [],
        isCancelled: _isCancelled,
        updatedAtMs: nowMs,
      );
      notifier.saveEvent(event);
      savedEvent = event;
    }

    Navigator.of(context).pop(
      shareAfterSave ? (event: savedEvent, todo: savedTodo) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    final l10n = AppL10n.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controlBorderColor =
        isDark ? AppColors.darkControlBorder : AppColors.lightControlBorder;
    final controlFillColor =
        isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final conflicts = !_isTodo
        ? CalendarLayoutEngine.findConflicts(
            startAt: _combine(_startDate, _startTime),
            endAt: _combine(_endDate, _endTime),
            isAllDay: _isAllDay,
            existingEvents: state.visibleEvents,
            excludeEventId: widget.existingEvent?.id,
          )
        : const <CalendarEvent>[];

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
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.existingEvent != null || widget.existingTodo != null
                      ? l10n.t('항목 수정', 'Edit Item')
                      : l10n.t('새 일정 / 할 일 등록', 'New Event / To-Do'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                if (widget.startWithAiInput)
                  Chip(
                    label: Text(
                      (state.geminiApiKey != null && state.geminiApiKey!.isNotEmpty)
                          ? l10n.t('Gemini 연동됨', 'Gemini Active')
                          : l10n.t('무료 AI 추출', 'Free AI Parse'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    backgroundColor: AppColors.primarySoft,
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // AI 메시지 붙여넣기 박스
            if (widget.startWithAiInput) ...[
              TextField(
                controller: _aiPasteCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: '카톡 · 문자 · 인스타 DM 내용을 붙여넣어 보세요 (예: 토요일 2시 성수동 카페 미팅)',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.content_paste_go_rounded, color: AppColors.primary),
                    onPressed: _runLocalAiExtraction,
                    tooltip: '문장 분석 실행',
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 일정 vs 할 일 토글
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: false, label: Text(l10n.t('일정', 'Event')), icon: const Icon(Icons.event_rounded)),
                ButtonSegment(value: true, label: Text(l10n.t('할 일 (마감일)', 'To-Do')), icon: const Icon(Icons.check_box_rounded)),
              ],
              selected: {_isTodo},
              onSelectionChanged: (s) => setState(() => _isTodo = s.first),
            ),
            const SizedBox(height: 12),

            // 일정 겹침 자동 경고 배너 (필수 일정과 겹칠 경우 강력 보호 경고 + 빈 시간 자동 조정 버튼 제공)
            if (conflicts.isNotEmpty) ...[
              Builder(
                builder: (context) {
                  final mustKeepConflict = conflicts.where((c) => c.isMustKeep).toList();
                  final isProtected = mustKeepConflict.isNotEmpty;
                  final targetConflict = isProtected ? mustKeepConflict.first : conflicts.first;
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? (isProtected
                              ? const Color(0xFFDC2626).withValues(alpha: 0.18)
                              : AppColors.amber.withValues(alpha: 0.18))
                          : (isProtected ? const Color(0xFFFEF2F2) : AppColors.amberSoft),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isProtected ? const Color(0xFFDC2626) : AppColors.amber,
                        width: isProtected ? 1.8 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isProtected ? Icons.gpp_maybe_rounded : Icons.warning_amber_rounded,
                              color: isProtected ? const Color(0xFFDC2626) : AppColors.amberDark,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isProtected
                                    ? "필수 일정 보호 경고: [★ ${targetConflict.title}] 일정과 시간이 겹칩니다!"
                                    : "일정 겹침 경고: 같은 시간에 '${targetConflict.title}' 일정이 있습니다.",
                                style: TextStyle(
                                  color: isProtected ? const Color(0xFF991B1B) : AppColors.amberDark,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (isProtected) ...[
                          const SizedBox(height: 8),
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                              foregroundColor: Colors.white,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () {
                              final curDur = _combine(_endDate, _endTime)
                                  .difference(_combine(_startDate, _startTime))
                                  .inMinutes
                                  .clamp(30, 240);
                              for (final h in const [9, 10, 11, 13, 14, 15, 16, 17, 19, 20]) {
                                final candStart = DateTime(_startDate.year, _startDate.month, _startDate.day, h, 0);
                                final candEnd = candStart.add(Duration(minutes: curDur));
                                final c = CalendarLayoutEngine.findConflicts(
                                  startAt: candStart,
                                  endAt: candEnd,
                                  isAllDay: false,
                                  existingEvents: state.visibleEvents,
                                  excludeEventId: widget.existingEvent?.id,
                                );
                                if (c.isEmpty) {
                                  setState(() {
                                    _startTime = TimeOfDay(hour: candStart.hour, minute: candStart.minute);
                                    _endTime = TimeOfDay(hour: candEnd.hour, minute: candEnd.minute);
                                  });
                                  break;
                                }
                              }
                            },
                            icon: const Icon(Icons.schedule_rounded, size: 16),
                            label: const Text('다른 빈 시간으로 자동 조정', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],

            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: _isTodo
                    ? l10n.t('할 일 제목', 'To-Do Title')
                    : l10n.t('일정 제목', 'Event Title'),
              ),
            ),
            if (!_isTodo &&
                widget.existingEvent == null &&
                state.enableSmartSuggestions &&
                _titleCtrl.text.trim().isNotEmpty) ...[
              Builder(
                builder: (context) {
                  final autoList = SmartSuggestionEngine.suggestAutocomplete(
                    query: _titleCtrl.text,
                    rawEvents: state.events,
                  );
                  if (autoList.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: autoList.map((s) {
                        final timeLabel = s.isAllDay
                            ? '종일'
                            : '${s.startHour.toString().padLeft(2, '0')}:${s.startMinute.toString().padLeft(2, '0')}';
                        return ActionChip(
                          avatar: const Icon(Icons.history_rounded, size: 15, color: AppColors.primary),
                          label: Text(
                            '${s.title} ($timeLabel${s.locationName != null ? " · ${s.locationName}" : ""})',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          onPressed: () {
                            setState(() {
                              _titleCtrl.text = s.title;
                              _titleCtrl.selection = TextSelection.collapsed(offset: s.title.length);
                              _isAllDay = s.isAllDay;
                              _startTime = TimeOfDay(hour: s.startHour, minute: s.startMinute);
                              final endDt = DateTime(2026, 1, 1, s.startHour, s.startMinute)
                                  .add(Duration(minutes: s.durationMinutes));
                              _endTime = TimeOfDay(hour: endDt.hour, minute: endDt.minute);
                              if (state.categories.any((c) => c.id == s.categoryId)) {
                                _categoryId = s.categoryId;
                              }
                              if (state.calendars.any((c) => c.id == s.calendarId && !c.isAutoDeduplicated)) {
                                _calendarId = s.calendarId;
                              }
                              if (s.locationName != null && s.locationName!.isNotEmpty) {
                                _locationCtrl.text = s.locationName!;
                              }
                              _eventReminders = [...s.reminderMinutes];
                              if (s.suggestedRrule != null) {
                                _rrule = s.suggestedRrule!;
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 12),

            // 날짜 & 시간 (며칠간 일정 지원)
            if (!_isTodo) ...[
              Container(
                decoration: BoxDecoration(
                  color: controlFillColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: controlBorderColor, width: 1.2),
                ),
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  dense: true,
                  title: const Text(
                    '종일 (며칠간 일정은 달력에 선으로 연결 표시)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  value: _isAllDay,
                  onChanged: (v) => setState(() => _isAllDay = v),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _startDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null && mounted) {
                          setState(() {
                            _startDate = picked;
                            if (_endDate.isBefore(_startDate)) _endDate = _startDate;
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text('시작 ${DateFormat('MM.dd').format(_startDate)}'),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Text('→'),
                  ),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _endDate,
                          firstDate: _startDate,
                          lastDate: DateTime(2035),
                        );
                        if (picked != null && mounted) setState(() => _endDate = picked);
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text('종료 ${DateFormat('MM.dd').format(_endDate)}'),
                    ),
                  ),
                ],
              ),
              if (!_isAllDay) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(l10n.t('오늘 19:00', 'Today 19:00'), style: const TextStyle(fontSize: 11.5)),
                      onPressed: () {
                        final now = DateTime.now();
                        final d = DateTime(now.year, now.month, now.day);
                        setState(() {
                          _startDate = d;
                          _endDate = d;
                          _startTime = const TimeOfDay(hour: 19, minute: 0);
                          _endTime = const TimeOfDay(hour: 20, minute: 0);
                        });
                      },
                    ),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(l10n.t('내일 10:00', 'Tom 10:00'), style: const TextStyle(fontSize: 11.5)),
                      onPressed: () {
                        final now = DateTime.now();
                        final d = DateTime(now.year, now.month, now.day + 1);
                        setState(() {
                          _startDate = d;
                          _endDate = d;
                          _startTime = const TimeOfDay(hour: 10, minute: 0);
                          _endTime = const TimeOfDay(hour: 11, minute: 0);
                        });
                      },
                    ),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(l10n.t('주말 14:00', 'Wknd 14:00'), style: const TextStyle(fontSize: 11.5)),
                      onPressed: () {
                        final now = DateTime.now();
                        final daysUntilSat = (DateTime.saturday - now.weekday + 7) % 7;
                        final d = DateTime(now.year, now.month, now.day + (daysUntilSat == 0 ? 7 : daysUntilSat));
                        setState(() {
                          _startDate = d;
                          _endDate = d;
                          _startTime = const TimeOfDay(hour: 14, minute: 0);
                          _endTime = const TimeOfDay(hour: 16, minute: 0);
                        });
                      },
                    ),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('+1시간', style: TextStyle(fontSize: 11.5)),
                      onPressed: () {
                        final startMin = _startTime.hour * 60 + _startTime.minute;
                        final endMin = (_endTime.hour * 60 + _endTime.minute);
                        final nextEnd = ((endMin <= startMin ? startMin + 60 : endMin) + 60).clamp(0, 1439);
                        setState(() {
                          _endTime = TimeOfDay(hour: nextEnd ~/ 60, minute: nextEnd % 60);
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await showTimePicker(context: context, initialTime: _startTime);
                          if (t != null && mounted) setState(() => _startTime = t);
                        },
                        child: Text('시작 ${_startTime.format(context)}'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await showTimePicker(context: context, initialTime: _endTime);
                          if (t != null && mounted) setState(() => _endTime = t);
                        },
                        child: Text('종료 ${_endTime.format(context)}'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              const Text('일정 미리 알림 설정 (복수 선택)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: (_isAllDay
                        ? ReminderScheduler.allDayEventPresets
                        : ReminderScheduler.timedEventPresets)
                    .map((mins) {
                  final sel = _eventReminders.contains(mins);
                  return FilterChip(
                    label: Text(
                      ReminderScheduler.formatEventReminderLabel(mins, isAllDay: _isAllDay),
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: sel,
                    side: BorderSide(
                      color: sel ? primaryColor : controlBorderColor,
                      width: 1.2,
                    ),
                    onSelected: (v) {
                      setState(() {
                        if (v) {
                          _eventReminders.add(mins);
                        } else {
                          _eventReminders.remove(mins);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _startDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null && mounted) setState(() => _startDate = picked);
                      },
                      icon: const Icon(Icons.event_available_rounded, size: 16),
                      label: Text('마감일 ${DateFormat('yyyy.MM.dd').format(_startDate)}'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final t = await showTimePicker(
                          context: context,
                          initialTime: const TimeOfDay(hour: 17, minute: 0),
                        );
                        if (t != null && mounted) {
                          setState(() => _todoDueTime =
                              '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
                        }
                      },
                      icon: const Icon(Icons.access_time_rounded, size: 16),
                      label: Text(_todoDueTime ?? '마감 시간(선택)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text('미리 알림 설정 (복수 선택)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: ReminderScheduler.todoPresets.map((rem) {
                  final sel = _todoReminders.contains(rem);
                  return FilterChip(
                    label: Text(rem, style: const TextStyle(fontSize: 12)),
                    selected: sel,
                    side: BorderSide(
                      color: sel ? primaryColor : controlBorderColor,
                      width: 1.2,
                    ),
                    onSelected: (v) {
                      setState(() {
                        if (v) {
                          _todoReminders.add(rem);
                        } else {
                          _todoReminders.remove(rem);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                borderRadius: AppRadius.dropdownBorder,
                key: ValueKey('ed_todo_rep_$_todoRepeatRule'),
                initialValue: _todoRepeatRule,
                decoration: InputDecoration(
                  labelText: l10n.t('반복 할 일 주기 (완료 시 다음 주기 자동 생성)', 'Recurring To-Do'),
                  prefixIcon: const Icon(Icons.repeat_rounded),
                ),
                items: [
                  DropdownMenuItem(value: 'NONE', child: Text(l10n.t('반복 안 함 (1회성)', 'No Repeat'))),
                  DropdownMenuItem(value: 'DAILY', child: Text(l10n.t('매일 반복', 'Daily'))),
                  DropdownMenuItem(value: 'WEEKLY', child: Text(l10n.t('매주 반복', 'Weekly'))),
                  DropdownMenuItem(value: 'MONTHLY', child: Text(l10n.t('매월 반복', 'Monthly'))),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _todoRepeatRule = v);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _todoAmountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: l10n.t('예정 금액 (원 · 고정비/구독 리마인더 선택 입력)', 'Planned Amount (KRW, Optional)'),
                  prefixIcon: const Icon(Icons.payments_outlined),
                  hintText: '예: 650000',
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: controlFillColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: controlBorderColor, width: 1.2),
                ),
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  dense: true,
                  title: Text(
                    l10n.t('미완료 시 다음 날로 자동 이월', 'Auto-rollover overdue to today'),
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  value: _todoAutoRollover,
                  onChanged: (v) => setState(() => _todoAutoRollover = v),
                ),
              ),
            ],

            const SizedBox(height: 12),
            // 캘린더 & 카테고리 선택
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    borderRadius: AppRadius.dropdownBorder,
                    key: ValueKey('ed_cal_$_calendarId'),
                    isExpanded: true,
                    initialValue: _calendarId,
                    decoration: const InputDecoration(labelText: '소속 캘린더'),
                    items: state.calendars
                        .where((c) => !c.isAutoDeduplicated)
                        .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _calendarId = v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    borderRadius: AppRadius.dropdownBorder,
                    key: ValueKey('ed_cat_$_categoryId'),
                    isExpanded: true,
                    initialValue: _categoryId,
                    decoration: const InputDecoration(labelText: '카테고리'),
                    items: state.categories
                        .map((cat) => DropdownMenuItem(value: cat.id, child: Text(cat.name, overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _categoryId = v);
                    },
                  ),
                ),
              ],
            ),

            if (!_isTodo) ...[
              const SizedBox(height: 12),
              Builder(
                builder: (context) {
                  const presetValues = {
                    'NONE',
                    'FREQ=DAILY',
                    'FREQ=WEEKLY',
                    'FREQ=WEEKLY;INTERVAL=2',
                    'FREQ=MONTHLY',
                    'FREQ=YEARLY',
                  };
                  return DropdownButtonFormField<String>(
                    borderRadius: AppRadius.dropdownBorder,
                    key: ValueKey('ed_rrule_$_rrule'),
                    isExpanded: true,
                    initialValue: _rrule,
                    decoration: InputDecoration(
                      labelText: l10n.t('반복 설정', 'Repeat'),
                      prefixIcon: const Icon(Icons.repeat_rounded),
                    ),
                    items: [
                      const DropdownMenuItem(value: 'NONE', child: Text('반복 안 함')),
                      const DropdownMenuItem(value: 'FREQ=DAILY', child: Text('매일 반복')),
                      const DropdownMenuItem(value: 'FREQ=WEEKLY', child: Text('매주 같은 요일 반복')),
                      const DropdownMenuItem(value: 'FREQ=WEEKLY;INTERVAL=2', child: Text('격주 같은 요일 반복')),
                      const DropdownMenuItem(value: 'FREQ=MONTHLY', child: Text('매월 같은 날짜 반복')),
                      const DropdownMenuItem(value: 'FREQ=YEARLY', child: Text('매년 같은 날짜 반복')),
                      if (!presetValues.contains(_rrule))
                        DropdownMenuItem(value: _rrule, child: Text('사용자 지정 반복 ($_rrule)')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _rrule = v);
                    },
                  );
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _locationCtrl,
                decoration: InputDecoration(
                  labelText: l10n.t('장소 / 주소 (지도 연동)', 'Location (Maps)'),
                  prefixIcon: const Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilterChip(
                    label: const Text('음력 반복'),
                    selected: _isLunar,
                    side: BorderSide(
                      color: _isLunar ? primaryColor : controlBorderColor,
                      width: 1.2,
                    ),
                    onSelected: (v) => setState(() => _isLunar = v),
                  ),
                  FilterChip(
                    label: const Text('D-Day 배지 표시'),
                    selected: _showDday,
                    side: BorderSide(
                      color: _showDday ? primaryColor : controlBorderColor,
                      width: 1.2,
                    ),
                    onSelected: (v) => setState(() => _showDday = v),
                  ),
                  FilterChip(
                    label: Text(l10n.t('기념일·경조사', 'Anniversary')),
                    selected: _anniversaryKind != null,
                    side: BorderSide(
                      color: _anniversaryKind != null ? primaryColor : controlBorderColor,
                      width: 1.2,
                    ),
                    onSelected: (v) => setState(() {
                      if (v) {
                        _anniversaryKind = AnniversaryKind.birthday;
                        _showDday = true;
                      } else {
                        _anniversaryKind = null;
                      }
                    }),
                  ),
                  FilterChip(
                    label: Text(l10n.t('일정 취소됨', 'Cancelled')),
                    selected: _isCancelled,
                    side: BorderSide(
                      color: _isCancelled ? AppColors.coral : controlBorderColor,
                      width: 1.2,
                    ),
                    onSelected: (v) => setState(() => _isCancelled = v),
                  ),
                  if (_showDday)
                    ActionChip(
                      avatar: const Icon(Icons.auto_graph_rounded, size: 16),
                      label: const Text('D-Day 역산 플래너 만들기'),
                      onPressed: () async {
                        final createdId = await showReversePlannerSheet(
                          context,
                          ref,
                          initialTitle: _titleCtrl.text.trim().isEmpty
                              ? null
                              : '${_titleCtrl.text.trim()} 준비',
                          initialTargetDate: _startDate,
                        );
                        if (createdId != null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('D-Day 역산 플랜이 프로젝트 트래커에 생성되었습니다.'),
                            ),
                          );
                        }
                      },
                    ),
                ],
              ),
              if (_anniversaryKind != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: controlBorderColor, width: 1.2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final kind in AnniversaryKind.values)
                            ChoiceChip(
                              label: Text('${kind.emoji} ${l10n.t(kind.labelKo, kind.labelEn)}'),
                              selected: _anniversaryKind == kind,
                              onSelected: (_) => setState(() => _anniversaryKind = kind),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ActionChip(
                            avatar: const Icon(Icons.cake_outlined, size: 15),
                            label: Text(
                              _anniversaryOriginDate != null
                                  ? l10n.t(
                                      '시작일 ${_anniversaryOriginDate!.year}.${_anniversaryOriginDate!.month.toString().padLeft(2, '0')}.${_anniversaryOriginDate!.day.toString().padLeft(2, '0')}',
                                      'Since ${_anniversaryOriginDate!.year}-${_anniversaryOriginDate!.month.toString().padLeft(2, '0')}-${_anniversaryOriginDate!.day.toString().padLeft(2, '0')}',
                                    )
                                  : l10n.t('시작 시기 설정 (N주년 계산)', 'Set Origin Date'),
                            ),
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _anniversaryOriginDate ?? _startDate,
                                firstDate: DateTime(1920),
                                lastDate: DateTime(2100),
                              );
                              if (picked != null && mounted) {
                                setState(() => _anniversaryOriginDate = DateTime(picked.year, picked.month, picked.day));
                              }
                            },
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.card_giftcard_rounded, size: 15),
                            label: Text(l10n.t('선물·식사 기록 추가', 'Add Gift/Meal Record')),
                            onPressed: () => showAddGiftHistoryDialog(
                              context,
                              eventTitle: _titleCtrl.text.trim().isEmpty
                                  ? l10n.t('새 기념일', 'New Anniversary')
                                  : _titleCtrl.text.trim(),
                              initialYear: _startDate.year,
                              onSave: ({
                                required year,
                                required direction,
                                amountWon,
                                required itemNote,
                                placeMealNote,
                                memo,
                              }) {
                                setState(() {
                                  _giftHistory = [
                                    GiftHistoryEntry(
                                      id: 'gift_${const Uuid().v4()}',
                                      year: year,
                                      direction: direction,
                                      amountWon: amountWon,
                                      itemNote: itemNote,
                                      placeMealNote: (placeMealNote != null && placeMealNote.isNotEmpty)
                                          ? placeMealNote
                                          : null,
                                      memo: (memo != null && memo.isNotEmpty) ? memo : null,
                                      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                                    ),
                                    ..._giftHistory,
                                  ]..sort((a, b) => b.year.compareTo(a.year));
                                });
                              },
                            ),
                          ),
                          ActionChip(
                            avatar: Icon(
                              _eventReminders.contains(10080)
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_none_rounded,
                              size: 15,
                            ),
                            label: Text(
                              _eventReminders.contains(10080)
                                  ? l10n.t('D-7 준비 알림 ON', 'D-7 Alert ON')
                                  : l10n.t('D-7 준비 알림 추가', 'Add D-7 Alert'),
                            ),
                            onPressed: () => setState(() {
                              if (_eventReminders.contains(10080)) {
                                _eventReminders.remove(10080);
                              } else {
                                _eventReminders.add(10080);
                              }
                            }),
                          ),
                        ],
                      ),
                      if (_giftHistory.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ..._giftHistory.map(
                          (g) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '• ${g.formatOneLineKo()}',
                                    style: AppTypography.caption,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.coral),
                                  onPressed: () => setState(
                                    () => _giftHistory.removeWhere((x) => x.id == g.id),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],

            const SizedBox(height: 12),
            // 필수 일정 강조(Must-Keep) 토글 + 강조 컬러 5종 + 달력 스티커 10종
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _isMustKeep
                    ? Color(_emphasisColorValue).withValues(alpha: 0.08)
                    : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _isMustKeep ? Color(_emphasisColorValue) : controlBorderColor,
                  width: _isMustKeep ? 1.6 : 1.2,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    secondary: CalendarStickerBadge(
                      stickerId: _stickerId ?? 'star',
                      size: 28,
                    ),
                    title: Text(
                      _isTodo ? '반드시 지켜야 할 필수 할 일' : '반드시 지켜야 할 필수 일정',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: _isMustKeep ? Color(_emphasisColorValue) : null,
                      ),
                    ),
                    subtitle: const Text(
                      '달력 진한 강조 · 최상단 고정 · 보호 알림 자동 강화',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: _isMustKeep,
                    onChanged: (v) {
                      setState(() {
                        _isMustKeep = v;
                        if (v) {
                          _stickerId ??= 'star';
                          if (_isTodo) {
                            if (!_todoReminders.contains('하루 전 09:00')) _todoReminders.add('하루 전 09:00');
                            if (!_todoReminders.contains('1시간 전')) _todoReminders.add('1시간 전');
                          } else {
                            final defaults = _isAllDay ? const [1440, 0] : const [1440, 60, 10];
                            for (final m in defaults) {
                              if (!_eventReminders.contains(m)) _eventReminders.add(m);
                            }
                          }
                        }
                      });
                    },
                  ),
                  if (_isMustKeep) ...[
                    const SizedBox(height: 8),
                    const Text('강조 컬러', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: CalendarStickerCatalog.emphasisColors.map((ec) {
                        final sel = _emphasisColorValue == ec.colorValue;
                        return ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          avatar: CircleAvatar(
                            radius: 6,
                            backgroundColor: sel ? Colors.white : ec.color,
                          ),
                          label: Text(
                            ec.label,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: sel ? Colors.white : null,
                            ),
                          ),
                          selected: sel,
                          selectedColor: ec.color,
                          side: BorderSide(
                            color: sel ? ec.color : controlBorderColor,
                            width: 1.2,
                          ),
                          onSelected: (_) => setState(() => _emphasisColorValue = ec.colorValue),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '달력 스티커 붙이기 (원탭 선택 · 단독 사용 가능)',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                        ),
                      ),
                      if (_stickerId != null)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            side: BorderSide(color: controlBorderColor, width: 1.2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => setState(() => _stickerId = null),
                          child: const Text('스티커 해제', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GridView.builder(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: CalendarStickerCatalog.stickers.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 5,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      mainAxisExtent: 64,
                    ),
                    itemBuilder: (_, i) {
                      final st = CalendarStickerCatalog.stickers[i];
                      final sel = _stickerId == st.id;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _stickerId = sel ? null : st.id),
                        child: Container(
                          decoration: BoxDecoration(
                            color: sel ? st.bgColor : Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: sel ? st.fgColor : controlBorderColor,
                              width: sel ? 1.8 : 1.2,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              CalendarStickerBadge(stickerId: st.id, size: 22),
                              const SizedBox(height: 3),
                              Text(
                                st.label,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: sel ? FontWeight.w600 : FontWeight.w600,
                                  color: sel ? st.fgColor : null,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              minLines: 3,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                labelText: l10n.t('설명 / 메모', 'Notes / Description'),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: () => _save(shareAfterSave: true),
                      icon: const Icon(Icons.share_rounded, size: 17),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          l10n.t('저장 후 공유', 'Save & Share'),
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 50,
                    child: FilledButton(
                      onPressed: _save,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _isTodo ? l10n.t('할 일 저장하기', 'Save To-Do') : l10n.t('달력에 저장하기', 'Save to Calendar'),
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
