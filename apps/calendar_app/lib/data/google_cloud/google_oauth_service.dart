import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../platform_bridges/native_bridge/native_platform_bridge.dart';

class GoogleOAuthTokens {
  final String accessToken;
  final String? refreshToken;
  final int expiresAtMs;
  final String? email;

  const GoogleOAuthTokens({
    required this.accessToken,
    this.refreshToken,
    required this.expiresAtMs,
    this.email,
  });

  bool get isExpired =>
      DateTime.now().millisecondsSinceEpoch >= (expiresAtMs - 300000); // 만료 5분 전 선제 갱신

  Map<String, dynamic> toJson() => {
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'expiresAtMs': expiresAtMs,
        'email': email,
      };

  factory GoogleOAuthTokens.fromJson(Map<String, dynamic> json) => GoogleOAuthTokens(
        accessToken: json['accessToken'] as String? ?? '',
        refreshToken: json['refreshToken'] as String?,
        expiresAtMs: json['expiresAtMs'] as int? ?? 0,
        email: json['email'] as String?,
      );
}

class GoogleSignInOutcome {
  final bool success;
  final bool needsClientIdConfig;
  final GoogleOAuthTokens? tokens;
  final String message;

  const GoogleSignInOutcome({
    required this.success,
    this.needsClientIdConfig = false,
    this.tokens,
    required this.message,
  });
}

/// 방식 2: 무서버 클라이언트 직접 원탭 Google OAuth 2.0 (RFC 7636 S256 PKCE + 무음 자동 갱신)
/// - 개발자 서버로 토큰을 전송하지 않으며, CASA 유료 감사를 회피하는 비민감 스코프(drive.appdata) 우선 사용
class GoogleOAuthService {
  static const String _genericClientId =
      String.fromEnvironment('GOOGLE_OAUTH_CLIENT_ID', defaultValue: '');
  static const String _androidClientId =
      String.fromEnvironment('GOOGLE_ANDROID_CLIENT_ID', defaultValue: '');
  static const String _desktopClientId =
      String.fromEnvironment('GOOGLE_DESKTOP_CLIENT_ID', defaultValue: '');
  static const String _genericClientSecret =
      String.fromEnvironment('GOOGLE_OAUTH_CLIENT_SECRET', defaultValue: '');
  static const String _desktopClientSecret =
      String.fromEnvironment('GOOGLE_DESKTOP_CLIENT_SECRET', defaultValue: '');

  static bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  /// 플랫폼별 OAuth Client ID 자동 선택 (Android / Desktop 분리 지원)
  static String get clientId {
    if (defaultTargetPlatform == TargetPlatform.android &&
        _androidClientId.trim().isNotEmpty) {
      return _androidClientId.trim();
    }
    if (_isDesktop && _desktopClientId.trim().isNotEmpty) {
      return _desktopClientId.trim();
    }
    return _genericClientId.trim();
  }

  static String get clientSecret {
    if (_isDesktop && _desktopClientSecret.trim().isNotEmpty) {
      return _desktopClientSecret.trim();
    }
    return _genericClientSecret.trim();
  }

  /// 권장 스코프: 이메일 프로필 + 앱 전용 숨김 폴더(appDataFolder) + 공동 달력/일정(calendar) + Tasks(tasks)
  static const String defaultScopes =
      'openid email profile https://www.googleapis.com/auth/drive.appdata https://www.googleapis.com/auth/calendar https://www.googleapis.com/auth/tasks';

  static bool get isConfigured => clientId.isNotEmpty;

  /// Android/iOS Client ID(xxx.apps.googleusercontent.com) -> 역순 커스텀 스킴 산출
  static String? reversedClientIdScheme(String rawClientId) {
    final trimmed = rawClientId.trim();
    const suffix = '.apps.googleusercontent.com';
    if (!trimmed.endsWith(suffix)) return null;
    final prefix = trimmed.substring(0, trimmed.length - suffix.length);
    if (prefix.isEmpty) return null;
    return 'com.googleusercontent.apps.$prefix';
  }

