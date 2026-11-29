import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

/// 각 플랫폼의 공식 브랜드 가이드라인에 맞춘 정밀 벡터 로고 위젯 모음
class BrandLogo extends StatelessWidget {
  final String brand;
  final double size;

  const BrandLogo({super.key, required this.brand, this.size = 22});

  @override
  Widget build(BuildContext context) {
    switch (brand) {
      case 'kakao':
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: _KakaoTalkBubblePainter()),
        );
      case 'instagram':
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: _InstagramCameraPainter()),
        );
      case 'facebook':
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: _FacebookLogoPainter()),
        );
      case 'threads':
        return _RoundedBrandBox(
          size: size,
          bg: const Color(0xFF000000),
          child: Text(
            '@',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: size * 0.68,
              height: 1.0,
            ),
          ),
        );
      case 'x':
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: _XLogoPainter()),
        );
      case 'line':
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: _LineBubblePainter()),
        );
      case 'google':
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: _GoogleGPainter()),
        );
      case 'apple_maps':
        // Apple 상표 가이드라인 준수:  단독 로고 대신 Apple Maps 스타일 나침반 아이콘 사용
        return _RoundedBrandBox(
          size: size,
          bg: const Color(0xFF1D4ED8),
          child: Icon(Icons.explore_rounded, color: Colors.white, size: size * 0.68),
        );
      case 'kakaomap':
        return _RoundedBrandBox(
          size: size,
          bg: AppColors.kakaoYellow,
          child: Icon(Icons.location_on_rounded, color: const Color(0xFF2563EB), size: size * 0.72),
        );
      case 'naver':
        return _RoundedBrandBox(
          size: size,
          bg: AppColors.naverGreen,
          child: Text(
            'N',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: size * 0.62,
              height: 1.0,
            ),
          ),
        );
      default:
        return Icon(Icons.share_rounded, size: size);
    }
  }
}

class _RoundedBrandBox extends StatelessWidget {
  final double size;
  final Color bg;
  final Widget child;
  const _RoundedBrandBox({required this.size, required this.bg, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.25),
      ),
      child: child,
    );
  }
}

/// 카카오톡 공식 말풍선 심볼 (#3C1E1E 말풍선 + 좌하단 꼬리)
class _KakaoTalkBubblePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = AppColors.kakaoBrown
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // 상단 타원형 말풍선
    final ovalRect = Rect.fromLTWH(w * 0.04, h * 0.08, w * 0.92, h * 0.72);
    canvas.drawOval(ovalRect, paint);

    // 좌하단 뾰족한 말풍선 꼬리
    final tail = Path()
      ..moveTo(w * 0.24, h * 0.68)
      ..lineTo(w * 0.16, h * 0.95)
      ..lineTo(w * 0.44, h * 0.76)
      ..close();
    canvas.drawPath(tail, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Instagram 공식 그라데이션 카메라 심볼
class _InstagramCameraPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bgRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      Radius.circular(w * 0.26),
    );
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: [
          Color(0xFFFEDA75),
          Color(0xFFFA7E1E),
          Color(0xFFD62976),
          Color(0xFF962FBF),
          Color(0xFF4F5BD5),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRRect(bgRect, bgPaint);

    final stroke = w * 0.085;
    final whiteStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..isAntiAlias = true;

    // 내부 둥근 카메라 프레임
    final inner = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.18, h * 0.18, w * 0.64, h * 0.64),
      Radius.circular(w * 0.18),
    );
    canvas.drawRRect(inner, whiteStroke);

    // 중앙 원형 렌즈
    canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.16, whiteStroke);

    // 우상단 플래시 점
    canvas.drawCircle(
      Offset(w * 0.69, h * 0.31),
      w * 0.048,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Facebook 공식 원형 #1877F2 + 화이트 f 심볼
class _FacebookLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = w * 0.5;
    canvas.drawCircle(
      Offset(r, h * 0.5),
      r,
      Paint()
        ..color = const Color(0xFF1877F2)
        ..isAntiAlias = true,
    );

    final fPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final path = Path()
      ..moveTo(w * 0.58, h * 0.99)
      ..lineTo(w * 0.58, h * 0.62)
      ..lineTo(w * 0.70, h * 0.62)
      ..lineTo(w * 0.73, h * 0.48)
      ..lineTo(w * 0.58, h * 0.48)
      ..lineTo(w * 0.58, h * 0.39)
      ..quadraticBezierTo(w * 0.58, h * 0.32, w * 0.66, h * 0.32)
      ..lineTo(w * 0.73, h * 0.32)
      ..lineTo(w * 0.73, h * 0.20)
      ..quadraticBezierTo(w * 0.68, h * 0.19, w * 0.61, h * 0.19)
      ..quadraticBezierTo(w * 0.45, h * 0.19, w * 0.45, h * 0.36)
      ..lineTo(w * 0.45, h * 0.48)
      ..lineTo(w * 0.34, h * 0.48)
      ..lineTo(w * 0.34, h * 0.62)
      ..lineTo(w * 0.45, h * 0.62)
      ..lineTo(w * 0.45, h * 0.99)
      ..close();
    canvas.drawPath(path, fPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// X 공식 기하학 이중 대각선 로고 (#000000 배경 + 화이트 X)
class _XLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h), Radius.circular(w * 0.24)),
      Paint()..color = Colors.black,
    );

    final whiteFill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final whiteStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.08
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = true;

    // 우상단 -> 좌하단 슬림 대각선
    canvas.drawLine(Offset(w * 0.76, h * 0.20), Offset(w * 0.22, h * 0.80), whiteStroke);

    // 좌상단 -> 우하단 공식 중공(더블 스트로크) 대각선
    final diag = Path()
      ..moveTo(w * 0.20, h * 0.20)
      ..lineTo(w * 0.36, h * 0.20)
      ..lineTo(w * 0.80, h * 0.80)
      ..lineTo(w * 0.64, h * 0.80)
      ..close();
    canvas.drawPath(diag, whiteFill);

    final innerCut = Path()
      ..moveTo(w * 0.27, h * 0.24)
      ..lineTo(w * 0.33, h * 0.24)
      ..lineTo(w * 0.73, h * 0.76)
      ..lineTo(w * 0.67, h * 0.76)
      ..close();
    canvas.drawPath(innerCut, Paint()..color = Colors.black);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// LINE 공식 #06C755 배경 + 화이트 말풍선 심볼
class _LineBubblePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h), Radius.circular(w * 0.25)),
      Paint()..color = const Color(0xFF06C755),
    );

    final white = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    canvas.drawOval(Rect.fromLTWH(w * 0.14, h * 0.18, w * 0.72, h * 0.56), white);
    final tail = Path()
      ..moveTo(w * 0.44, h * 0.68)
      ..lineTo(w * 0.46, h * 0.88)
      ..lineTo(w * 0.66, h * 0.68)
      ..close();
    canvas.drawPath(tail, white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.2;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -math.pi * 0.78, math.pi * 0.55, false, paint);
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, math.pi * 0.78, math.pi * 0.44, false, paint);
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, math.pi * 0.16, math.pi * 0.62, false, paint);
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -math.pi * 0.02, math.pi * 0.28, false, paint);

    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(
      Offset(size.width * 0.52, size.height * 0.5),
      Offset(size.width * 0.92, size.height * 0.5),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
