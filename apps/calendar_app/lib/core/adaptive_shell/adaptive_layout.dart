import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';

/// Material 3 + Apple HIG 표준 4단계 논리 해상도(dp/pt) 브레이크포인트
enum WindowSizeClass {
  /// < 600dp: 스마트폰, 폴더블 접힘(커버 화면), 태블릿 1/3 분할 화면
  compact,

  /// 600 ~ 839dp: iPad mini 세로, 11" 태블릿 세로·1/2 분할, Galaxy Z Fold 펼침
  medium,

  /// 840 ~ 1199dp: iPad 11" 가로, iPad Pro 13" 세로, Galaxy Tab 가로
  expanded,

  /// >= 1200dp: iPad Pro 13" 가로, Galaxy Tab Ultra 14.6" 가로, 데스크탑
  large,
}

/// 폴더블 기기 힌지(접힘선) 자세 감지 상태
enum FoldablePosture {
  /// 일반 기기(스마트폰·태블릿·데스크탑)
  none,

  /// 폴더블 완전 펼침 상태 (평면 태블릿 모드)
  flatUnfolded,

  /// 세로 힌지 반접힘 (책 모드: 좌/우 분할, 힌지 영역 회피)
  halfOpenedBook,

  /// 가로 힌지 반접힘 (테이블탑/플렉스 모드: 상/하 분할, 힌지 영역 회피)
  halfOpenedTabletop,
}

enum AdaptiveNavKind {
  bottomBar,
  rail,
  sidebar,
}

enum CalendarDetailLayout {
  /// 스마트폰: 날짜 탭 시 하단 바텀시트
  bottomSheet,

  /// Medium 세로 태블릿/폴더블: 상단 달력(58%) + 하단 선택일 상세(42%)
  bottomSplit,

  /// Expanded/Large/가로 태블릿: 좌측 달력(64%) + 우측 선택일 상세(36%)
  sidePanel,

  /// 폴더블 책 모드: 세로 힌지 기준 좌/우 분리 (힌지 폭만큼 여백 확보)
  hingeBookSplit,

  /// 폴더블 테이블탑 모드: 가로 힌지 기준 상/하 분리 (힌지 높이만큼 여백 확보)
  hingeTabletopSplit,
}

/// 기기 해상도 · 방향 · 폴더블 힌지를 실시간으로 계산하는 능동 레이아웃 스펙
class AdaptiveLayoutSpec {
  final double width;
  final double height;
  final WindowSizeClass sizeClass;
  final Orientation orientation;
  final FoldablePosture posture;
  final Rect? hingeBounds;

  const AdaptiveLayoutSpec({
    required this.width,
    required this.height,
    required this.sizeClass,
    required this.orientation,
    required this.posture,
    this.hingeBounds,
  });

  static WindowSizeClass classifyWidth(double width) {
    if (width < 600) return WindowSizeClass.compact;
    if (width < 840) return WindowSizeClass.medium;
    if (width < 1200) return WindowSizeClass.expanded;
    return WindowSizeClass.large;
  }

  /// 실시간 창 크기(constraints) + MediaQuery(displayFeatures)로 능동 스펙 계산
  factory AdaptiveLayoutSpec.from({
    required double width,
    required double height,
    List<ui.DisplayFeature> displayFeatures = const [],
  }) {
    final sizeClass = classifyWidth(width);
    final orientation =
        width >= height ? Orientation.landscape : Orientation.portrait;

    FoldablePosture posture = FoldablePosture.none;
    Rect? hingeBounds;

    for (final feature in displayFeatures) {
      final isFoldOrHinge = feature.type == ui.DisplayFeatureType.hinge ||
          feature.type == ui.DisplayFeatureType.fold;
      if (!isFoldOrHinge) continue;

      final bounds = feature.bounds;
      final isVerticalHinge = bounds.height >= bounds.width;
      hingeBounds = bounds;

      if (feature.state == ui.DisplayFeatureState.postureHalfOpened) {
        posture = isVerticalHinge
            ? FoldablePosture.halfOpenedBook
            : FoldablePosture.halfOpenedTabletop;
      } else if (feature.state == ui.DisplayFeatureState.postureFlat) {
        posture = FoldablePosture.flatUnfolded;
      }
      break;
    }

    return AdaptiveLayoutSpec(
      width: width,
      height: height,
      sizeClass: sizeClass,
      orientation: orientation,
      posture: posture,
      hingeBounds: hingeBounds,
    );
  }

