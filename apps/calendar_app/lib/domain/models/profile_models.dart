import 'package:material_ui/material_ui.dart';

/// 대한민국 교육부 국가교육과정 기준 학교급별 표준 프리셋
enum SchoolLevel {
  elementary,
  middle,
  high,
  university50,
  university75,
}

extension SchoolLevelPreset on SchoolLevel {
  String get labelKo {
    switch (this) {
      case SchoolLevel.elementary:
        return '초등학교 (40분제)';
      case SchoolLevel.middle:
        return '중학교 (45분제)';
      case SchoolLevel.high:
        return '고등학교 (50분제)';
      case SchoolLevel.university50:
        return '대학교 (50분 교시제)';
      case SchoolLevel.university75:
        return '대학교 (75분 블록제)';
    }
  }

  String get labelEn {
    switch (this) {
      case SchoolLevel.elementary:
        return 'Elementary (40m)';
      case SchoolLevel.middle:
        return 'Middle School (45m)';
      case SchoolLevel.high:
        return 'High School (50m)';
      case SchoolLevel.university50:
        return 'University (50m)';
      case SchoolLevel.university75:
        return 'University (75m)';
    }
  }

  String get shortTag {
    switch (this) {
      case SchoolLevel.elementary:
        return '초등 40분';
      case SchoolLevel.middle:
        return '중등 45분';
      case SchoolLevel.high:
        return '고등 50분';
      case SchoolLevel.university50:
        return '대학 50분';
      case SchoolLevel.university75:
        return '대학 75분';
    }
  }

  int get periodMinutes {
    switch (this) {
      case SchoolLevel.elementary:
        return 40;
      case SchoolLevel.middle:
        return 45;
      case SchoolLevel.high:
        return 50;
      case SchoolLevel.university50:
        return 50;
      case SchoolLevel.university75:
        return 75;
    }
  }

  int get breakMinutes {
    switch (this) {
      case SchoolLevel.university75:
        return 15;
      default:
        return 10;
    }
  }

  /// 기본 1교시 시작 시각 (분 단위, 예: 09:00 = 540)
  int get defaultStartMinutes {
    switch (this) {
      case SchoolLevel.elementary:
        return 9 * 60; // 09:00
      case SchoolLevel.middle:
        return 8 * 60 + 50; // 08:50
      case SchoolLevel.high:
        return 8 * 60 + 30; // 08:30
      case SchoolLevel.university50:
      case SchoolLevel.university75:
        return 9 * 60; // 09:00
    }
  }

  int get defaultPeriodCount {
    switch (this) {
      case SchoolLevel.elementary:
        return 6;
      case SchoolLevel.middle:
        return 7;
      case SchoolLevel.high:
        return 7;
      case SchoolLevel.university50:
        return 9;
      case SchoolLevel.university75:
        return 6;
    }
  }

  /// 점심시간이 들어가는 교시 뒤 (0이면 별도 고정 점심시간 없음)
  int get defaultLunchAfterPeriod {
    switch (this) {
      case SchoolLevel.elementary:
      case SchoolLevel.middle:
      case SchoolLevel.high:
        return 4;
      case SchoolLevel.university50:
      case SchoolLevel.university75:
        return 0;
    }
  }

  int get defaultLunchMinutes {
    switch (this) {
      case SchoolLevel.elementary:
        return 45;
      case SchoolLevel.middle:
        return 50;
      case SchoolLevel.high:
        return 55;
      case SchoolLevel.university50:
      case SchoolLevel.university75:
        return 0;
    }
  }
}

/// 시간표 · 프로젝트 트래커 · 가족 일정에서 공용으로 사용하는 구성원 프로필 (본인, 첫째, 둘째 등)
class FamilyProfile {
  final String id;
  final String name;
  final String subtitle; // 예: 고3, 중2, 대학교 2학년, 직장인
  final SchoolLevel schoolLevel;
  final int colorValue;
  final int updatedAtMs;

  const FamilyProfile({
    required this.id,
    required this.name,
    this.subtitle = '',
    this.schoolLevel = SchoolLevel.high,
    required this.colorValue,
    required this.updatedAtMs,
  });

  Color get color => Color(colorValue);

  String get displayLabel => subtitle.trim().isEmpty ? name : '$name · $subtitle';

  FamilyProfile copyWith({
    String? name,
    String? subtitle,
    SchoolLevel? schoolLevel,
    int? colorValue,
    int? updatedAtMs,
  }) {
    return FamilyProfile(
      id: id,
      name: name ?? this.name,
      subtitle: subtitle ?? this.subtitle,
      schoolLevel: schoolLevel ?? this.schoolLevel,
      colorValue: colorValue ?? this.colorValue,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'subtitle': subtitle,
        'schoolLevel': schoolLevel.name,
        'colorValue': colorValue,
        'updatedAtMs': updatedAtMs,
      };

  factory FamilyProfile.fromJson(Map<String, dynamic> json) => FamilyProfile(
        id: json['id'] as String,
        name: json['name'] as String,
        subtitle: json['subtitle'] as String? ?? '',
        schoolLevel: SchoolLevel.values.firstWhere(
          (e) => e.name == json['schoolLevel'],
          orElse: () => SchoolLevel.high,
        ),
        colorValue: json['colorValue'] as int? ?? 0xFF2F6F55,
        updatedAtMs: json['updatedAtMs'] as int? ?? 0,
      );
}
