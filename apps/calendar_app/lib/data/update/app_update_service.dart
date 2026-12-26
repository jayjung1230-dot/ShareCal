// GitHub Releases 공개 API 기반 무서버(0원) 자동 업데이트 확인 서비스.
// 정식 스토어 빌드(--dart-define=STORE_IAP_ENABLED=true)에서는 심사 규정 준수를 위해 자체 업데이트 확인을 자동 비활성화한다.

import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final String releaseNotes;
  final String downloadUrl;
  final String releasePageUrl;
  final bool checkedOnline;
  final String statusMessageKo;
  final String statusMessageEn;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.releasePageUrl,
    required this.checkedOnline,
    required this.statusMessageKo,
    required this.statusMessageEn,
  });
}

class AppUpdateService {
  AppUpdateService._();

  /// 현재 앱 버전 (pubspec.yaml version과 동기화 유지)
  static const String currentVersionName = '1.0.0';
  static const int currentBuildNumber = 55;
  static String get currentVersionDisplay => 'v$currentVersionName ($currentBuildNumber)';

  /// GitHub Releases 저장소 (필요 시 --dart-define=UPDATE_REPO=owner/repo 로 재정의)
  static const String githubRepo = String.fromEnvironment(
    'UPDATE_REPO',
    defaultValue: 'jayjung1230-dot/ShareCal',
  );

  /// 스토어 심사 빌드(App Store / Google Play) 여부 — true일 때 자체 APK/바이너리 업데이트 비활성화
  static const bool isStoreBuild = bool.fromEnvironment(
    'STORE_IAP_ENABLED',
    defaultValue: false,
  );

  static bool get isSelfUpdateEnabled => !isStoreBuild && !kIsWeb;

  /// 시맨틱 버전(+빌드번호) 비교: latest가 current보다 높으면 true
  /// 예: 'v1.0.1' > '1.0.0', '1.0.0+55' > '1.0.0+54', '1.10.0' > '1.2.0'
  static bool isNewerVersion(
    String latestRaw,
    String currentRaw, {
    int? currentBuild,
  }) {
    final latest = _parseVersion(latestRaw);
    final current = _parseVersion(currentRaw, fallbackBuild: currentBuild);
    if (latest == null || current == null) return false;

    for (int i = 0; i < 3; i++) {
      if (latest.parts[i] != current.parts[i]) {
        return latest.parts[i] > current.parts[i];
      }
    }
    if (latest.build != null && current.build != null) {
      return latest.build! > current.build!;
    }
    return false;
  }

  static ({List<int> parts, int? build})? _parseVersion(
    String raw, {
    int? fallbackBuild,
  }) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    if (cleaned.isEmpty) return null;