  factory AdaptiveLayoutSpec.of(BuildContext context) {
    final mq = MediaQuery.of(context);
    return AdaptiveLayoutSpec.from(
      width: mq.size.width,
      height: mq.size.height,
      displayFeatures: mq.displayFeatures,
    );
  }

  bool get isCompact => sizeClass == WindowSizeClass.compact;
  bool get isMedium => sizeClass == WindowSizeClass.medium;
  bool get isExpanded => sizeClass == WindowSizeClass.expanded;
  bool get isLarge => sizeClass == WindowSizeClass.large;
  bool get isTabletOrLarger => !isCompact;

  AdaptiveNavKind get navigationKind {
    // 세로보기(Portrait): 스마트폰·폴더블·태블릿 모두 하단 가로 스와이프 탭바 사용
    if (orientation == Orientation.portrait) {
      return AdaptiveNavKind.bottomBar;
    }
    // 가로보기(Landscape): 좌측 사이드바(Large) 또는 좌측 레일
    if (sizeClass == WindowSizeClass.large) {
      return AdaptiveNavKind.sidebar;
    }
    return AdaptiveNavKind.rail;
  }

  CalendarDetailLayout get detailLayout {
    if (posture == FoldablePosture.halfOpenedBook &&
        hingeBounds != null &&
        width >= 520) {
      return CalendarDetailLayout.hingeBookSplit;
    }
    if (posture == FoldablePosture.halfOpenedTabletop &&
        hingeBounds != null &&
        height >= 520) {
      return CalendarDetailLayout.hingeTabletopSplit;
    }
    if (isCompact) {
      return CalendarDetailLayout.bottomSheet;
    }
    // 세로 태블릿(iPad mini/11"/13", Galaxy Tab, Fold 펼침 세로): 상단 달력 + 하단 상세 분할
    if (!isCompact && orientation == Orientation.portrait && height >= 700) {
      return CalendarDetailLayout.bottomSplit;
    }
    return CalendarDetailLayout.sidePanel;
  }

  /// 스마트폰은 바텀시트, 태블릿/폴더블 펼침/데스크탑은 중앙 팝업 다이얼로그로 자동 전환
  bool get useDialogModals => !isCompact;

  /// 카드/대시보드 그리드 컬럼 수
  int get gridColumns {
    switch (sizeClass) {
      case WindowSizeClass.compact:
        return 1;
      case WindowSizeClass.medium:
      case WindowSizeClass.expanded:
        return 2;
      case WindowSizeClass.large:
        return 3;
    }
  }

  /// 달력 주(Week) 행 높이에 따른 셀당 표시 가능한 단일 일정 최대 개수
  static int maxSingleEventsForRowHeight(double rowHeight, double topOffset) {
    final available = rowHeight - topOffset - 22;
    if (available >= 78) return 4;
    if (available >= 56) return 3;
    if (available >= 36) return 2;
    return 1;
  }
}

/// 스마트폰에서는 하단 바텀시트, 태블릿·폴더블 펼침·데스크탑에서는 중앙 다이얼로그로 능동 표시
Future<T?> showAdaptiveModal<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 580,
  double maxHeightFactor = 0.88,
}) {
  final spec = AdaptiveLayoutSpec.of(context);
  if (!spec.useDialogModals) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: builder,
    );
  }

  return showDialog<T>(
    context: context,
    builder: (ctx) => Dialog(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: MediaQuery.of(ctx).size.height * maxHeightFactor,
        ),
        child: builder(ctx),
      ),
    ),
  );
}
