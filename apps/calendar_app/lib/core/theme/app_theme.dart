import 'package:material_ui/material_ui.dart';

class AppColors {
  // 웜 세이지 & 테라코타 (Warm Sage Editorial — 보라색·인디고·라벤더 0% 배제)
  static const primary = Color(0xFF2F6F55); // 딥 세이지 그린
  static const primarySoft = Color(0xFFE6F0EB); // 소프트 세이지 틴트
  static const coral = Color(0xFFD4653F); // 웜 테라코타
  static const coralSoft = Color(0xFFFBEAE3); // 소프트 클레이 틴트
  static const sky = Color(0xFF3B6B8C); // 슬레이트 스틸 블루
  static const skySoft = Color(0xFFE3EDF4);
  static const emerald = Color(0xFF3E8064); // 포레스트 세이지
  static const emeraldSoft = Color(0xFFE2F0E9);
  static const amber = Color(0xFFC28B2C); // 웜 오커 머스타드
  static const amberSoft = Color(0xFFFBF2DC);
  static const amberDark = Color(0xFF7D5714);
  static const violet = Color(0xFF7D6B5D); // 모카 브론즈 (보라색 완전 배제 · API 호환명 유지)
  static const violetSoft = Color(0xFFEFECE8);
  static const kakaoYellow = Color(0xFFFEE500);
  static const kakaoBrown = Color(0xFF3C1E1E);
  static const naverGreen = Color(0xFF03C75A);
  static const googleBlue = Color(0xFF4285F4);

  // 라이트 모드: 웜 아이보리 페이퍼 바탕 + 순백 카드 + 딥 차콜 텍스트
  static const lightBg = Color(0xFFFAF8F4);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightBorder = Color(0xFFEAE5DC);
  static const lightControlBorder = Color(0xFFDAD3C7);
  static const lightOnSurface = Color(0xFF1F2421);

  // 다크 모드: 딥 포레스트 차콜 바탕 + 소프트 세이지 포인트
  static const darkBg = Color(0xFF141715);
  static const darkSurface = Color(0xFF1E2320);
  static const darkBorder = Color(0xFF2E3631);
  static const darkControlBorder = Color(0xFF424D46);
  static const darkOnSurface = Color(0xFFF3F2EE);
  static const darkPrimary = Color(0xFF6BB394);
  static const darkPrimaryLight = Color(0xFFA6D9C2);
  static const darkPrimarySoft = Color(0xFF1F352B);
}

/// ShareCal 전역 모서리 반경(Corner Radius) 통일 토큰
class AppRadius {
  static const double button = 12;
  static const double chip = 12;
  static const double input = 14;
  static const double dropdown = 14;
  static const double card = 18;
  static const double dialog = 22;
  static const double sheet = 24;

  static final BorderRadius buttonBorder = BorderRadius.circular(button);
  static final BorderRadius chipBorder = BorderRadius.circular(chip);
  static final BorderRadius inputBorder = BorderRadius.circular(input);
  static final BorderRadius dropdownBorder = BorderRadius.circular(dropdown);
}

/// ShareCal 7단계 전역 타이포그래피 스케일 (강약 대비 최적화 · 과도한 Bold 지양)
class AppTypography {
  static const TextStyle pageTitle = TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.4);
  static const TextStyle sectionTitle = TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2);
  static const TextStyle cardTitle = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
  static const TextStyle body = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w400, height: 1.45);
  static const TextStyle caption = TextStyle(fontSize: 12, fontWeight: FontWeight.w500);
  static const TextStyle button = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
  static const TextStyle toolbarButton = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
  static const TextStyle micro = TextStyle(fontSize: 11, fontWeight: FontWeight.w600);
}

