# ShareCal — 공유하는 우리들의 달력

> **100% 무료 · 무광고 · 무서버(Zero-Server) 유니버설 캘린더 & 라이프 플래너**  
> macOS · Android (스마트폰 · 태블릿 · 폴더블) · iOS / iPadOS · Windows 지원

ShareCal은 개발자 중앙 서버에 사용자의 일정이나 할 일을 저장하지 않고, **내 기기와 개인 Google 클라우드(Google 캘린더 · Drive `appDataFolder` · Google Tasks)**만으로 안전하게 동기화하는 프라이버시 우선 캘린더 앱입니다.  
눈이 편안한 **Warm Sage & Terracotta Editorial** 디자인 언어로 달력·날씨·근무표·음력 기념일·가족 시간표·프로젝트 트래커·방문 카운터·쇼핑 리스트를 한 곳에 담았습니다.

[![GitHub Sponsors](https://img.shields.io/badge/Sponsor-GitHub%20Sponsors-2F6F55?style=flat-square&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/jayjung1230-dot)
[![Releases](https://img.shields.io/github/v/release/jayjung1230-dot/ShareCal?style=flat-square&color=D4653F)](https://github.com/jayjung1230-dot/ShareCal/releases)
[![Feedback](https://img.shields.io/badge/Feedback-GitHub%20Issues-3B6B8C?style=flat-square&logo=github)](https://github.com/jayjung1230-dot/ShareCal/issues/new)

---

## 대표 화면 미리보기 (Feature Showcase)

### 1. 웜 세이지 & 테라코타 유니버설 달력
며칠간 이어지는 연속 일정 연결선, 필수 일정(Must-Keep) 강조, 음력 표기, 일간·주간·월간·연간 고정 앵커 툴바, 우측 상세 패널까지 데스크탑·태블릿·모바일 해상도에 맞춰 유동적으로 동작합니다.

![ShareCal Warm Sage Calendar](docs/screenshots/01_calendar_warm_sage.jpg)

---

### 2. 달력 날씨 통합 (MET Norway · 기본 OFF 선택형)
월간 달력 칸의 은은한 날씨 배경 워시 & 기온·강수 배지, 주간 달력 우측 요약, 일간 상세 날씨까지 표시 항목을 직접 선택할 수 있습니다. (현재 위치 자동 감지 및 17개 도시 직접 선택 지원)

| 월간 달력 날씨 배경 | 주간 달력 & 태블릿 날씨 |
| :---: | :---: |
| ![Monthly Calendar Weather](docs/screenshots/02_calendar_weather_month.jpg) | ![Weekly Tablet Weather](docs/screenshots/03_calendar_weather_week_tablet.jpg) |

---

### 3. 교대·유연 근무표 & 수당 계산
근무 도장(주간/오후/야간/휴무) 원탭 입력, 휴게·식사 공제, 근로기준법 제56조 기준 연장·야간·휴일 수당 자동 계산 및 월별 근무표 이미지 카드 공유를 지원합니다.

![Shift Schedule and Pay Summary](docs/screenshots/04_shift_schedule_and_pay.jpg)

---

## 핵심 기능 요약

- **100% 무료 · 무광고 · 3단계 첫 실행 맞춤 설정**: `직장인·개인`, `교대·유연 근무`, `학생·학부모`, `가족·기념일`, **`전체 기능 켜기`** 프리셋으로 필요한 탭만 깔끔하게 시작
- **무서버 멀티 디바이스 동기화 (LWW)**: 개발자 서버 없이 내 Google Drive 비공개 앱 폴더(`appDataFolder`) · Google 캘린더 · Google Tasks와 자동 병합, 컴퓨터/기기 달력(EventKit / CalendarContract) 중복 자동 정리
- **보안 저장소**: OAuth 토큰 및 선택 무료 API 키(NEIS / Gemini)는 macOS Keychain / Android Keystore(AES-256-GCM)에만 암호화 저장
- **풍부한 생활 도구**:
  - 음력·양력 **기념일 전용 탭**(N주년 · D-Day · 경조사 장부 · 공유 카드)
  - 다자녀 **가족 시간표** (NEIS 초·중·고 무료 공공 API 연동)
  - **프로젝트 트래커** (포모도로 집중 타이머 · 역산 플래너 · 성취 카드)
  - **자유 메모 보드 · 쇼핑 리스트 · 1탭 방문 카운터** (주/월/연 통계 & 공유)
  - **오프라인 AI 문장 일정 추출** (카톡·문자 붙여넣기 자동 등록)
- **GitHub Releases 자동 업데이트 확인 & 피드백 보내기**: 앱 내 `[더보기]`에서 새 버전 확인 및 기능 제안·버그 제보 지원

---

## 다운로드 및 설치

1. [GitHub Releases](https://github.com/jayjung1230-dot/ShareCal/releases) 페이지에서 사용 중인 기기의 최신 설치 파일을 내려받습니다.
   - **Android**: `ShareCal-Full-Android-arm64.apk` (최신 폰·태블릿 권장) 또는 `universal.apk`
   - **macOS**: `ShareCal.app` / `.dmg`
2. 새 버전이 나오면 앱 내 **`더보기 → 앱 버전 및 업데이트 확인`**에서 바로 내려받아 덮어쓰기 업데이트할 수 있습니다 (기존 일정·설정 유지).

---

## 개발자 빌드 방법

```bash
cd apps/calendar_app
flutter pub get
flutter analyze
flutter test

# Android 릴리스 APK 빌드
flutter build apk --release --split-per-abi

# macOS 릴리스 앱 빌드
flutter build macos --release
```

> Google OAuth Client ID 등 개인 환경 변수는 소스 코드에 포함하지 않고 빌드 시 `--dart-define`으로 주입합니다.

---

## 주요 문서 & 후원

- [디자인 룰 & 구조별 기능 정의서 (DESIGN_AND_FEATURE_SPEC.md)](./DESIGN_AND_FEATURE_SPEC.md)
- [제품 요구사항 정의서 (PRD.md)](./PRD.md) · [기술 아키텍처 (ARCHITECTURE.md)](./ARCHITECTURE.md)
- [개인정보처리방침 (docs/privacy-policy.html)](./docs/privacy-policy.html) · [고객 지원 (docs/support.html)](./docs/support.html)
- **개발자 응원하기 (선택)**: ShareCal의 모든 기능은 100% 무료·무광고입니다. 앱이 도움이 되셨다면 [GitHub Sponsors](https://github.com/sponsors/jayjung1230-dot)에서 커피 한 잔(\$1 / \$2 / \$3 / 자유 금액)으로 응원해 주세요!
