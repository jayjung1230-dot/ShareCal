// MET Norway (api.met.no) 기반 일별 날씨 예보 도메인 모델 & 순수 Dart 파서 (UI/플랫폼 의존성 0)

enum WeatherCondition {
  clear,
  partlyCloudy,
  cloudy,
  fog,
  rain,
  snow,
  thunder,
}

class WeatherCityPreset {
  final String id;
  final String nameKo;
  final String nameEn;
  final double lat;
  final double lon;

  const WeatherCityPreset({
    required this.id,
    required this.nameKo,
    required this.nameEn,
    required this.lat,
    required this.lon,
  });
}

const List<WeatherCityPreset> kWeatherCityPresets = [
  WeatherCityPreset(id: 'seoul', nameKo: '서울', nameEn: 'Seoul', lat: 37.57, lon: 126.98),
  WeatherCityPreset(id: 'incheon', nameKo: '인천', nameEn: 'Incheon', lat: 37.46, lon: 126.71),
  WeatherCityPreset(id: 'suwon', nameKo: '수원', nameEn: 'Suwon', lat: 37.26, lon: 127.03),
  WeatherCityPreset(id: 'sejong', nameKo: '세종', nameEn: 'Sejong', lat: 36.48, lon: 127.29),
  WeatherCityPreset(id: 'daejeon', nameKo: '대전', nameEn: 'Daejeon', lat: 36.35, lon: 127.38),
  WeatherCityPreset(id: 'daegu', nameKo: '대구', nameEn: 'Daegu', lat: 35.87, lon: 128.60),
  WeatherCityPreset(id: 'gwangju', nameKo: '광주', nameEn: 'Gwangju', lat: 35.16, lon: 126.85),
  WeatherCityPreset(id: 'busan', nameKo: '부산', nameEn: 'Busan', lat: 35.18, lon: 129.08),
  WeatherCityPreset(id: 'ulsan', nameKo: '울산', nameEn: 'Ulsan', lat: 35.54, lon: 129.31),
  WeatherCityPreset(id: 'gangneung', nameKo: '강릉', nameEn: 'Gangneung', lat: 37.75, lon: 128.88),
  WeatherCityPreset(id: 'jeonju', nameKo: '전주', nameEn: 'Jeonju', lat: 35.82, lon: 127.15),
  WeatherCityPreset(id: 'jeju', nameKo: '제주', nameEn: 'Jeju', lat: 33.50, lon: 126.53),
  WeatherCityPreset(id: 'tokyo', nameKo: '도쿄', nameEn: 'Tokyo', lat: 35.68, lon: 139.65),
  WeatherCityPreset(id: 'newyork', nameKo: '뉴욕', nameEn: 'New York', lat: 40.71, lon: -74.01),
  WeatherCityPreset(id: 'london', nameKo: '런던', nameEn: 'London', lat: 51.51, lon: -0.13),
  WeatherCityPreset(id: 'paris', nameKo: '파리', nameEn: 'Paris', lat: 48.86, lon: 2.35),
  WeatherCityPreset(id: 'sydney', nameKo: '시드니', nameEn: 'Sydney', lat: -33.87, lon: 151.21),
];

WeatherCityPreset findWeatherCityPreset(String id) {
  for (final c in kWeatherCityPresets) {
    if (c.id == id) return c;
  }
  return kWeatherCityPresets.first;
}

class WeatherDisplaySettings {
  final bool enabled;
  final bool useCurrentLocation;
  final String cityId;
  final bool showMonthBackground;
  final bool showTemperature;
  final bool showHumidity;
  final bool showPrecipitation;

  const WeatherDisplaySettings({
    this.enabled = false,
    this.useCurrentLocation = false,
    this.cityId = 'seoul',
    this.showMonthBackground = true,
    this.showTemperature = true,
    this.showHumidity = false,
    this.showPrecipitation = true,
  });

  WeatherDisplaySettings copyWith({
    bool? enabled,
    bool? useCurrentLocation,
    String? cityId,
    bool? showMonthBackground,
    bool? showTemperature,
    bool? showHumidity,
    bool? showPrecipitation,
  }) {
    return WeatherDisplaySettings(
      enabled: enabled ?? this.enabled,
      useCurrentLocation: useCurrentLocation ?? this.useCurrentLocation,
      cityId: cityId ?? this.cityId,
      showMonthBackground: showMonthBackground ?? this.showMonthBackground,
      showTemperature: showTemperature ?? this.showTemperature,
      showHumidity: showHumidity ?? this.showHumidity,
      showPrecipitation: showPrecipitation ?? this.showPrecipitation,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'useCurrentLocation': useCurrentLocation,
        'cityId': cityId,
        'showMonthBackground': showMonthBackground,
        'showTemperature': showTemperature,
        'showHumidity': showHumidity,
        'showPrecipitation': showPrecipitation,
      };

  factory WeatherDisplaySettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const WeatherDisplaySettings();
    return WeatherDisplaySettings(
      enabled: json['enabled'] as bool? ?? false,
      useCurrentLocation: json['useCurrentLocation'] as bool? ?? false,
      cityId: json['cityId'] as String? ?? 'seoul',
      showMonthBackground: json['showMonthBackground'] as bool? ?? true,
      showTemperature: json['showTemperature'] as bool? ?? true,
      showHumidity: json['showHumidity'] as bool? ?? false,
      showPrecipitation: json['showPrecipitation'] as bool? ?? true,
    );
  }
}