/// ShareCal 3단계 통일 버튼 규격 (Toolbar 36dp · Standard 40dp · Primary CTA 46dp)
/// - 색상은 각 버튼의 테마(라이트/다크 · primary/tonal/outlined)를 그대로 상속하도록 geometry/typography만 지정
class AppButtonStyles {
  static final ButtonStyle toolbarFilled = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12, vertical: 0)),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: AppRadius.buttonBorder)),
    textStyle: const WidgetStatePropertyAll(AppTypography.toolbarButton),
    visualDensity: VisualDensity.standard,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  static final ButtonStyle toolbarOutlined = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12, vertical: 0)),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: AppRadius.buttonBorder)),
    textStyle: const WidgetStatePropertyAll(AppTypography.toolbarButton),
    visualDensity: VisualDensity.standard,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  static final ButtonStyle toolbarIcon = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(36, 36)),
    maximumSize: const WidgetStatePropertyAll(Size(36, 36)),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: AppRadius.buttonBorder)),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  static final ButtonStyle toolbarSegmented = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
    maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 36)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 0)),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: AppRadius.buttonBorder)),
    textStyle: const WidgetStatePropertyAll(AppTypography.toolbarButton),
    visualDensity: VisualDensity.standard,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  static final ButtonStyle primaryCta = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18, vertical: 0)),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: AppRadius.inputBorder)),
    textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
  );

  static final ButtonStyle dangerFilled = FilledButton.styleFrom(
    backgroundColor: AppColors.coral,
    foregroundColor: Colors.white,
  );
}