  /// RFC 7636 PKCE code_verifier 생성 (URL-safe Base64)
  static String generateCodeVerifier() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// 순수 Dart SHA-256 구현 (외부 패키지 의존 없이 S256 PKCE 챌린지 생성)
  static String computeS256Challenge(String verifier) {
    final digest = _sha256(utf8.encode(verifier));
    return base64UrlEncode(digest).replaceAll('=', '');
  }

  /// 원탭 Google OAuth 2.0 PKCE 로그인 (데스크탑 Loopback HttpServer 지원)
  static Future<GoogleSignInOutcome> signInWithOneTap() async {
    if (!isConfigured) {
      return const GoogleSignInOutcome(
        success: false,
        needsClientIdConfig: true,
        message: 'Google Cloud OAuth 클라이언트 ID가 아직 설정되지 않았습니다. 기기 기본 달력(방식 1)으로 즉시 사용하실 수 있습니다.',
      );
    }

    if (kIsWeb) {
      return const GoogleSignInOutcome(
        success: false,
        message: '웹 환경에서는 네이티브 앱에서 Google 연동을 진행해 주세요.',
      );
    }

    // Android: Google 공식 역순 Client ID 커스텀 스킴 리다이렉트 + S256 PKCE
    if (defaultTargetPlatform == TargetPlatform.android) {
      return _signInAndroidCustomScheme();
    }

    HttpServer? server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final redirectUri = 'http://127.0.0.1:${server.port}/oauth2callback';
      final verifier = generateCodeVerifier();
      final challenge = computeS256Challenge(verifier);
      final stateToken = generateCodeVerifier().substring(0, 16);

      final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': clientId.trim(),
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': defaultScopes,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'access_type': 'offline',
        'prompt': 'consent select_account',
        'state': stateToken,
      });

      final launched = await launchUrl(authUri, mode: LaunchMode.externalApplication);
      if (!launched) {
        return const GoogleSignInOutcome(
          success: false,
          message: '브라우저에서 Google 로그인 창을 열 수 없습니다.',
        );
      }

      // 사용자가 브라우저에서 계정 선택 후 리다이렉트될 때까지 최대 2분 대기
      final codeCompleter = Completer<String?>();
      server.listen((HttpRequest req) async {
        if (req.uri.path == '/oauth2callback') {
          final returnedState = req.uri.queryParameters['state'];
          final code = req.uri.queryParameters['code'];
          final error = req.uri.queryParameters['error'];

          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.html;
          req.response.write(
            error == null && code != null && returnedState == stateToken
                ? '<!doctype html><html><body style="font-family:sans-serif;text-align:center;padding:48px;"><h2>ShareCal Google 연동이 완료되었습니다!</h2><p>이 창을 닫고 ShareCal 앱으로 돌아가세요.</p></body></html>'
                : '<!doctype html><html><body style="font-family:sans-serif;text-align:center;padding:48px;"><h2>Google 연동이 취소되었습니다.</h2><p>ShareCal 앱으로 돌아가 다시 시도할 수 있습니다.</p></body></html>',
          );
          await req.response.close();

          if (!codeCompleter.isCompleted) {
            codeCompleter.complete(
              (error == null && returnedState == stateToken) ? code : null,
            );
          }
        } else {
          req.response.statusCode = 404;
          await req.response.close();
        }
      });

      final authCode = await codeCompleter.future.timeout(
        const Duration(minutes: 2),
        onTimeout: () => null,
      );

      if (authCode == null || authCode.isEmpty) {
        return const GoogleSignInOutcome(
          success: false,
          message: 'Google 로그인이 취소되었거나 시간이 초과되었습니다.',
        );
      }

      final tokens = await _exchangeCodeForTokens(
        code: authCode,
        redirectUri: redirectUri,
        codeVerifier: verifier,
      );
      if (tokens == null) {
        return const GoogleSignInOutcome(
          success: false,
          message: 'Google 인증 토큰 발급에 실패했습니다. 잠시 후 다시 시도해 주세요.',
        );
      }

      return GoogleSignInOutcome(
        success: true,
        tokens: tokens,
        message: tokens.email != null
            ? '${tokens.email} 계정이 연결되었습니다.'
            : 'Google 계정이 연결되었습니다.',
      );
    } catch (e) {
      return GoogleSignInOutcome(
        success: false,
        message: 'Google 인증 창을 열 수 없습니다. ($e)',
      );
    } finally {
      await server?.close(force: true);
    }
  }

  /// Android 전용 Google OAuth 2.0 PKCE 로그인 (`com.googleusercontent.apps.<id>:/oauth2redirect`)
  static Future<GoogleSignInOutcome> _signInAndroidCustomScheme() async {
    final scheme = reversedClientIdScheme(clientId);
    if (scheme == null) {
      return const GoogleSignInOutcome(
        success: false,
        message: 'Android Google OAuth Client ID 형식이 올바르지 않습니다.',
      );
    }
    final redirectUri = '$scheme:/oauth2redirect';
    final verifier = generateCodeVerifier();
    final challenge = computeS256Challenge(verifier);
    final stateToken = generateCodeVerifier().substring(0, 16);

    final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': clientId.trim(),
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': defaultScopes,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'access_type': 'offline',
      'prompt': 'consent select_account',
      'state': stateToken,
    });

    final returnedUrl = await NativePlatformBridge.launchOAuthAndWaitRedirect(
      authUrl: authUri.toString(),
      callbackScheme: scheme,
    ).timeout(const Duration(minutes: 2), onTimeout: () => null);

    if (returnedUrl == null || returnedUrl.isEmpty) {
      return const GoogleSignInOutcome(
        success: false,
        message: 'Google 로그인이 취소되었거나 시간이 초과되었습니다.',
      );
    }

    final parsed = Uri.tryParse(returnedUrl);
    final returnedState = parsed?.queryParameters['state'];
    final authCode = parsed?.queryParameters['code'];
    final error = parsed?.queryParameters['error'];

    if (error != null || authCode == null || authCode.isEmpty || returnedState != stateToken) {
      return const GoogleSignInOutcome(
        success: false,
        message: 'Google 로그인 승인에 실패했습니다. 테스트 사용자 등록 여부를 확인해 주세요.',
      );
    }

    final tokens = await _exchangeCodeForTokens(
      code: authCode,
      redirectUri: redirectUri,
      codeVerifier: verifier,
    );
    if (tokens == null) {
      return const GoogleSignInOutcome(
        success: false,
        message: 'Google 인증 토큰 발급에 실패했습니다. 잠시 후 다시 시도해 주세요.',
      );
    }

    return GoogleSignInOutcome(
      success: true,
      tokens: tokens,
      message: tokens.email != null
          ? '${tokens.email} 계정이 연결되었습니다.'
          : 'Google 계정이 연결되었습니다.',
    );
  }

  /// 만료된 Access Token을 Refresh Token으로 백그라운드 무음 갱신 (재로그인 불필요)
  static Future<GoogleOAuthTokens?> ensureValidTokens(GoogleOAuthTokens? current) async {
    if (current == null || current.accessToken.isEmpty) return null;
    if (!current.isExpired) return current;
    if (current.refreshToken == null || current.refreshToken!.isEmpty || !isConfigured) {
      return current;
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.postUrl(Uri.parse('https://oauth2.googleapis.com/token'));
      req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
      final bodyParams = <String, String>{
        'client_id': clientId.trim(),
        'refresh_token': current.refreshToken!,
        'grant_type': 'refresh_token',
        if (clientSecret.trim().isNotEmpty) 'client_secret': clientSecret.trim(),
      };
      req.write(Uri(queryParameters: bodyParams).query);
      final resp = await req.close();
      if (resp.statusCode != 200) return current;
      final data = jsonDecode(await resp.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final newAccess = data['access_token'] as String?;
      final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;
      if (newAccess == null || newAccess.isEmpty) return current;
      return GoogleOAuthTokens(
        accessToken: newAccess,
        refreshToken: current.refreshToken,
        expiresAtMs: DateTime.now().millisecondsSinceEpoch + expiresIn * 1000,
        email: current.email,
      );
    } catch (_) {
      return current;
    } finally {
      client.close();
    }
  }

  static Future<GoogleOAuthTokens?> _exchangeCodeForTokens({
    required String code,
    required String redirectUri,
    required String codeVerifier,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.postUrl(Uri.parse('https://oauth2.googleapis.com/token'));
      req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
      final bodyParams = <String, String>{
        'code': code,
        'client_id': clientId.trim(),
        'redirect_uri': redirectUri,
        'code_verifier': codeVerifier,
        'grant_type': 'authorization_code',
        if (clientSecret.trim().isNotEmpty) 'client_secret': clientSecret.trim(),
      };
      req.write(Uri(queryParameters: bodyParams).query);
      final resp = await req.close();
      if (resp.statusCode != 200) return null;

      final data = jsonDecode(await resp.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final accessToken = data['access_token'] as String?;
      final refreshToken = data['refresh_token'] as String?;
      final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;
      if (accessToken == null || accessToken.isEmpty) return null;

      final email = await _fetchUserEmail(client, accessToken);
      return GoogleOAuthTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAtMs: DateTime.now().millisecondsSinceEpoch + expiresIn * 1000,
        email: email,
      );
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  static Future<String?> _fetchUserEmail(HttpClient client, String accessToken) async {
    try {
      final req = await client.getUrl(Uri.parse('https://www.googleapis.com/oauth2/v2/userinfo'));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final resp = await req.close();
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(await resp.transform(utf8.decoder).join()) as Map<String, dynamic>;
      return data['email'] as String?;
    } catch (_) {
      return null;
    }
  }

  // RFC 6234 SHA-256 (PKCE S256 챌린지 산출용)
  static Uint8List _sha256(List<int> input) {
    const k = <int>[
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
      0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
      0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
      0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
      0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
      0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];

    int h0 = 0x6a09e667, h1 = 0xbb67ae85, h2 = 0x3c6ef372, h3 = 0xa54ff53a;
    int h4 = 0x510e527f, h5 = 0x9b05688c, h6 = 0x1f83d9ab, h7 = 0x5be0cd19;

    final bitLen = input.length * 8;
    final padded = <int>[...input, 0x80];
    while ((padded.length % 64) != 56) {
      padded.add(0);
    }
    for (int shift = 56; shift >= 0; shift -= 8) {
      padded.add((bitLen >> shift) & 0xff);
    }

    int rotr(int x, int n) => ((x & 0xffffffff) >> n) | ((x << (32 - n)) & 0xffffffff);

    final w = List<int>.filled(64, 0);
    for (int i = 0; i < padded.length; i += 64) {
      for (int t = 0; t < 16; t++) {
        w[t] = (padded[i + t * 4] << 24) |
            (padded[i + t * 4 + 1] << 16) |
            (padded[i + t * 4 + 2] << 8) |
            padded[i + t * 4 + 3];
      }
      for (int t = 16; t < 64; t++) {
        final s0 = rotr(w[t - 15], 7) ^ rotr(w[t - 15], 18) ^ ((w[t - 15] & 0xffffffff) >> 3);
        final s1 = rotr(w[t - 2], 17) ^ rotr(w[t - 2], 19) ^ ((w[t - 2] & 0xffffffff) >> 10);
        w[t] = (w[t - 16] + s0 + w[t - 7] + s1) & 0xffffffff;
      }

      int a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (int t = 0; t < 64; t++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (h + s1 + ch + k[t] + w[t]) & 0xffffffff;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;

        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }
      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    final out = Uint8List(32);
    final words = [h0, h1, h2, h3, h4, h5, h6, h7];
    for (int i = 0; i < 8; i++) {
      out[i * 4] = (words[i] >> 24) & 0xff;
      out[i * 4 + 1] = (words[i] >> 16) & 0xff;
      out[i * 4 + 2] = (words[i] >> 8) & 0xff;
      out[i * 4 + 3] = words[i] & 0xff;
    }
    return out;
  }
}