class DailyWeatherForecast {
  final String dateKey; // 'yyyy-MM-dd'
  final WeatherCondition condition;
  final String symbolCode;
  final double? currentTempC; // 오늘 날짜에만 현재 기온 포함
  final double minTempC;
  final double maxTempC;
  final int? humidityPct;
  final double precipitationMm;

  const DailyWeatherForecast({
    required this.dateKey,
    required this.condition,
    required this.symbolCode,
    this.currentTempC,
    required this.minTempC,
    required this.maxTempC,
    this.humidityPct,
    this.precipitationMm = 0,
  });

  bool get isSnow => condition == WeatherCondition.snow;
  bool get isRainOrSnow =>
      condition == WeatherCondition.rain ||
      condition == WeatherCondition.snow ||
      condition == WeatherCondition.thunder ||
      precipitationMm >= 0.2;

  String labelKo() {
    switch (condition) {
      case WeatherCondition.clear:
        return '맑음';
      case WeatherCondition.partlyCloudy:
        return '구름 조금';
      case WeatherCondition.cloudy:
        return '흐림';
      case WeatherCondition.fog:
        return '안개';
      case WeatherCondition.rain:
        return '비';
      case WeatherCondition.snow:
        return '눈';
      case WeatherCondition.thunder:
        return '뇌우';
    }
  }

  String labelEn() {
    switch (condition) {
      case WeatherCondition.clear:
        return 'Clear';
      case WeatherCondition.partlyCloudy:
        return 'Partly Cloudy';
      case WeatherCondition.cloudy:
        return 'Cloudy';
      case WeatherCondition.fog:
        return 'Fog';
      case WeatherCondition.rain:
        return 'Rain';
      case WeatherCondition.snow:
        return 'Snow';
      case WeatherCondition.thunder:
        return 'Storm';
    }
  }

  Map<String, dynamic> toJson() => {
        'dateKey': dateKey,
        'condition': condition.name,
        'symbolCode': symbolCode,
        'currentTempC': currentTempC,
        'minTempC': minTempC,
        'maxTempC': maxTempC,
        'humidityPct': humidityPct,
        'precipitationMm': precipitationMm,
      };