    int? build = fallbackBuild;
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx != -1) {
      build = int.tryParse(cleaned.substring(plusIdx + 1).split('-').first.trim()) ?? build;
      cleaned = cleaned.substring(0, plusIdx);
    }
    // 프리릴리즈 접미사(-beta 등) 제거 후 숫자 파트 파싱
    cleaned = cleaned.split('-').first.trim();
    final segs = cleaned.split('.');
    if (segs.isEmpty) return null;

    final nums = <int>[0, 0, 0];
    for (int i = 0; i < segs.length && i < 3; i++) {
      final parsed = int.tryParse(segs[i].trim());
      if (parsed == null) return null;
      nums[i] = parsed;
    }
    return (parts: nums, build: build);
  }

  /// 현재 OS 플랫폼에 가장 적합한 GitHub Release 첨부 파일 URL 선택 (없으면 릴리스 페이지 반환)
  static String selectPlatformAssetUrl({
    required List<dynamic> assets,
    required TargetPlatform platform,
    required String fallbackHtmlUrl,
  }) {
    final parsed = <({String name, String url})>[];
    for (final raw in assets.whereType<Map<dynamic, dynamic>>()) {
      final name = (raw['name']?.toString() ?? '').toLowerCase();
      final url = raw['browser_download_url']?.toString() ?? '';
      if (name.isNotEmpty && url.isNotEmpty) {
        parsed.add((name: name, url: url));
      }
    }
    if (parsed.isEmpty) return fallbackHtmlUrl;

    String? findFirst(bool Function(String name) test) {
      for (final item in parsed) {
        if (test(item.name)) return item.url;
      }
      return null;
    }

    switch (platform) {
      case TargetPlatform.android:
        return findFirst((n) => n.endsWith('.apk') && n.contains('arm64')) ??
            findFirst((n) => n.endsWith('.apk')) ??
            fallbackHtmlUrl;
      case TargetPlatform.macOS:
        return findFirst((n) => n.endsWith('.dmg')) ??
            findFirst((n) => n.endsWith('.zip') && n.contains('mac')) ??
            fallbackHtmlUrl;
      case TargetPlatform.windows:
        return findFirst((n) => n.endsWith('.exe') || n.endsWith('.msix')) ??
            findFirst((n) => n.endsWith('.zip') && n.contains('win')) ??
            fallbackHtmlUrl;
      default:
        return fallbackHtmlUrl;
    }
  }

  /// GitHub Releases 최신 버전 조회 (무서버 · 인증키 불필요 · 오프라인/미발행 시 안전 폴백)
  static Future<AppUpdateInfo> checkForUpdate({
    TargetPlatform? platformOverride,
  }) async {
    final releasesPage = 'https://github.com/$githubRepo/releases';
    if (!isSelfUpdateEnabled) {
      return AppUpdateInfo(
        currentVersion: currentVersionName,
        latestVersion: currentVersionName,
        hasUpdate: false,
        releaseNotes: '',
        downloadUrl: releasesPage,
        releasePageUrl: releasesPage,
        checkedOnline: false,
        statusMessageKo: '스토어 앱에서 자동 업데이트가 관리됩니다.',
        statusMessageEn: 'Updates are managed by the App Store / Google Play.',
      );
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.https('api.github.com', '/repos/$githubRepo/releases/latest');
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, 'ShareCal/$currentVersionName');
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      final resp = await req.close().timeout(const Duration(seconds: 8));

      if (resp.statusCode == 404) {
        await resp.drain<void>();
        return AppUpdateInfo(
          currentVersion: currentVersionName,
          latestVersion: currentVersionName,
          hasUpdate: false,
          releaseNotes: '',
          downloadUrl: releasesPage,
          releasePageUrl: releasesPage,
          checkedOnline: true,
          statusMessageKo: '현재 최신 버전(v$currentVersionName)을 사용 중입니다.',
          statusMessageEn: 'You are on the latest version (v$currentVersionName).',
        );
      }

      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return AppUpdateInfo(
          currentVersion: currentVersionName,
          latestVersion: currentVersionName,
          hasUpdate: false,
          releaseNotes: '',
          downloadUrl: releasesPage,
          releasePageUrl: releasesPage,
          checkedOnline: false,
          statusMessageKo: '업데이트 서버를 확인하지 못했습니다. 잠시 후 다시 시도해 주세요.',
          statusMessageEn: 'Could not reach update server. Please try again later.',
        );
      }

      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final tagName = (json['tag_name']?.toString() ?? '').trim();
      final htmlUrl = (json['html_url']?.toString() ?? releasesPage).trim();
      final notes = (json['body']?.toString() ?? '').trim();
      final assets = (json['assets'] as List?) ?? const [];

      final hasNewer = tagName.isNotEmpty &&
          isNewerVersion(
            tagName,
            currentVersionName,
            currentBuild: currentBuildNumber,
          );
      final targetPlatform = platformOverride ?? defaultTargetPlatform;
      final downloadUrl = selectPlatformAssetUrl(
        assets: assets,
        platform: targetPlatform,
        fallbackHtmlUrl: htmlUrl,
      );

      return AppUpdateInfo(
        currentVersion: currentVersionName,
        latestVersion: tagName.isEmpty ? currentVersionName : tagName,
        hasUpdate: hasNewer,
        releaseNotes: notes,
        downloadUrl: downloadUrl,
        releasePageUrl: htmlUrl,
        checkedOnline: true,
        statusMessageKo: hasNewer
            ? '새 버전($tagName)이 출시되었습니다.'
            : '현재 최신 버전(v$currentVersionName)을 사용 중입니다.',
        statusMessageEn: hasNewer
            ? 'A new version ($tagName) is available.'
            : 'You are on the latest version (v$currentVersionName).',
      );
    } catch (_) {
      return AppUpdateInfo(
        currentVersion: currentVersionName,
        latestVersion: currentVersionName,
        hasUpdate: false,
        releaseNotes: '',
        downloadUrl: releasesPage,
        releasePageUrl: releasesPage,
        checkedOnline: false,
        statusMessageKo: '오프라인 상태이거나 업데이트 확인에 실패했습니다.',
        statusMessageEn: 'Offline or failed to check for updates.',
      );
    } finally {
      client.close();
    }
  }
}
