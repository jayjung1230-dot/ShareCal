import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/adaptive_shell/adaptive_layout.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/app_state_controller.dart';
import '../../data/neis/neis_timetable_client.dart';
import '../../domain/models/timetable_models.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

/// NEIS 나이스 교육정보 개방 포털 안내 + 개인 API 키 기반 실시간 학교 시간표 불러오기 모달
Future<void> showNeisImportSheet(
  BuildContext context, {
  FamilyProfile? targetProfile,
  SchoolTimetable? targetTimetable,
}) {
  return showAdaptiveModal<void>(
    context: context,
    maxWidth: 540,
    builder: (_) => _NeisImportSheet(
      targetProfile: targetProfile,
      targetTimetable: targetTimetable,
    ),
  );
}

class _NeisImportSheet extends ConsumerStatefulWidget {
  final FamilyProfile? targetProfile;
  final SchoolTimetable? targetTimetable;

  const _NeisImportSheet({this.targetProfile, this.targetTimetable});

  @override
  ConsumerState<_NeisImportSheet> createState() => _NeisImportSheetState();
}

class _NeisImportSheetState extends ConsumerState<_NeisImportSheet> {
  static const _neisUrl = 'https://open.neis.go.kr/';
  static const _secureKeyName = 'neis_api_key';

  final _apiKeyCtrl = TextEditingController();
  final _schoolCtrl = TextEditingController();
  int _grade = 3;
  int _classNum = 1;
  bool _searching = false;
  bool _importing = false;
  List<NeisSchoolInfo> _schools = const [];
  NeisSchoolInfo? _selectedSchool;
  String? _statusMsg;

  @override
  void initState() {
    super.initState();
    _loadSavedKey();
  }

