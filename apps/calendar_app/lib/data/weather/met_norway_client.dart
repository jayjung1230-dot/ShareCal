import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../../domain/models/weather_models.dart';

class WeatherFetchOutcome {
  final Map<String, DailyWeatherForecast> forecasts;
  final String locationLabel;
  final bool fromCache;
  final String? errorMessage;

  const WeatherFetchOutcome({
    required this.forecasts,
    required this.locationLabel,
    this.fromCache = false,
    this.errorMessage,
  });
}

/// MET Norway (api.met.no) Locationforecast 2.0 제로 서버 날씨 클라이언트
/// - 상용 앱 무료 허용 (CC BY 4.0 / NLOD 2.0 · API 키 불필요)
/// - 필수 User-Agent 헤더 및 3시간 로컬 캐싱 준수
class MetNorwayWeatherClient {
  static const String _userAgent = 'ShareCal/1.0 (https://sharecal.app; support@sharecal.app)';
  static const String _cacheKey = 'sharecal_met_norway_cache_v1';
  static const int _cacheTtlMs = 3 * 60 * 60 * 1000; // 3시간

  static Future<WeatherFetchOutcome> fetchForecast({
    required double lat,
    required double lon,
    required String locationLabel,
    bool forceRefresh = false,
  }) async {
    final latStr = lat.toStringAsFixed(2);
    final lonStr = lon.toStringAsFixed(2);
    final coordKey = '$latStr,$lonStr';

    final prefs = await SharedPreferences.getInstance();
    if (!forceRefresh) {
      final cachedRaw = prefs.getString(_cacheKey);
      if (cachedRaw != null) {
        try {
          final cached = jsonDecode(cachedRaw) as Map<String, dynamic>;
          final savedCoord = cached['coordKey']?.toString();
          final savedAtMs = (cached['savedAtMs'] as num?)?.toInt() ?? 0;
          final ageMs = DateTime.now().millisecondsSinceEpoch - savedAtMs;
          if (savedCoord == coordKey && ageMs >= 0 && ageMs < _cacheTtlMs) {
            final items = (cached['forecasts'] as Map<String, dynamic>?) ?? const {};
            final parsed = <String, DailyWeatherForecast>{};
            for (final e in items.entries) {
              if (e.value is Map<String, dynamic>) {
                parsed[e.key] = DailyWeatherForecast.fromJson(e.value as Map<String, dynamic>);
              }
            }
            if (parsed.isNotEmpty) {
              return WeatherFetchOutcome(
                forecasts: parsed,
                locationLabel: locationLabel,
                fromCache: true,
              );
            }
          }
        } catch (_) {}
      }
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final uri = Uri.https(
        'api.met.no',
        '/weatherapi/locationforecast/2.0/compact',
        {'lat': latStr, 'lon': lonStr},
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();

      if (resp.statusCode != 200) {
        return WeatherFetchOutcome(
          forecasts: const {},
          locationLabel: locationLabel,
          errorMessage: '날씨 조회 실패 (HTTP ${resp.statusCode})',
        );
      }

      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final forecasts = MetNorwayParser.parseLocationForecastJson(decoded);
      if (forecasts.isNotEmpty) {
        final cachePayload = {
          'coordKey': coordKey,
          'savedAtMs': DateTime.now().millisecondsSinceEpoch,
          'forecasts': {
            for (final e in forecasts.entries) e.key: e.value.toJson(),
          },
        };
        await prefs.setString(_cacheKey, jsonEncode(cachePayload));
      }
      return WeatherFetchOutcome(
        forecasts: forecasts,
        locationLabel: locationLabel,
      );
    } catch (_) {
      return WeatherFetchOutcome(
        forecasts: const {},
        locationLabel: locationLabel,
        errorMessage: '네트워크 연결을 확인해 주세요.',
      );
    } finally {
      client.close();
    }
  }
}
