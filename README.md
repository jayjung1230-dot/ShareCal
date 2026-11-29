# ShareCal — 공유하는 우리들의 달력

ShareCal은 스마트폰, 태블릿, 폴더블, PC 어디서나 똑같이 쓰는 무서버 스마트 캘린더·할 일 앱입니다. 개발자 서버에 일정을 저장하지 않고 내 기기와 개인 Google 클라우드로 안전하게 동기화합니다. 며칠간 일정 연결선, 필수 일정 강조·10종 스티커, AI 메시지 자동 등록, 롱프레스 드래그·복사 붙여넣기, 스마트 카드 공유와 4대 지도 연동까지 한 번에 경험해 보세요.

## 주요 문서
- [디자인 룰 & 구조별 기능 정의서 (DESIGN_AND_FEATURE_SPEC.md)](./DESIGN_AND_FEATURE_SPEC.md)
- [제품 요구사항 정의서 (PRD.md)](./PRD.md)
- [기술 아키텍처 (ARCHITECTURE.md)](./ARCHITECTURE.md)
- [개인정보처리방침 (docs/privacy-policy.html)](./docs/privacy-policy.html) · [고객 지원 (docs/support.html)](./docs/support.html)

---

## 안드로이드 스마트폰 · 태블릿 테스트 배포판 빌드 방법 (무광고 · 전체 기능 활성화)

```bash
cd apps/calendar_app
flutter pub get
flutter test

# 1) 모든 안드로이드 기기 호환 통합 APK (폰 · 태블릿 · 폴더블)
flutter build apk --release --dart-define=TEST_UNLOCKED=true

# 2) 최신 안드로이드 폰/태블릿용 경량 arm64 APK
flutter build apk --release --split-per-abi --dart-define=TEST_UNLOCKED=true
```

## 테스터 설치 안내 (안드로이드 폰 · 태블릿)
1. GitHub **Releases** 페이지([v1.0.0-test](https://github.com/jayjung1230-dot/ShareCal/releases/tag/v1.0.0-test))에서 `ShareCal-v1.0.0-android-test-adfree-arm64.apk` (대부분의 최신 폰/태블릿) 또는 `ShareCal-v1.0.0-android-test-adfree-universal.apk` (모든 기기 호환)을 다운로드합니다.
2. 안드로이드 기기에서 APK 파일을 탭하고, 안내가 나오면 **`이 출처 허용(알 수 없는 앱 설치)`**을 켠 뒤 설치합니다.
3. 테스트 빌드에서는 **광고 배너가 제거**되어 있으며, **3년 구글 캘린더 전체 동기화·AI 추출·필수 일정·10종 스티커·스와이프 삭제·SNS 전용 공유 + 구글 캘린더 추가 링크·태블릿/폴더블 능동 레이아웃·다국어(한/영)** 등 모든 기능이 활성화되어 있습니다.
