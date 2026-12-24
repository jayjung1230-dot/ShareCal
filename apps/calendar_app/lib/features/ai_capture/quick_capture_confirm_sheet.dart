import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../domain/models/calendar_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';
import '../calendar/event_editor_dialog.dart';
import '../tracker/reverse_planner_sheet.dart';
import 'ai_extractor_service.dart';

/// Android OS 공유 시트 · ML Kit 이미지 OCR · 클립보드 감지 통합 확인 시트
Future<void> showQuickCaptureConfirmSheet(
  BuildContext context,
  WidgetRef ref, {
  required SharedCapturePayload payload,
}) async {
  await showAdaptiveModal<void>(
    context: context,
    maxWidth: 540,
    builder: (ctx) => _QuickCaptureConfirmBody(payload: payload),
  );
}

class _QuickCaptureConfirmBody extends ConsumerStatefulWidget {
  final SharedCapturePayload payload;

  const _QuickCaptureConfirmBody({required this.payload});

  @override
  ConsumerState<_QuickCaptureConfirmBody> createState() =>
      _QuickCaptureConfirmBodyState();
}

class _QuickCaptureConfirmBodyState
    extends ConsumerState<_QuickCaptureConfirmBody> {
  late final TextEditingController _textCtrl;
  Timer? _reparseTimer;
  bool _isRunningOcr = false;
  bool _isParsing = false;
  String? _ocrStatusMessage;
  AiExtractedSchedule? _parsed;
  bool _saveAsTodo = false;
  bool _enableDday = false;
  late DateTime _startDate;
  late DateTime _endDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, now.day);
    _endDate = _startDate;
    _textCtrl = TextEditingController(text: widget.payload.text?.trim() ?? '');
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final imgPath = widget.payload.imagePath;
    if (imgPath != null && imgPath.isNotEmpty) {
      setState(() {
        _isRunningOcr = true;
        _ocrStatusMessage = '온디바이스 한국어 OCR(ML Kit)로 공지 이미지 글자를 읽는 중…';
      });
      final ocrText = await NativePlatformBridge.extractImageText(imgPath);
      if (!mounted) return;
      final existing = _textCtrl.text.trim();
      final combined = [
        if (existing.isNotEmpty) existing,
        if (ocrText.isNotEmpty) ocrText,
      ].join('\n');
      _textCtrl.text = combined;
      setState(() {
        _isRunningOcr = false;
        _ocrStatusMessage = ocrText.isNotEmpty
            ? '✓ 이미지에서 ${ocrText.length}자 텍스트 추출 완료 (100% 오프라인)'
            : '이미지에서 글자를 찾지 못했습니다. 아래에 메모를 직접 입력해 주세요.';
      });
    }
    await _runParse();
  }

  Future<void> _runParse() async {
    final raw = _textCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _parsed = null);
      return;
    }
    setState(() => _isParsing = true);
    final state = ref.read(appStateProvider);
    final result = await AiExtractorService.extract(
      rawText: raw,
      referenceDate: state.selectedDate,
      geminiApiKey: state.geminiApiKey,
    );
    if (!mounted) return;
    setState(() {
      _parsed = result;
      _saveAsTodo = result.isTodo || !result.hasExplicitDate;
      _enableDday = result.suggestedDday && result.hasExplicitDate;
      _startDate = result.startDate;
      _endDate = result.endDate;
      _isParsing = false;
    });
  }

  @override
  void dispose() {
    _reparseTimer?.cancel();
    _textCtrl.dispose();
    final p = widget.payload.imagePath;
    if (p != null && p.contains('shared_imports')) {
      try {
        final f = File(p);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    super.dispose();
  }

  Future<void> _saveDirectly() async {
    final parsed = _parsed;
    if (parsed == null) return;
    final state = ref.read(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final calId = state.calendars.isNotEmpty
        ? state.calendars.first.id
        : 'cal_google_primary';
    final catId = state.categories.any((c) => c.id == parsed.categoryId)
        ? parsed.categoryId
        : (state.categories.isNotEmpty ? state.categories.first.id : 'cat_personal');

    if (_saveAsTodo) {
      final isFreeNote = !parsed.hasExplicitDate;
      notifier.saveTodo(
        TodoItem(
          id: const Uuid().v4(),
          calendarId: calId,
          categoryId: catId,
          title: parsed.title,
          memo: parsed.extractedMemo ?? _textCtrl.text.trim(),
          dueDate: _startDate,
          dueTime: parsed.dueTime,
          reminders: isFreeNote ? const [] : const ['하루 전 09:00'],
          isFreeMemo: isFreeNote,
          isPinned: isFreeNote,
          noteColorValue: isFreeNote ? 0xFFFEF9C3 : null,
          updatedAtMs: nowMs,
        ),
      );
    } else {
      final startAt = parsed.isAllDay
          ? DateTime(_startDate.year, _startDate.month, _startDate.day)
          : DateTime(
              _startDate.year,
              _startDate.month,
              _startDate.day,
              parsed.startHour,
              parsed.startMinute,
            );
      final endAt = parsed.isAllDay
          ? DateTime(_endDate.year, _endDate.month, _endDate.day, 23, 59)
          : DateTime(
              _endDate.year,
              _endDate.month,
              _endDate.day,
              parsed.endHour,
              parsed.endMinute,
            );
      notifier.saveEvent(
        CalendarEvent(
          id: const Uuid().v4(),
          calendarId: calId,
          categoryId: catId,
          title: parsed.title,
          isAllDay: parsed.isAllDay,
          startAt: startAt,
          endAt: endAt.isBefore(startAt)
              ? startAt.add(const Duration(hours: 1))
              : endAt,
          locationName: parsed.location,
          description: parsed.extractedMemo ?? _textCtrl.text.trim(),
          showDday: _enableDday,
          updatedAtMs: nowMs,
        ),
      );
    }

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          _saveAsTodo
              ? '할 일 · 참고 공지 "${parsed.title}"이(가) 저장되었습니다.'
              : '일정 "${parsed.title}"이(가) 달력에 저장되었습니다.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final imgPath = widget.payload.imagePath;
    final hasImage = imgPath != null && imgPath.isNotEmpty && File(imgPath).existsSync();
    final parsed = _parsed;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.content_paste_go_rounded, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.payload.source == 'clipboard'
                        ? l10n.t('클립보드 일정 · 공지 빠른 추출', 'Quick Clipboard Capture')
                        : l10n.t('공유된 공지 · 일정 빠른 추출', 'Quick Share Capture'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 1) 공유된 이미지 미리보기
            if (hasImage) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: Image.file(
                    File(imgPath),
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],

            if (_isRunningOcr)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '온디바이스 한국어 OCR(ML Kit) 분석 중…',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              )
            else if (_ocrStatusMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _ocrStatusMessage!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.emerald,
                  ),
                ),
              ),

            // 2) 추출된 원문 (수정 후 자동 재분석)
            TextField(
              controller: _textCtrl,
              maxLines: 4,
              onChanged: (_) {
                _reparseTimer?.cancel();
                _reparseTimer = Timer(const Duration(milliseconds: 350), () {
                  if (mounted) _runParse();
                });
              },
              decoration: InputDecoration(
                labelText: l10n.t('추출된 텍스트 (필요 시 수정 가능)', 'Extracted Text'),
                suffixIcon: IconButton(
                  tooltip: '다시 분석',
                  onPressed: _isParsing ? null : _runParse,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 3) 분석 결과 미리보기 카드
            if (parsed != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!parsed.hasExplicitDate)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.amberSoft.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          '특정 날짜가 없는 참고 공지입니다. 할 일/메모로 보관하거나 날짜를 선택해 주세요.',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    Text(
                      parsed.title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('달력 일정'),
                          selected: !_saveAsTodo,
                          onSelected: (_) => setState(() => _saveAsTodo = false),
                        ),
                        ChoiceChip(
                          label: const Text('할 일 · 참고 메모'),
                          selected: _saveAsTodo,
                          onSelected: (_) => setState(() => _saveAsTodo = true),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.calendar_today_rounded, size: 14),
                          label: Text(
                            _startDate == _endDate
                                ? '${_startDate.year}.${_startDate.month}.${_startDate.day}'
                                : '${_startDate.month}/${_startDate.day} ~ ${_endDate.month}/${_endDate.day}',
                          ),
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
                                if (_endDate.isBefore(picked)) _endDate = picked;
                              });
                            }
                          },
                        ),
                        if (!_saveAsTodo)
                          FilterChip(
                            label: const Text('D-Day 배지'),
                            selected: _enableDday,
                            onSelected: (v) => setState(() => _enableDday = v),
                          ),
                      ],
                    ),
                    if (parsed.suggestedDday && parsed.hasExplicitDate) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final createdId = await showReversePlannerSheet(
                            context,
                            ref,
                            initialTitle: '${parsed.title} 대비',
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
                        icon: const Icon(Icons.auto_graph_rounded, size: 16),
                        label: const Text('이 시험/마감으로 D-Day 역산 플래너 바로 만들기'),
                      ),
                    ],
                  ],
                ),
              ),

            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () {
                    final date = _startDate;
                    final rawText = _textCtrl.text.trim();
                    final title = parsed?.title;
                    final asTodo = _saveAsTodo;
                    Navigator.of(context).pop();
                    showEventOrTodoEditor(
                      context,
                      initialDate: date,
                      initialTitle: title,
                      initialDescription: rawText,
                      initialAiText: rawText,
                      startAsTodo: asTodo,
                      startWithAiInput: true,
                    );
                  },
                  child: const Text('상세 편집'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: (_isRunningOcr || _isParsing || parsed == null)
                      ? null
                      : _saveDirectly,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(_saveAsTodo ? '할 일·메모 저장' : '달력에 바로 저장'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