  Future<void> _loadSavedKey() async {
    final saved = await NativePlatformBridge.readSecureValue(_secureKeyName);
    if (mounted && saved != null && saved.isNotEmpty) {
      _apiKeyCtrl.text = saved;
    }
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    _schoolCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchSchool() async {
    final q = _schoolCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _searching = true;
      _statusMsg = null;
    });
    final key = _apiKeyCtrl.text.trim();
    if (key.isNotEmpty) {
      await NativePlatformBridge.saveSecureValue(_secureKeyName, key);
    }
    final list = await NeisTimetableClient.searchSchools(apiKey: key, schoolName: q);
    if (!mounted) return;
    setState(() {
      _searching = false;
      _schools = list;
      _selectedSchool = list.isNotEmpty ? list.first : null;
      if (list.isEmpty) {
        _statusMsg = '검색 결과가 없습니다. 학교명을 정확히 입력하거나 NEIS 인증키를 확인해 주세요.';
      }
    });
  }

  Future<void> _importTimetable() async {
    final school = _selectedSchool;
    if (school == null) return;
    setState(() {
      _importing = true;
      _statusMsg = null;
    });
    final key = _apiKeyCtrl.text.trim();
    if (key.isNotEmpty) {
      await NativePlatformBridge.saveSecureValue(_secureKeyName, key);
    }

    final notifier = ref.read(appStateProvider.notifier);
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final level = school.inferredLevel;

    // 대상 프로필/시간표가 없으면 자동 생성
    String profileId = widget.targetProfile?.id ?? '';
    if (profileId.isEmpty) {
      profileId = notifier.saveTimetableProfile(
        FamilyProfile(
          id: '',
          name: school.schoolName,
          subtitle: '$_grade학년 $_classNum반',
          schoolLevel: level,
          colorValue: AppColors.primary.toARGB32(),
          updatedAtMs: nowMs,
        ),
      );
    }

    final baseTt = widget.targetTimetable ??
        SchoolTimetable(
          id: '',
          profileId: profileId,
          title: '${now.year}년 ${now.month <= 7 ? '1학기' : '2학기'} (${school.schoolName})',
          termType: TimetableTermType.regular,
          schoolLevel: level,
          firstPeriodStartMinutes: level.defaultStartMinutes,
          periodCount: level.defaultPeriodCount,
          lunchAfterPeriod: level.defaultLunchAfterPeriod,
          lunchMinutes: level.defaultLunchMinutes,
          isActive: true,
          updatedAtMs: nowMs,
        );

    final entries = await NeisTimetableClient.fetchWeeklyTimetable(
      apiKey: key,
      school: school,
      grade: _grade,
      classNum: _classNum,
      baseTimetable: baseTt,
    );

    if (!mounted) return;
    setState(() => _importing = false);

    if (entries.isEmpty) {
      setState(() {
        _statusMsg = '이번 주 NEIS 시간표 데이터가 없습니다. (방학 기간이거나 학교에서 미등록한 경우)';
      });
      return;
    }

    // 기존 방과후·학원 블록은 유지하고 정규 수업만 NEIS 시간표로 갱신
    final extraKeep = baseTt.entries.where((e) => e.kind.isExtraActivity).toList();
    notifier.saveTimetable(baseTt.copyWith(entries: [...entries, ...extraKeep]));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${school.schoolName} $_grade학년 $_classNum반 시간표(${entries.length}교시)를 불러왔습니다!')),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.school_rounded, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.t('NEIS 학교 시간표 실시간 불러오기', 'NEIS Live School Timetable Import'),
                        style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        l10n.t('초·중·고 무료 공공 API (open.neis.go.kr)', 'Korea K-12 Open Education Portal'),
                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(const ClipboardData(text: _neisUrl));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.t('NEIS 포털 주소가 복사되었습니다.', 'URL copied.'))),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(l10n.t('주소 복사', 'Copy URL')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: FilledButton.tonalIcon(
                    onPressed: () => launchUrl(Uri.parse(_neisUrl), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(l10n.t('NEIS 포털에서 무료 키 발급 ↗', 'Get Free NEIS Key ↗')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _apiKeyCtrl,
              decoration: InputDecoration(
                labelText: l10n.t('NEIS API 인증키 (KEY · 기기 보안 저장)', 'NEIS Open API Key (Saved Locally)'),
                hintText: l10n.t('발급받은 인증키를 붙여넣으세요', 'Paste your personal NEIS API key'),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _schoolCtrl,
                    onSubmitted: (_) => _searchSchool(),
                    decoration: InputDecoration(
                      labelText: l10n.t('학교명 검색 (예: 경기고등학교, 서초중학교)', 'School Name'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _searching ? null : _searchSchool,
                  child: _searching
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(l10n.t('검색', 'Search')),
                ),
              ],
            ),
            if (_schools.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<NeisSchoolInfo>(
                borderRadius: AppRadius.dropdownBorder,
                key: ValueKey('neis_sch_${_selectedSchool?.schoolCode ?? 'none'}_${_schools.length}'),
                initialValue: _selectedSchool,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.t('검색된 학교 선택', 'Select School')),
                items: _schools
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text('${s.schoolName} (${s.schoolKind})', overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _selectedSchool = v),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      borderRadius: AppRadius.dropdownBorder,
                      key: ValueKey('neis_grade_$_grade'),
                      initialValue: _grade,
                      decoration: InputDecoration(labelText: l10n.t('학년', 'Grade')),
                      items: List.generate(6, (i) => i + 1)
                          .map((g) => DropdownMenuItem(value: g, child: Text('$g학년')))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _grade = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      borderRadius: AppRadius.dropdownBorder,
                      key: ValueKey('neis_class_$_classNum'),
                      initialValue: _classNum,
                      decoration: InputDecoration(labelText: l10n.t('반', 'Class')),
                      items: List.generate(15, (i) => i + 1)
                          .map((c) => DropdownMenuItem(value: c, child: Text('$c반')))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _classNum = v);
                      },
                    ),
                  ),
                ],
              ),
            ],
            if (_statusMsg != null) ...[
              const SizedBox(height: 10),
              Text(_statusMsg!, style: const TextStyle(fontSize: 12.5, color: AppColors.coral, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: (_selectedSchool == null || _importing) ? null : _importTimetable,
                icon: _importing
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(l10n.t('NEIS에서 이번 주 시간표 불러오기', 'Import Weekly Timetable from NEIS')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
