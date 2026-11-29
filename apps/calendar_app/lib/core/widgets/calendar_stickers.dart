import 'package:material_ui/material_ui.dart';

class CalendarStickerDef {
  final String id;
  final String label;
  final IconData icon;
  final Color bgColor;
  final Color fgColor;

  const CalendarStickerDef({
    required this.id,
    required this.label,
    required this.icon,
    required this.bgColor,
    required this.fgColor,
  });
}

class EmphasisColorDef {
  final int colorValue;
  final String label;

  const EmphasisColorDef({required this.colorValue, required this.label});

  Color get color => Color(colorValue);
}

/// 달력 필수 일정 강조(Must-Keep) 컬러 5종 & 벡터 스티커 10종 정의
class CalendarStickerCatalog {
  static const int defaultMustKeepColorValue = 0xFFB91C1C;

  static const List<EmphasisColorDef> emphasisColors = [
    EmphasisColorDef(colorValue: 0xFFB91C1C, label: '레드 강조'),
    EmphasisColorDef(colorValue: 0xFFEA580C, label: '오렌지'),
    EmphasisColorDef(colorValue: 0xFFD97706, label: '골드'),
    EmphasisColorDef(colorValue: 0xFFBE185D, label: '로즈'),
    EmphasisColorDef(colorValue: 0xFF4F46E5, label: '인디고'),
  ];

  static const List<CalendarStickerDef> stickers = [
    CalendarStickerDef(
      id: 'star',
      label: '필수 별',
      icon: Icons.star_rounded,
      bgColor: Color(0xFFFEF3C7),
      fgColor: Color(0xFFD97706),
    ),
    CalendarStickerDef(
      id: 'fire',
      label: '마감/긴급',
      icon: Icons.local_fire_department_rounded,
      bgColor: Color(0xFFFEE2E2),
      fgColor: Color(0xFFDC2626),
    ),
    CalendarStickerDef(
      id: 'plane',
      label: '출장/여행',
      icon: Icons.flight_takeoff_rounded,
      bgColor: Color(0xFFE0F2FE),
      fgColor: Color(0xFF0284C7),
    ),
    CalendarStickerDef(
      id: 'cake',
      label: '기념/생일',
      icon: Icons.cake_rounded,
      bgColor: Color(0xFFFCE7F3),
      fgColor: Color(0xFFDB2777),
    ),
    CalendarStickerDef(
      id: 'med',
      label: '병원/검진',
      icon: Icons.local_hospital_rounded,
      bgColor: Color(0xFFDCFCE7),
      fgColor: Color(0xFF16A34A),
    ),
    CalendarStickerDef(
      id: 'brief',
      label: '중요 미팅',
      icon: Icons.work_rounded,
      bgColor: Color(0xFFEDE9FE),
      fgColor: Color(0xFF6D28D9),
    ),
    CalendarStickerDef(
      id: 'target',
      label: '핵심 목표',
      icon: Icons.track_changes_rounded,
      bgColor: Color(0xFFFFEDD5),
      fgColor: Color(0xFFEA580C),
    ),
    CalendarStickerDef(
      id: 'won',
      label: '금융/결제',
      icon: Icons.payments_rounded,
      bgColor: Color(0xFFFEF9C3),
      fgColor: Color(0xFFCA8A04),
    ),
    CalendarStickerDef(
      id: 'exam',
      label: '시험/면접',
      icon: Icons.school_rounded,
      bgColor: Color(0xFFDBEAFE),
      fgColor: Color(0xFF2563EB),
    ),
    CalendarStickerDef(
      id: 'heart',
      label: '소중한 약속',
      icon: Icons.favorite_rounded,
      bgColor: Color(0xFFFFE4E6),
      fgColor: Color(0xFFE11D48),
    ),
  ];

  static CalendarStickerDef? byId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final s in stickers) {
      if (s.id == id) return s;
    }
    return null;
  }
}

/// 원형 벡터 스티커 배지 (달력 날짜 칸 · 연결선 · 상세 카드 · 편집기 공용)
class CalendarStickerBadge extends StatelessWidget {
  final String stickerId;
  final double size;

  const CalendarStickerBadge({
    super.key,
    required this.stickerId,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    final def = CalendarStickerCatalog.byId(stickerId);
    if (def == null) return const SizedBox.shrink();

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: def.bgColor,
        shape: BoxShape.circle,
        border: Border.all(
          color: def.fgColor,
          width: size <= 16 ? 1.0 : 1.4,
        ),
      ),
      child: Icon(
        def.icon,
        size: size * 0.62,
        color: def.fgColor,
      ),
    );
  }
}
