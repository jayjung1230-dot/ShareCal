import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand_logos.dart';

enum MapProviderKind { google, apple, kakao, naver }

class MapLauncherService {
  static bool get _isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get _isMacOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  static Uri _appUri(MapProviderKind kind, String encodedQuery) {
    switch (kind) {
      case MapProviderKind.google:
        return Uri.parse('comgooglemaps://?q=$encodedQuery');
      case MapProviderKind.apple:
        return Uri.parse('maps://?q=$encodedQuery');
      case MapProviderKind.kakao:
        return Uri.parse('kakaomap://search?q=$encodedQuery');
      case MapProviderKind.naver:
        return Uri.parse('nmap://search?query=$encodedQuery&appname=com.smartcal');
    }
  }

  static Uri _webUri(MapProviderKind kind, String encodedQuery) {
    switch (kind) {
      case MapProviderKind.google:
        return Uri.parse('https://www.google.com/maps/search/?api=1&query=$encodedQuery');
      case MapProviderKind.apple:
        return Uri.parse('https://maps.apple.com/?q=$encodedQuery');
      case MapProviderKind.kakao:
        return Uri.parse('https://map.kakao.com/link/search/$encodedQuery');
      case MapProviderKind.naver:
        return Uri.parse('https://map.naver.com/p/search/$encodedQuery');
    }
  }

  static Uri? _storeUri(MapProviderKind kind) {
    if (_isIOS) {
      switch (kind) {
        case MapProviderKind.google:
          return Uri.parse('https://apps.apple.com/app/id585027354');
        case MapProviderKind.apple:
          return Uri.parse('https://apps.apple.com/app/id915056765');
        case MapProviderKind.kakao:
          return Uri.parse('https://apps.apple.com/app/id304608425');
        case MapProviderKind.naver:
          return Uri.parse('https://apps.apple.com/app/id311867728');
      }
    }
    if (_isAndroid) {
      switch (kind) {
        case MapProviderKind.google:
          return Uri.parse('https://play.google.com/store/apps/details?id=com.google.android.apps.maps');
        case MapProviderKind.apple:
          return null; // Android Play Store에는 공식 Apple 지도 앱 없음
        case MapProviderKind.kakao:
          return Uri.parse('https://play.google.com/store/apps/details?id=net.daum.android.map');
        case MapProviderKind.naver:
          return Uri.parse('https://play.google.com/store/apps/details?id=com.nhn.android.nmap');
      }
    }
    return null;
  }

  static Future<bool> isInstalled(MapProviderKind kind) async {
    if (_isIOS || _isAndroid) {
      if (_isAndroid && kind == MapProviderKind.apple) return false;
      try {
        return await canLaunchUrl(_appUri(kind, 'Seoul'));
      } catch (_) {
        return false;
      }
    }
    if (_isMacOS && kind == MapProviderKind.apple) return true;
    return false;
  }

  /// 설치되어 있으면 지도 앱 실행, 모바일 미설치 시 App Store / Play 스토어 다운로드 페이지 안내
  static Future<String> launchMap(MapProviderKind kind, String address) async {
    final q = Uri.encodeComponent(address);
    final appUri = _appUri(kind, q);

    if (_isIOS || _isAndroid) {
      final installed = await isInstalled(kind);
      if (installed) {
        await launchUrl(appUri, mode: LaunchMode.externalApplication);
        return '지도 앱을 실행했습니다.';
      }
      final storeUri = _storeUri(kind);
      if (storeUri != null) {
        await launchUrl(storeUri, mode: LaunchMode.externalApplication);
        return '선택한 지도 앱이 설치되어 있지 않아 스토어 다운로드 페이지로 안내했습니다.';
      }
      // Android에서 Apple 지도 선택 시 공식 웹 지도로 안내
      await launchUrl(_webUri(kind, q), mode: LaunchMode.externalApplication);
      return 'Android용 Apple 지도 앱이 없어 Apple 지도 웹으로 연결했습니다.';
    }

    // macOS / Windows 데스크탑
    if (_isMacOS && kind == MapProviderKind.apple) {
      await launchUrl(appUri, mode: LaunchMode.externalApplication);
      return 'Mac Apple 지도를 실행했습니다.';
    }
    await launchUrl(_webUri(kind, q), mode: LaunchMode.externalApplication);
    return '데스크탑 브라우저에서 지도를 열었습니다.';
  }
}

/// 주소 클릭 시 이동 여부를 확인하고 4대 지도(구글·애플·카카오·네이버) 중 선택하는 팝업
Future<void> showFourMapsSelectorDialog(BuildContext context, String address) async {
  final installedMap = <MapProviderKind, bool>{};
  for (final kind in MapProviderKind.values) {
    installedMap[kind] = await MapLauncherService.isInstalled(kind);
  }
  if (!context.mounted) return;

  final l10n = AppL10n.of(context);
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        contentPadding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.location_on_rounded, color: AppColors.primary, size: 28),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.t('지도 앱으로 이동하시겠습니까?', 'Open location in Maps?'),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                address,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                l10n.t(
                  '미설치 앱 선택 시 App Store / Play 스토어 다운로드로 안내합니다.',
                  'If uninstalled, redirects to the App Store / Google Play page.',
                ),
                style: TextStyle(fontSize: 12, color: Theme.of(ctx).textTheme.bodySmall?.color),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              GridView.count(
                shrinkWrap: true,
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.55,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _MapCardButton(
                    title: 'Google 지도',
                    brandKey: 'google',
                    installed: installedMap[MapProviderKind.google] ?? false,
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      final msg = await MapLauncherService.launchMap(MapProviderKind.google, address);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                      }
                    },
                  ),
                  _MapCardButton(
                    title: 'Apple 지도',
                    brandKey: 'apple_maps',
                    installed: installedMap[MapProviderKind.apple] ?? false,
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      final msg = await MapLauncherService.launchMap(MapProviderKind.apple, address);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                      }
                    },
                  ),
                  _MapCardButton(
                    title: '카카오맵',
                    brandKey: 'kakaomap',
                    installed: installedMap[MapProviderKind.kakao] ?? false,
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      final msg = await MapLauncherService.launchMap(MapProviderKind.kakao, address);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                      }
                    },
                  ),
                  _MapCardButton(
                    title: '네이버 지도',
                    brandKey: 'naver',
                    installed: installedMap[MapProviderKind.naver] ?? false,
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      final msg = await MapLauncherService.launchMap(MapProviderKind.naver, address);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: address));
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('주소 텍스트가 복사되었습니다.')),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('주소 복사'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('취소 (머무르기)'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _MapCardButton extends StatelessWidget {
  final String title;
  final String brandKey;
  final bool installed;
  final VoidCallback onTap;

  const _MapCardButton({
    required this.title,
    required this.brandKey,
    required this.installed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktop = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.windows);
    final statusLabel = isDesktop
        ? (title == 'Apple 지도' && defaultTargetPlatform == TargetPlatform.macOS
            ? 'Mac 지도 앱 열기'
            : '웹 지도 열기')
        : (installed ? '설치됨 · 바로 열기' : '미설치 · 스토어 안내');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                BrandLogo(brand: brandKey, size: 28),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            Text(
              statusLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: installed ? AppColors.emerald : Theme.of(context).textTheme.bodySmall?.color,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