  factory DailyWeatherForecast.fromJson(Map<String, dynamic> json) {
    final condName = json['condition']?.toString() ?? 'clear';
    final cond = WeatherCondition.values.firstWhere(
      (c) => c.name == condName,
      orElse: () => WeatherCondition.clear,
    );
    return DailyWeatherForecast(
      dateKey: json['dateKey']?.toString() ?? '',
      condition: cond,
      symbolCode: json['symbolCode']?.toString() ?? 'clearsky_day',
      currentTempC: (json['currentTempC'] as num?)?.toDouble(),
      minTempC: (json['minTempC'] as num?)?.toDouble() ?? 0,
      maxTempC: (json['maxTempC'] as num?)?.toDouble() ?? 0,
      humidityPct: (json['humidityPct'] as num?)?.round(),
      precipitationMm: (json['precipitationMm'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// MET Norway Locationforecast 2.0 JSON 순수 Dart 파서
class MetNorwayParser {
  static String formatDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static WeatherCondition mapSymbolToCondition(String symbolCode) {
    final s = symbolCode.toLowerCase();
    if (s.contains('thunder')) return WeatherCondition.thunder;
    if (s.contains('snow') || s.contains('sleet')) return WeatherCondition.snow;
    if (s.contains('rain') || s.contains('shower')) return WeatherCondition.rain;
    if (s.contains('fog')) return WeatherCondition.fog;
    if (s.contains('partlycloudy') || s.contains('fair')) return WeatherCondition.partlyCloudy;
    if (s.contains('cloudy')) return WeatherCondition.cloudy;
    return WeatherCondition.clear;
  }

  static int _conditionSeverity(WeatherCondition c) {
    switch (c) {
      case WeatherCondition.thunder:
        return 6;
      case WeatherCondition.snow:
        return 5;
      case WeatherCondition.rain:
        return 4;
      case WeatherCondition.fog:
        return 3;
      case WeatherCondition.cloudy:
        return 2;
      case WeatherCondition.partlyCloudy:
        return 1;
      case WeatherCondition.clear:
        return 0;
    }
  }

  /// MET Norway `locationforecast/2.0/compact` 응답을 날짜별(`yyyy-MM-dd`) 요약으로 집계
  static Map<String, DailyWeatherForecast> parseLocationForecastJson(
    Map<String, dynamic> root, {
    DateTime? referenceNow,
  }) {
    final now = referenceNow ?? DateTime.now();
    final todayKey = formatDateKey(now);
    final props = root['properties'] as Map<String, dynamic>?;
    final series = (props?['timeseries'] as List?)?.whereType<Map<String, dynamic>>() ?? const [];

    final tempsByDay = <String, List<double>>{};
    final humsByDay = <String, List<double>>{};
    final precipByDay = <String, double>{};
    final symbolsByDay = <String, List<String>>{};
    double? todayCurrentTemp;
    int? todayCurrentHum;
    int bestNowDiffMs = 1 << 60;

    for (final entry in series) {
      final rawTime = entry['time']?.toString();
      if (rawTime == null) continue;
      final utc = DateTime.tryParse(rawTime);
      if (utc == null) continue;
      final local = utc.toLocal();
      final key = formatDateKey(local);

      final data = entry['data'] as Map<String, dynamic>?;
      final instant = (data?['instant'] as Map<String, dynamic>?)?['details'] as Map<String, dynamic>?;
      final temp = (instant?['air_temperature'] as num?)?.toDouble();
      final hum = (instant?['relative_humidity'] as num?)?.toDouble();

      if (temp != null) {
        (tempsByDay[key] ??= <double>[]).add(temp);
        if (key == todayKey) {
          final diff = (local.millisecondsSinceEpoch - now.millisecondsSinceEpoch).abs();
          if (diff < bestNowDiffMs) {
            bestNowDiffMs = diff;
            todayCurrentTemp = temp;
            if (hum != null) todayCurrentHum = hum.round();
          }
        }
      }
      if (hum != null) {
        (humsByDay[key] ??= <double>[]).add(hum);
      }

      final next1 = data?['next_1_hours'] as Map<String, dynamic>?;
      final next6 = data?['next_6_hours'] as Map<String, dynamic>?;
      final next12 = data?['next_12_hours'] as Map<String, dynamic>?;

      final sym = (next1?['summary'] as Map<String, dynamic>?)?['symbol_code']?.toString() ??
          (next6?['summary'] as Map<String, dynamic>?)?['symbol_code']?.toString() ??
          (next12?['summary'] as Map<String, dynamic>?)?['symbol_code']?.toString();
      if (sym != null && sym.isNotEmpty) {
        (symbolsByDay[key] ??= <String>[]).add(sym);
      }

      // 중복 합산 방지를 위해 1시간 구간 우선, 없으면 6시간 구간 강수량 집계
      final p1 = ((next1?['details'] as Map<String, dynamic>?)?['precipitation_amount'] as num?)?.toDouble();
      final p6 = ((next6?['details'] as Map<String, dynamic>?)?['precipitation_amount'] as num?)?.toDouble();
      final addP = p1 ?? (p6 != null ? p6 / 6.0 : 0.0);
      if (addP > 0) {
        precipByDay[key] = (precipByDay[key] ?? 0.0) + addP;
      }
    }

    final result = <String, DailyWeatherForecast>{};
    for (final entry in tempsByDay.entries) {
      final key = entry.key;
      final temps = entry.value;
      if (temps.isEmpty) continue;
      double minT = temps.first;
      double maxT = temps.first;
      for (final t in temps) {
        if (t < minT) minT = t;
        if (t > maxT) maxT = t;
      }

      final hums = humsByDay[key];
      int? avgHum;
      if (key == todayKey && todayCurrentHum != null) {
        avgHum = todayCurrentHum;
      } else if (hums != null && hums.isNotEmpty) {
        avgHum = (hums.reduce((a, b) => a + b) / hums.length).round();
      }

      final syms = symbolsByDay[key] ?? const ['clearsky_day'];
      String chosenSym = syms.first;
      WeatherCondition chosenCond = mapSymbolToCondition(chosenSym);
      for (final s in syms) {
        final c = mapSymbolToCondition(s);
        if (_conditionSeverity(c) > _conditionSeverity(chosenCond)) {
          chosenCond = c;
          chosenSym = s;
        }
      }

      final rawPrecip = precipByDay[key] ?? 0.0;
      final roundedPrecip = (rawPrecip * 10).round() / 10.0;

      result[key] = DailyWeatherForecast(
        dateKey: key,
        condition: chosenCond,
        symbolCode: chosenSym,
        currentTempC: key == todayKey ? todayCurrentTemp : null,
        minTempC: minT,
        maxTempC: maxT,
        humidityPct: avgHum,
        precipitationMm: roundedPrecip,
      );
    }
    return result;
  }
}