class AppTheme {
  static ThemeData light() {
    const controlSide = BorderSide(color: AppColors.lightControlBorder, width: 1.2);
    final buttonShape = RoundedRectangleBorder(borderRadius: AppRadius.buttonBorder);
    final controlShape = RoundedRectangleBorder(borderRadius: AppRadius.inputBorder);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: Brightness.light,
        primary: AppColors.primary,
        surface: AppColors.lightSurface,
        outline: AppColors.lightControlBorder,
        outlineVariant: AppColors.lightBorder,
      ),
      scaffoldBackgroundColor: AppColors.lightBg,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.lightBg,
        foregroundColor: AppColors.lightOnSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: AppTypography.pageTitle.copyWith(color: AppColors.lightOnSurface),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.lightOnSurface,
        contentTextStyle: AppTypography.body.copyWith(color: Colors.white, fontSize: 13),
        actionTextColor: AppColors.darkPrimaryLight,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonBorder),
        elevation: 2,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
        ),
        dragHandleColor: AppColors.lightControlBorder,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 1,
        highlightElevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return AppColors.lightControlBorder;
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: controlSide,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppColors.lightOnSurface,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w500),
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(color: AppColors.lightBorder, width: 0.8),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.lightBorder,
        thickness: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.lightSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.dialog),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.lightSurface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.dropdownBorder,
          side: controlSide,
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(AppColors.lightSurface),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: AppRadius.dropdownBorder,
              side: controlSide,
            ),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurface,
        border: OutlineInputBorder(
          borderRadius: AppRadius.inputBorder,
          borderSide: controlSide,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.inputBorder,
          borderSide: controlSide,
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.inputBorder,
          borderSide: controlSide,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.inputBorder,
          borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
          shape: WidgetStatePropertyAll(buttonShape),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14, vertical: 0)),
          textStyle: const WidgetStatePropertyAll(AppTypography.button),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 40),
          foregroundColor: AppColors.primary,
          side: controlSide,
          shape: buttonShape,
          backgroundColor: AppColors.lightSurface,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          textStyle: AppTypography.button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 38),
          foregroundColor: AppColors.primary,
          shape: buttonShape,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          textStyle: AppTypography.button,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppColors.lightOnSurface,
          shape: buttonShape,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: const WidgetStatePropertyAll(BorderSide(color: AppColors.lightBorder, width: 1)),
          shape: WidgetStatePropertyAll(controlShape),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return AppColors.primarySoft;
            return const Color(0xFFF1EDE6);
          }),
          textStyle: const WidgetStatePropertyAll(AppTypography.toolbarButton),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return AppColors.primary;
            return AppColors.lightOnSurface;
          }),
        ),
      ),
      chipTheme: ChipThemeData(
        showCheckmark: false,
        side: const BorderSide(color: AppColors.lightBorder, width: 0.9),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.chipBorder),
        backgroundColor: AppColors.lightSurface,
        selectedColor: AppColors.primarySoft,
        labelStyle: AppTypography.caption.copyWith(color: AppColors.lightOnSurface),
        secondaryLabelStyle: AppTypography.caption.copyWith(color: AppColors.primary),
        checkmarkColor: AppColors.primary,
        iconTheme: const IconThemeData(color: AppColors.lightOnSurface, size: 16),
      ),
    );
  }

  static ThemeData dark() {
    const controlSide = BorderSide(color: AppColors.darkControlBorder, width: 1.2);
    final buttonShape = RoundedRectangleBorder(borderRadius: AppRadius.buttonBorder);
    final controlShape = RoundedRectangleBorder(borderRadius: AppRadius.inputBorder);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: Brightness.dark,
        primary: AppColors.darkPrimary,
        surface: AppColors.darkSurface,
        outline: AppColors.darkControlBorder,
        outlineVariant: AppColors.darkBorder,
      ),
      scaffoldBackgroundColor: AppColors.darkBg,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.darkBg,
        foregroundColor: AppColors.darkOnSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: AppTypography.pageTitle.copyWith(color: AppColors.darkOnSurface),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF2B322E),
        contentTextStyle: AppTypography.body.copyWith(color: AppColors.darkOnSurface, fontSize: 13),
        actionTextColor: AppColors.darkPrimaryLight,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonBorder),
        elevation: 2,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
        ),
        dragHandleColor: AppColors.darkControlBorder,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.darkPrimary,
        foregroundColor: AppColors.darkBg,
        elevation: 1,
        highlightElevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return AppColors.darkControlBorder;
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: controlSide,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: const Color(0xFF2B322E),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(color: AppColors.darkOnSurface, fontSize: 11.5, fontWeight: FontWeight.w500),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(color: AppColors.darkBorder),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkBorder,
        thickness: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.dialog),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.dropdownBorder,
          side: controlSide,
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(AppColors.darkSurface),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: AppRadius.dropdownBorder,
              side: controlSide,
            ),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurface,
        border: OutlineInputBorder(
          borderRadius: AppRadius.inputBorder,
          borderSide: controlSide,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.inputBorder,
          borderSide: controlSide,
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.inputBorder,
          borderSide: controlSide,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.inputBorder,
          borderSide: const BorderSide(color: AppColors.darkPrimary, width: 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
          shape: WidgetStatePropertyAll(buttonShape),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14, vertical: 0)),
          textStyle: const WidgetStatePropertyAll(AppTypography.button),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 40),
          foregroundColor: AppColors.darkPrimaryLight,
          side: controlSide,
          shape: buttonShape,
          backgroundColor: AppColors.darkSurface,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          textStyle: AppTypography.button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 38),
          foregroundColor: AppColors.darkPrimaryLight,
          shape: buttonShape,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          textStyle: AppTypography.button,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppColors.darkOnSurface,
          shape: buttonShape,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: const WidgetStatePropertyAll(controlSide),
          shape: WidgetStatePropertyAll(controlShape),
          textStyle: const WidgetStatePropertyAll(AppTypography.toolbarButton),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return AppColors.darkPrimaryLight;
            return AppColors.darkOnSurface;
          }),
        ),
      ),
      chipTheme: ChipThemeData(
        showCheckmark: false,
        side: controlSide,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.chipBorder),
        backgroundColor: AppColors.darkSurface,
        selectedColor: AppColors.darkPrimarySoft,
        labelStyle: AppTypography.caption.copyWith(color: AppColors.darkOnSurface),
        secondaryLabelStyle: AppTypography.caption.copyWith(color: AppColors.darkPrimaryLight),
        checkmarkColor: AppColors.darkPrimaryLight,
        iconTheme: const IconThemeData(color: AppColors.darkOnSurface, size: 16),
      ),
    );
  }
}
