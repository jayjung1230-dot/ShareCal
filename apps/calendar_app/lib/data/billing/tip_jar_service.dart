// GitHub Sponsors 기반 자발적 개발자 응원하기(Tip Jar) 서비스.
// 미화 기준 $1 / $2 / $3 / 원하는 만큼 자유 응원 4가지 옵션을 제공한다.

class TipJarTier {
  final String productId;
  final String titleKo;
  final String titleEn;
  final String subtitleKo;
  final String subtitleEn;
  final int? amountUsd;
  final String priceLabelKo;
  final String priceLabelEn;

  const TipJarTier({
    required this.productId,
    required this.titleKo,
    required this.titleEn,
    required this.subtitleKo,
    required this.subtitleEn,
    required this.amountUsd,
    required this.priceLabelKo,
    required this.priceLabelEn,
  });
}

class TipJarPurchaseResult {
  final bool completed;
  final String? externalLaunchUrl;
  final String messageKo;
  final String messageEn;

  const TipJarPurchaseResult({
    required this.completed,
    this.externalLaunchUrl,
    required this.messageKo,
    required this.messageEn,
  });
}

class TipJarService {
  TipJarService._();

  static const List<TipJarTier> tiers = [
    TipJarTier(
      productId: 'sharecal_tip_1usd',
      titleKo: '가벼운 응원',
      titleEn: 'Quick Cheer',
      subtitleKo: '앱 유지와 작은 버그 수정에 큰 힘이 됩니다',
      subtitleEn: 'Helps keep ShareCal maintained and bug-free',
      amountUsd: 1,
      priceLabelKo: '\$1',
      priceLabelEn: '\$1',
    ),
    TipJarTier(
      productId: 'sharecal_tip_2usd',
      titleKo: '커피 한 잔 응원',
      titleEn: 'Buy a Coffee',
      subtitleKo: '꾸준한 기능 개선과 달력 품질 향상에 쓰입니다',
      subtitleEn: 'Supports ongoing improvements and polish',
      amountUsd: 2,
      priceLabelKo: '\$2',
      priceLabelEn: '\$2',
    ),
    TipJarTier(
      productId: 'sharecal_tip_3usd',
      titleKo: '든든한 개발 응원',
      titleEn: 'Generous Support',
      subtitleKo: 'ShareCal을 계속 100% 무료·무광고로 지키는 데 쓰입니다',
      subtitleEn: 'Helps keep ShareCal 100% free and ad-free',
      amountUsd: 3,
      priceLabelKo: '\$3',
      priceLabelEn: '\$3',
    ),
    TipJarTier(
      productId: 'sharecal_tip_custom',
      titleKo: '원하는 만큼 응원',
      titleEn: 'Custom Amount',
      subtitleKo: 'GitHub Sponsors에서 원하는 금액을 자유롭게 선택할 수 있어요',
      subtitleEn: 'Choose any one-time amount on GitHub Sponsors',
      amountUsd: null,
      priceLabelKo: '직접 선택',
      priceLabelEn: 'Custom',
    ),
  ];

  /// 개발자 후원 페이지 URL (기본값: GitHub Sponsors · 필요 시 --dart-define=TIP_JAR_URL=https://... 로 변경 가능)
  static const String directTipJarUrl = String.fromEnvironment(
    'TIP_JAR_URL',
    defaultValue: 'https://github.com/sponsors/jayjung1230-dot',
  );

  static bool get hasDirectTipUrl =>
      directTipJarUrl.trim().startsWith('https://') ||
      directTipJarUrl.trim().startsWith('http://');

  /// 티어별 GitHub Sponsors URL 생성 (일회성 팁 frequency=one-time 파라미터 포함)
  static String? buildLaunchUrlForTier(TipJarTier tier, {String? baseUrlOverride}) {
    final base = (baseUrlOverride ?? directTipJarUrl).trim();
    if (base.isEmpty) return null;
    if (!base.startsWith('https://') && !base.startsWith('http://')) return null;

    final uri = Uri.tryParse(base);
    if (uri != null && uri.host.toLowerCase() == 'github.com' && uri.path.startsWith('/sponsors/')) {
      final params = Map<String, String>.from(uri.queryParameters);
      params['frequency'] = 'one-time';
      if (tier.amountUsd != null) {
        params['amount'] = '${tier.amountUsd}';
      }
      return uri.replace(queryParameters: params).toString();
    }
    return base;
  }

  /// 자발적 개발자 응원 요청
  static Future<TipJarPurchaseResult> requestTipPurchase(TipJarTier tier) async {
    final launchUrl = buildLaunchUrlForTier(tier);
    if (launchUrl != null) {
      return TipJarPurchaseResult(
        completed: true,
        externalLaunchUrl: launchUrl,
        messageKo: '따뜻한 응원 감사합니다! GitHub Sponsors 페이지를 브라우저에서 엽니다.',
        messageEn: 'Thank you for your support! Opening GitHub Sponsors in your browser.',
      );
    }

    return TipJarPurchaseResult(
      completed: false,
      messageKo: '따뜻한 마음 감사합니다! 후원 링크가 곧 연결될 예정입니다.',
      messageEn: 'Thank you for your kind support! Tip link will be connected soon.',
    );
  }
}
