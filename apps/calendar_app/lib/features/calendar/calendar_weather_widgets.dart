import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/weather_models.dart';

/// 웜 세이지 & 테라코타 에디토리얼 톤에 맞춘 날씨 아이콘 · 월간 셀 배경 워시 · 주간/일간 요약 위젯
class CalendarWeatherStyle {
  static IconData iconFor(WeatherCondition condition) {
    switch (condition) {
      case WeatherCondition.clear:
        return Icons.wb_sunny_outlined;
      case WeatherCondition.partlyCloudy:
        return Icons.wb_cloudy_outlined;
      case WeatherCondition.cloudy:
        return Icons.cloud_outlined;
      case WeatherCondition.fog:
        return Icons.blur_on_rounded;
      case WeatherCondition.rain:
        return Icons.water_drop_outlined;
      case WeatherCondition.snow:
        return Icons.ac_unit_rounded;
      case WeatherCondition.thunder:
        return Icons.thunderstorm_outlined;
    }
  }

  static Color accentFor(WeatherCondition condition, {required bool isDark}) {
    switch (condition) {
      case WeatherCondition.clear:
        return isDark ? const Color(0xFFE5B55A) : AppColors.amberDark;
      case WeatherCondition.partlyCloudy:
        return isDark ? const Color(0xFFA8B5AD) : AppColors.violet;
      case WeatherCondition.cloudy:
      case WeatherCondition.fog:
        return isDark ? const Color(0xFF9BA6A0) : const Color(0xFF6B726E);
      case WeatherCondition.rain:
      case WeatherCondition.thunder:
        return isDark ? const Color(0xFF7FAAC8) : AppColors.sky;
      case WeatherCondition.snow:
        return isDark ? const Color(0xFFA6D9C2) : AppColors.primary;
    }
  }

  /// 월간 달력 셀용 저채도(8~12%) 에디토리얼 배경 워시 — 일정 칩 가독성을 해치지 않음
  static Color cellBackgroundTint(WeatherCondition condition, {required bool isDark}) {
    switch (condition) {
      case WeatherCondition.clear:
        return isDark
            ? const Color(0xFFC28B2C).withValues(alpha: 0.08)
            : const Color(0xFFFBF2DC).withValues(alpha: 0.45);
      case WeatherCondition.partlyCloudy:
        return isDark
            ? const Color(0xFF7D6B5D).withValues(alpha: 0.08)
            : const Color(0xFFEFECE8).withValues(alpha: 0.35);
      case WeatherCondition.cloudy:
      case WeatherCondition.fog:
        return isDark
            ? const Color(0xFF6B726E).withValues(alpha: 0.10)
            : const Color(0xFFEAE5DC).withValues(alpha: 0.40);
      case WeatherCondition.rain:
      case WeatherCondition.thunder:
        return isDark
            ? const Color(0xFF3B6B8C).withValues(alpha: 0.14)
            : const Color(0xFFE3EDF4).withValues(alpha: 0.52);
      case WeatherCondition.snow:
        return isDark
            ? const Color(0xFF6BB394).withValues(alpha: 0.12)
            : const Color(0xFFE6F0EB).withValues(alpha: 0.48);
    }
  }

  /// 사용자 선택 설정에 따라 간결한 날씨 요약 문자열 생성 (주간/일간 공용)
  static String buildSummaryLine({
    required DailyWeatherForecast forecast,
    required WeatherDisplaySettings settings,
    required AppL10n l10n,
  }) {
    final parts = <String>[
      l10n.t(forecast.labelKo(), forecast.labelEn()),
    ];
    if (settings.showTemperature) {
      final minT = forecast.minTempC.round();
      final maxT = forecast.maxTempC.round();
      if (forecast.currentTempC != null) {
        final curT = forecast.currentTempC!.round();
        parts.add('$curT° ($minT°/$maxT°)');
      } else {
        parts.add('$minT°/$maxT°');
      }
    }
    if (settings.showHumidity && forecast.humidityPct != null) {
      parts.add('${l10n.t('습도', 'RH')} ${forecast.humidityPct}%');
    }
    if (settings.showPrecipitation && forecast.isRainOrSnow && forecast.precipitationMm >= 0.1) {
      final mmStr = forecast.precipitationMm >= 10
          ? '${forecast.precipitationMm.round()}mm'
          : '${forecast.precipitationMm.toStringAsFixed(1)}mm';
      parts.add(forecast.isSnow ? '${l10n.t('강설', 'Snow')} $mmStr' : '${l10n.t('강우', 'Rain')} $mmStr');
    }
    return parts.join(' · ');
  }
}

/// 월간 달력 셀 우상단 컴팩트 날씨 미니 표기 (아이콘 + 기온)
class MonthCellWeatherCorner extends StatelessWidget {
  final DailyWeatherForecast forecast;
  final WeatherDisplaySettings settings;

  const MonthCellWeatherCorner({
    super.key,
    required this.forecast,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = CalendarWeatherStyle.accentFor(forecast.condition, isDark: isDark);
    final tempVal = (forecast.currentTempC ?? forecast.maxTempC).round();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(CalendarWeatherStyle.iconFor(forecast.condition), size: 11.5, color: accent),
        if (settings.showTemperature) ...[
          const SizedBox(width: 2),
          Text(
            '$tempVal°',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ],
      ],
    );
  }
}

/// 주간 달력 날짜칸 우측에 배치되는 컴팩트 날씨 배지
class WeekRowWeatherBadge extends StatelessWidget {
  final DailyWeatherForecast forecast;
  final WeatherDisplaySettings settings;

  const WeekRowWeatherBadge({
    super.key,
    required this.forecast,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = CalendarWeatherStyle.accentFor(forecast.condition, isDark: isDark);
    final bg = CalendarWeatherStyle.cellBackgroundTint(forecast.condition, isDark: isDark);
    final text = CalendarWeatherStyle.buildSummaryLine(
      forecast: forecast,
      settings: settings,
      l10n: l10n,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.25), width: 0.9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CalendarWeatherStyle.iconFor(forecast.condition), size: 13.5, color: accent),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// 일간 상세 패널 상단 1줄 날씨 바 (MET Norway 출처 포함)
class DayDetailWeatherStrip extends StatelessWidget {
  final DailyWeatherForecast forecast;
  final WeatherDisplaySettings settings;
  final String locationLabel;

  const DayDetailWeatherStrip({
    super.key,
    required this.forecast,
    required this.settings,
    required this.locationLabel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = CalendarWeatherStyle.accentFor(forecast.condition, isDark: isDark);
    final bg = CalendarWeatherStyle.cellBackgroundTint(forecast.condition, isDark: isDark);
    final summary = CalendarWeatherStyle.buildSummaryLine(
      forecast: forecast,
      settings: settings,
      l10n: l10n,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.28), width: 0.9),
      ),
      child: Row(
        children: [
          Icon(CalendarWeatherStyle.iconFor(forecast.condition), size: 17, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$locationLabel · $summary',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? AppColors.darkOnSurface : AppColors.lightOnSurface,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            'MET Norway',
            style: TextStyle(
              fontSize: 10,
              color: Theme.of(context).hintColor,
            ),
          ),
        ],
      ),
    );
  }
}
