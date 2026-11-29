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

/// Google Calendar 표준 일정 입력 + To-Do(마감일·미리 알림) + AI 텍스트 빠른 파싱 다이얼로그
Future<void> showEventOrTodoEditor(
  BuildContext context, {
  required DateTime initialDate,
  CalendarEvent? existingEvent,
  TodoItem? existingTodo,
  String? initialCalendarId,
  bool startAsTodo = false,
  bool startWithAiInput = false,
}) async {
  await showAdaptiveModal<void>(
    context: context,
    maxWidth: 600,
    builder: (ctx) => _EditorSheet(
      initialDate: initialDate,
      existingEvent: existingEvent,
      existingTodo: existingTodo,
      initialCalendarId: initialCalendarId,
      startAsTodo: startAsTodo,
      startWithAiInput: startWithAiInput,
    ),
  );
}

class _EditorSheet extends ConsumerStatefulWidget {
  final DateTime initialDate;
  final CalendarEvent? existingEvent;
  final TodoItem? existingTodo;
  final String? initialCalendarId;
  final bool startAsTodo;
  final bool startWithAiInput;

  const _EditorSheet({
    required this.initialDate,
    this.existingEvent,
    this.existingTodo,
    this.initialCalendarId,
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
  late String _rrule;
  late List<int> _eventReminders;
  late List<String> _todoReminders;
  String? _todoDueTime;

  @override
  void initState() {
    super.initState();
    final state = ref.read(appStateProvider);
    _isTodo = widget.existingTodo != null || widget.startAsTodo;

    final ev = widget.existingEvent;
    final td = widget.existingTodo;

    _titleCtrl = TextEditingController(text: ev?.title ?? td?.title ?? '');
    _titleCtrl.addListener(_onTitleChanged);
    _locationCtrl = TextEditingController(text: ev?.locationName ?? '');
    _descCtrl = TextEditingController(
      text: HtmlDescriptionCleaner.clean(ev?.description ?? td?.memo),
    );
    _aiPasteCtrl = TextEditingController();

    _isAllDay = ev?.isAllDay ?? false;
    _startDate = ev?.startDateOnly ?? td?.dueDateOnly ?? widget.initialDate;
    _endDate = ev?.endDateOnly ?? widget.initialDate;
    _startTime = ev != null
        ? TimeOfDay(hour: ev.startAt.hour, minute: ev.startAt.minute)
        : const TimeOfDay(hour: 14, minute: 0);
    _endTime = ev != null
        ? TimeOfDay(hour: ev.endAt.hour, minute: ev.endAt.minute)
        : const TimeOfDay(hour: 15, minute: 30);

    final visibleCalendars = state.calendars.where((c) => !c.isAutoDeduplicated).toList();
    final rawCalId = ev?.calendarId ?? td?.calendarId ?? widget.initialCalendarId ?? state.calendars.first.id;
    _calendarId = visibleCalendars.any((c) => c.id == rawCalId)
        ? rawCalId
        : (visibleCalendars.isNotEmpty ? visibleCalendars.first.id : state.calendars.first.id);

    final rawCatId = ev?.categoryId ?? td?.categoryId ?? state.categories.first.id;
    _categoryId = state.categories.any((c) => c.id == rawCatId)
        ? rawCatId
        : state.categories.first.id;

    _isLunar = ev?.isLunar ?? false;
    _showDday = ev?.showDday ?? false;
    _isMustKeep = ev?.isMustKeep ?? td?.isMustKeep ?? false;
    _stickerId = ev?.stickerId ?? td?.stickerId;
    _emphasisColorValue = ev?.emphasisColorValue ??
        td?.emphasisColorValue ??
        CalendarStickerCatalog.defaultMustKeepColorValue;
    _rrule = (ev?.rrule != null && ev!.rrule!.trim().isNotEmpty) ? ev.rrule! : 'NONE';
    _eventReminders = [...(ev?.reminderMinutes ?? const [30])];
    _todoReminders = [...(td?.reminders ?? ['하루 전 09:00', '당일 09:00'])];
    _todoDueTime = td?.dueTime;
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

  void _save() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('제목을 입력해 주세요.')),
      );
      return;
    }

    final notifier = ref.read(appStateProvider.notifier);
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    if (_isTodo) {
      final todo = TodoItem(
        id: widget.existingTodo?.id ?? const Uuid().v4(),
        calendarId: _calendarId,
        categoryId: _categoryId,
        title: title,
        memo: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        dueDate: _startDate,
        dueTime: _todoDueTime,
        reminders: _todoReminders,
        isMustKeep: _isMustKeep,
        stickerId: _stickerId,
        emphasisColorValue: _isMustKeep ? _emphasisColorValue : null,
        isCompleted: widget.existingTodo?.isCompleted ?? false,
        updatedAtMs: nowMs,
      );
      notifier.saveTodo(todo);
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
        updatedAtMs: nowMs,
      );
      notifier.saveEvent(event);
    }

    Navigator.of(context).pop();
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
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                if (widget.startWithAiInput)
                  Chip(
                    label: Text(
                      state.isPro ? 'Pro AI 무제한' : '무료 AI ${state.aiRemainingFree}회 남음',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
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
                    icon: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary),
                    onPressed: _runLocalAiExtraction,
                    tooltip: 'AI 자동 추출 실행',
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 일정 vs 할 일 토글
            SegmentedButton<bool>(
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
                      color: isProtected ? const Color(0xFFFEF2F2) : AppColors.amberSoft,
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
                                  fontWeight: FontWeight.w800,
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
                          avatar: const Icon(Icons.auto_awesome_rounded, size: 15, color: AppColors.primary),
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
                        if (picked != null) {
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
                        if (picked != null) setState(() => _endDate = picked);
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text('종료 ${DateFormat('MM.dd').format(_endDate)}'),
                    ),
                  ),
                ],
              ),
              if (!_isAllDay) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await showTimePicker(context: context, initialTime: _startTime);
                          if (t != null) setState(() => _startTime = t);
                        },
                        child: Text('시작 ${_startTime.format(context)}'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await showTimePicker(context: context, initialTime: _endTime);
                          if (t != null) setState(() => _endTime = t);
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
                        if (picked != null) setState(() => _startDate = picked);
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
                        if (t != null) {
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
            ],

            const SizedBox(height: 12),
            // 캘린더 & 카테고리 선택
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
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
                ],
              ),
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
                        fontWeight: FontWeight.w800,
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
                                  fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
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
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: _save,
                child: Text(
                  _isTodo ? l10n.t('할 일 저장하기', 'Save To-Do') : l10n.t('달력에 저장하기', 'Save to Calendar'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
