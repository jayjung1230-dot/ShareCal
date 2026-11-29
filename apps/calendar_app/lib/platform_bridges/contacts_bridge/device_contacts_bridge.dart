import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_theme.dart';

class DeviceContact {
  final String name;
  final String phone;

  const DeviceContact({required this.name, required this.phone});
}

class ContactsFetchResult {
  final List<DeviceContact> contacts;
  final String? warningMessage;

  const ContactsFetchResult({required this.contacts, this.warningMessage});
}

class DeviceContactsBridge {
  static const _channel = MethodChannel('com.smartcal/contacts');

  static String formatPhoneNumber(String input) {
    final digits = input.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.length == 11 && digits.startsWith('010')) {
      return '${digits.substring(0, 3)}-${digits.substring(3, 7)}-${digits.substring(7)}';
    }
    if (digits.length == 10 && digits.startsWith('01')) {
      return '${digits.substring(0, 3)}-${digits.substring(3, 6)}-${digits.substring(6)}';
    }
    return input.trim();
  }

  static Future<ContactsFetchResult> loadContacts() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getContacts');
      if (raw == null || raw.isEmpty) {
        return const ContactsFetchResult(
          contacts: _sampleFallbackContacts,
          warningMessage: '기기에 저장된 연락처가 없어 예시 연락처를 표시합니다.',
        );
      }
      final parsed = raw
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => DeviceContact(
                name: (m['name']?.toString() ?? '').trim(),
                phone: formatPhoneNumber((m['phone']?.toString() ?? '').trim()),
              ))
          .where((c) => c.phone.isNotEmpty)
          .toList();

      if (parsed.isEmpty) {
        return const ContactsFetchResult(
          contacts: _sampleFallbackContacts,
          warningMessage: '전화번호가 등록된 연락처가 없어 예시 연락처를 표시합니다.',
        );
      }
      return ContactsFetchResult(contacts: parsed);
    } on PlatformException catch (e) {
      final msg = e.code == 'PERMISSION_DENIED'
          ? '연락처 접근 권한이 허용되지 않았습니다. 시스템 설정에서 권한을 허용해 주세요. (예시 목록 표시 중)'
          : '기기 연락처를 불러올 수 없어 예시 목록을 표시합니다.';
      return ContactsFetchResult(contacts: _sampleFallbackContacts, warningMessage: msg);
    } catch (_) {
      return const ContactsFetchResult(
        contacts: _sampleFallbackContacts,
        warningMessage: '현재 환경에서는 기기 연락처 대신 예시 목록 및 직접 입력을 지원합니다.',
      );
    }
  }

  static const List<DeviceContact> _sampleFallbackContacts = [
    DeviceContact(name: '김민수 팀장', phone: '010-2345-6789'),
    DeviceContact(name: '이서연 대표', phone: '010-8765-4321'),
    DeviceContact(name: '박지훈 실장', phone: '010-5512-9087'),
    DeviceContact(name: '어머니', phone: '010-3344-7788'),
    DeviceContact(name: '배우자', phone: '010-9988-1122'),
  ];
}

/// 기기 연락처(주소록) 검색 및 복수 선택 다이얼로그
Future<List<DeviceContact>?> showDeviceContactsPickerDialog(BuildContext context) async {
  final fetchResult = await DeviceContactsBridge.loadContacts();
  if (!context.mounted) return null;

  return showDialog<List<DeviceContact>>(
    context: context,
    builder: (ctx) => _ContactsPickerDialog(result: fetchResult),
  );
}

class _ContactsPickerDialog extends StatefulWidget {
  final ContactsFetchResult result;
  const _ContactsPickerDialog({required this.result});

  @override
  State<_ContactsPickerDialog> createState() => _ContactsPickerDialogState();
}

class _ContactsPickerDialogState extends State<_ContactsPickerDialog> {
  String _query = '';
  final Set<String> _selectedKeys = {};

  String _keyOf(DeviceContact c) => '${c.name}|${c.phone}';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.result.contacts.where((c) {
      if (_query.trim().isEmpty) return true;
      final q = _query.trim().toLowerCase();
      return c.name.toLowerCase().contains(q) || c.phone.contains(q);
    }).toList();

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Row(
        children: [
          Icon(Icons.contacts_rounded, color: AppColors.primary),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              '기기 연락처에서 선택',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        height: 430,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.result.warningMessage != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.amberSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  widget.result.warningMessage!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.amberDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: '이름 또는 전화번호 검색',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('일치하는 연락처가 없습니다.'))
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final c = filtered[index];
                        final key = _keyOf(c);
                        final checked = _selectedKeys.contains(key);
                        return CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: checked,
                          activeColor: AppColors.primary,
                          title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(c.phone),
                          onChanged: (v) {
                            setState(() {
                              if (v == true) {
                                _selectedKeys.add(key);
                              } else {
                                _selectedKeys.remove(key);
                              }
                            });
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: _selectedKeys.isEmpty
              ? null
              : () {
                  final picked = widget.result.contacts
                      .where((c) => _selectedKeys.contains(_keyOf(c)))
                      .toList();
                  Navigator.of(context).pop(picked);
                },
          child: Text('${_selectedKeys.length}명 선택 완료'),
        ),
      ],
    );
  }
}
