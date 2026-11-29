import 'package:material_ui/material_ui.dart';
import '../l10n/app_l10n.dart';
import '../theme/app_theme.dart';

/// 한글(가나다순) 우선 -> 영문(알파벳순) -> 숫자/기호 순 비교기
int compareHangulThenAlpha(String a, String b) {
  final ta = a.trim();
  final tb = b.trim();
  if (ta.isEmpty && tb.isEmpty) return 0;
  if (ta.isEmpty) return 1;
  if (tb.isEmpty) return -1;

  int groupOf(String s) {
    final code = s.runes.first;
    // 한글 음절(가-힣) 또는 한글 자모(ㄱ-ㅣ)
    if ((code >= 0xAC00 && code <= 0xD7A3) || (code >= 0x3131 && code <= 0x318E)) {
      return 0;
    }
    // 영문 알파벳 (A-Z, a-z)
    if ((code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A)) {
      return 1;
    }
    return 2;
  }

  final ga = groupOf(ta);
  final gb = groupOf(tb);
  if (ga != gb) return ga.compareTo(gb);
  return ta.toLowerCase().compareTo(tb.toLowerCase());
}

/// 일정 / 할 일 카드를 오른쪽에서 왼쪽으로 스와이프해 삭제 확인 팝업을 띄우는 공용 래퍼
class SwipeToDeleteWrapper extends StatelessWidget {
  final Key dismissKey;
  final String itemTitle;
  final bool isTodo;
  final VoidCallback onConfirmedDelete;
  final Widget child;
  final EdgeInsetsGeometry backgroundMargin;

  const SwipeToDeleteWrapper({
    super.key,
    required this.dismissKey,
    required this.itemTitle,
    required this.isTodo,
    required this.onConfirmedDelete,
    required this.child,
    this.backgroundMargin = const EdgeInsets.only(bottom: 10),
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Dismissible(
      key: dismissKey,
      direction: DismissDirection.endToStart,
      background: const SizedBox.shrink(),
      secondaryBackground: Container(
        margin: backgroundMargin,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: AppColors.coral,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 22),
            const SizedBox(width: 6),
            Text(
              l10n.t('삭제', 'Delete'),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
      confirmDismiss: (_) async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: Text(
              isTodo
                  ? l10n.t('할 일 삭제', 'Delete To-Do')
                  : l10n.t('일정 삭제', 'Delete Event'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            content: Text(
              isTodo
                  ? l10n.t("'$itemTitle' 할 일을 삭제하시겠습니까?", "Delete to-do '$itemTitle'?")
                  : l10n.t("'$itemTitle' 일정을 삭제하시겠습니까?", "Delete event '$itemTitle'?"),
              style: const TextStyle(height: 1.5),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.t('취소', 'Cancel')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(l10n.t('삭제', 'Delete')),
              ),
            ],
          ),
        );
        return ok == true;
      },
      onDismissed: (_) => onConfirmedDelete(),
      child: child,
    );
  }
}
