# ShareCal — 디자인 룰 & 구조별 기능 정의서 (Design Rules & Feature Spec)

> **문서 버전**: v4.0 (2026-12-25 기준: **100% 무료·무광고 전환 + 3단계 첫 실행 설정 마법사 + 스토어 준수 개발자 응원하기(Tip Jar)** — `isPro` 잠금 & 모바일 `AD` 배너 전면 제거 · '전체 기능 켜기' 5종 프리셋 · Google 원탭 연동 · 날씨/방문/쇼핑/음력 & 선택 무료 API 키(NEIS/Gemini) OS 보안 저장 · 소모성 IAP 3종 Tip Jar · 76개 파일 42개 테스트 0-위반)  
> **대상 앱**: **ShareCal** (`공유하는 우리들의 달력 ShareCal`, Flutter Universal App)  
> **지원 플랫폼**: iPhone / iPad (iOS 16+), Android 스마트폰 / 태블릿 / 폴더블 (API 30+), macOS (26+), Windows  
> **관련 문서**: [PRD.md](./PRD.md) · [ARCHITECTURE.md](./ARCHITECTURE.md) · [모듈별 설계서](./docs/modules/01_calendar_and_todo.md) · [개인정보처리방침](./docs/privacy-policy.html) · [고객 지원](./docs/support.html)

---

## 1. 디자인 룰 (Design System & UI Rules)

### 1.1 브랜드 아이덴티티 & 자산 규칙
- **앱 공식 명칭**: `ShareCal` (iOS/iPadOS `CFBundleDisplayName`, macOS `PRODUCT_NAME`, Android `android:label`, Windows 창 제목 및 앱 내 UI 전체 통일)
- **앱 아이콘** (`assets/images/app_icon.png`, `1024×1024`):
  - 세이지 그린(`#E1EDE3`) 배경 + 캘린더 + 오렌지 강조/공유 노드 + 별 아이콘
  - **iOS/iPadOS**: 투명 채널 없는 불투명 RGB PNG 15종 (App Store 심사 기준 준수)
  - **macOS**: Apple HIG 스쿼클 비율(약 824px/1024px) + 소프트 드롭 섀도우 PNG 7종
  - **Android**: `mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png` 5종
  - **Windows**: 멀티 해상도 `app_icon.ico`
- **오프닝(스플래시) 화면** (`assets/images/opening_splash.png`):
  - 배경색 `#E1EDE1` (`RGB 225, 237, 225`)로 네이티브 런치 스크린(iOS `LaunchScreen.storyboard`, Android `launch_background.xml`)과 Flutter `_OpeningSplashGate`를 동일 컬러로 연결해 흰 화면 깜빡임 제거
  - 앱 실행 후 `1.35초` 노출 뒤 `0.35초` 부드러운 페이드아웃 (화면 탭 시 즉시 스킵)

### 1.2 컬러 토큰 (`lib/core/theme/app_theme.dart` — 웜 세이지 & 테라코타 · 보라색 0% 배제)
| 구분 | 라이트 모드 (Light · Warm Sage Editorial) | 다크 모드 (Dark · Forest Charcoal) | 용도 |
| :--- | :---: | :---: | :--- |
| **Primary** | **`#2F6F55`** (Soft `#E6F0EB`) | **`#6BB394`** (Light `#A6D9C2`) | 주요 CTA, 선택 상태, 포커스 윤곽선 (앱 아이콘 세이지와 통일) |
| **Background / Surface** | **`#FAF8F4`** (웜 아이보리 페이퍼) / **`#FFFFFF`** | **`#141715`** / **`#1E2320`** | 따뜻한 크림 페이퍼 바탕 위 순백 카드 면 분리 |
| **Card & Divider Border** | **`#EAE5DC`** (`0.8px`) | **`#2E3631`** | 옅은 웜 스톤 경계 |
| **Control Outline (통일 규칙)** | **`#DAD3C7`** (`1.2px`) | **`#424D46`** (`1.2px`) | 모든 입력창·드롭다운·스위치·버튼·칩 공통 윤곽선 |
| **Semantic Accent (자연 어스 톤 · 보라색 0%)** | Warm Terracotta `#D4653F` · Slate Steel Blue `#3B6B8C` · Forest Sage `#3E8064` · Warm Ochre `#C28B2C` · Mocha Bronze `#7D6B5D` | 동일 | 일요일/강조/D-Day · 업무/일정 · 달성률 · 금융/할 일 · 기타/프로필 |
| **Must-Keep 강조 컬러** | 딥 세이지 `#2F6F55` · 웜 테라코타 `#D4653F` · 크림슨 `#DC2626` · 딥오커 `#B47B24` · 슬레이트 `#3B6B8C` | 동일 | 필수 일정 솔리드 배지·테두리 강조 (보라색·인디고 배제) |

### 1.3 통합 윤곽선 & 폼 컨트롤 룰 (Unified Control Outline Rule)
- **모든 인터랙티브 입력 요소는 예외 없이 동일한 윤곽선 체계를 따른다.**
  - **기본 윤곽선**: 라이트 `#DAD3C7` (Warm Stone) / 다크 `#424D46`, 두께 **`1.2px`** (카드·칩 경계선: 라이트 `#EAE5DC` `0.8~0.9px` / 다크 `#2E3631`)
  - **포커스/선택 윤곽선**: Primary(`#2F6F55` / `#6BB394`) 또는 강조 컬러, 두께 **`1.6px ~ 1.8px`**
  - **모서리 반경(`AppRadius`) 전역 통일**:
    - 버튼(`FilledButton`, `OutlinedButton`, `TextButton`, `IconButton`), 칩(`FilterChip`, `ChoiceChip`, `InputChip`, `ActionChip`): **`12px`**
    - 입력창(`TextField`), 드롭다운 박스 & **드롭다운 선택 팝업(8개 파일 23곳 전체)**, 팝업 메뉴(`PopupMenuThemeData`), 스위치 박스, `SegmentedButton`: **`14px`** *(직사각형 0~4px 팝업 금지)*
    - 카드(`Card`), 필수 일정 박스: **`16px ~ 18px`**
    - 다이얼로그(`AlertDialog` 전역 `DialogThemeData`): **`22px`**
    - 바텀시트 / 적응형 다이얼로그: **`24px ~ 28px`**
- **타이포그래피(`AppTypography`) 8단계 에디토리얼 스케일** *(과도한 `w800`/`w900` 전면 배제)*:
  - `pageTitle(19sp w700, -0.4)` · `sectionTitle(15sp w700, -0.2)` · `cardTitle(14sp w600)` · `body(13.5sp w400, h1.45)` · `button(13sp w600)` · `toolbarButton(12sp w600)` · `caption(12sp w500)` · `micro(11sp w600)`
- **버튼 3단계 규격(`AppButtonStyles`)**:
  - **Toolbar Compact(`36dp · 12sp w600 · 12px`)**: `toolbarFilled` / `toolbarOutlined` / `toolbarIcon` / `toolbarSegmented` 모두 36dp 통일
  - **Standard 전역 기본(`40dp · 13sp w600 · 12px`)**
  - **Primary CTA(`46dp · 14sp w700 · 14px`)**
  - 같은 줄에 놓인 버튼은 종류(`Filled` / `Outlined` / `IconButton` / `SegmentedButton`)와 무관하게 높이·모서리·글꼴 크기를 100% 일치시킨다.
- **고정 앵커 & 무흔들림(Zero-Shift) 인터랙션 룰**:
  - 해상도별 반응형 배치(예: 달력 헤더 `≥880px` 1행 / `<880px` 2행)는 허용하되, **동일 해상도에서 버튼·탭·칩 사이를 오갈 때 어떤 컨트롤도 좌표가 밀리지 않는다.**
  - 달력 날짜 이동은 `[<] [오늘] [>]`을 좌측 고정 묶음으로 두고 날짜 텍스트를 우측 `Expanded`에 배치해 텍스트 길이 변화에도 이동 버튼 위치가 고정된다.
  - 전역 `ChipThemeData(showCheckmark: false)` 적용으로 앱 전체 `FilterChip`/`ChoiceChip` 선택 시 체크마크 삽입에 의한 좌우 밀림을 원천 방지한다.
  - 달력 상단 헤더·카테고리 필터 바·도장/방문 바는 좌우 여백 `12px`, 스트립 높이 `42px`, 세로 중앙 정렬로 일관되게 맞춘다.
- **에디토리얼 톤 & AI 클리셰 배제 룰**:
  - **보라·인디고·라벤더·네온 핑크 0%** (구버전 데이터는 `AppStatePersistence`에서 자동 마이그레이션)
  - **스파클(`auto_awesome`) 아이콘 0건**, **기능 화면 `LinearGradient` 0건** (공유 카드 헤더는 딥 세이지 솔리드), **기능 화면 `w800`/`w900` 0건**
  - UI 라벨·배지의 장식용 이모지 배제 (사용자가 직접 지정하는 방문/쇼핑 커스텀 이모지만 유지) 및 홍보조·설명조 카피 배제
- **공유 버튼 전역 통일 규칙**: 앱 전체의 모든 메인 툴바·카드 공유 버튼(근무표·기념일·달력·방문 횟수·시간표·프로젝트·쇼핑)은 근무표 기준과 동일하게 **`FilledButton.icon(style: AppButtonStyles.toolbarFilled, icon: Icon(Icons.share_rounded, size: 15), label: Text('공유'))`** (`36dp` 딥 세이지 솔리드)로 통일한다. (`Icons.ios_share_rounded` 혼용 금지)
- **전역 컴포넌트 테마 완성 (`AppTheme.light()` / `AppTheme.dark()`)**:
  - `AppBarTheme`: `surfaceTintColor: Colors.transparent`, `elevation: 0` (스크롤 시 Material 3 틴트 변색 제거)
  - `SnackBarThemeData`: 플로팅(`floating`) · `12px` 둥근 모서리 · 웜 차콜 배경 & 소프트 세이지 액션 컬러
  - `BottomSheetThemeData`: `surface` 배경 · 상단 `24px` 둥근 모서리 · 웜 스톤 드래그 핸들
  - `FloatingActionButtonThemeData`: `16px` 둥근 사각형 · 저그림자(`elevation: 1`)
  - `SwitchThemeData` / `CheckboxThemeData`(`5px` 둥근 모서리) / `TooltipThemeData`(`8px` 웜 차콜) 전역 통일
- **부드러운 모션 룰**: 달력 필터/도장 바 및 기념일 카드 펼침 `200ms AnimatedSize(Curves.easeOutCubic)`, 쉘 탭 전환 `180ms AnimatedSwitcher`.

### 1.4 4단계 능동 해상도 & 폴더블 힌지 룰 (`lib/core/adaptive_shell/adaptive_layout.dart`)
실시간 창 논리 해상도(`dp`/`pt`)와 `MediaQuery.displayFeatures`(폴더블 힌지)에 따라 자동 전환된다.

| WindowSizeClass | 논리 너비 | 대표 기기 / 창 상태 | 네비게이션 (방향 기준) | 달력 상세 패널 배치 | 모달 표시 방식 |
| :--- | :---: | :--- | :---: | :--- | :---: |
| **Compact** | `< 600` | 스마트폰, 폴더블 접힘, iPad 1/3 분할 | 세로: 하단 가로 스와이프 탭바 / 가로: 좌측 스크롤 레일 | 날짜 탭 시 하단 바텀시트 | 하단 바텀시트 |
| **Medium** | `600 ~ 839` | iPad mini 세로, 11" 세로·1/2 분할, **Z Fold 펼침** | 세로: 하단 가로 스와이프 탭바 / 가로: 좌측 스크롤 레일 | 세로: 상하 분할(58:42) / 가로: 좌우 분할(62:38) | 중앙 팝업 다이얼로그 (`maxWidth 580~600`) |
| **Expanded** | `840 ~ 1199` | iPad 11" 가로, iPad Pro 13" 세로, Galaxy Tab 가로 | 세로: 하단 가로 스와이프 탭바 / 가로: 좌측 스크롤 레일 | 좌우 분할 (달력 62% : 상세 38%) | 중앙 팝업 다이얼로그 |
| **Large** | `≥ 1200` | iPad Pro 13" 가로, Tab Ultra 14.6", 데스크탑 | 세로: 하단 가로 스와이프 탭바 / 가로: 좌측 풀 사이드바 (`248px`) | 좌우 분할 (달력 66% : 상세 34%) | 중앙 팝업 다이얼로그 |

- **폴더블 힌지(`FoldablePosture`) 전용 규칙**:
  - **책 모드(`halfOpenedBook`)**: 세로 힌지 폭(`12~48dp`)만큼 중앙 안전 여백을 확보하고 좌측 달력 / 우측 선택일 상세로 분리
  - **테이블탑 모드(`halfOpenedTabletop`)**: 가로 힌지 높이(`12~48dp`)만큼 안전 여백을 확보하고 상단 달력 / 하단 선택일 상세로 분리
- **달력 셀 밀도 능동 조절**: 주(Week) 행 높이에 따라 하루 셀 내 표시되는 단일 일정 개수를 `1개(폰) ~ 4개(태블릿/데스크탑)`로 자동 확장.

### 1.5 다국어 & 접근성 룰 (`lib/core/l10n/app_l10n.dart`)
- **언어 우선순위**: OS 시스템 언어 자동 감지(`AppLanguageMode.system`)가 기본값이며, 설정 화면에서 재시작 없이 `시스템 | 한국어 | English` 실시간 전환 지원.
- **오버플로우 방지**: 영어 전환 시 라벨 길이가 늘어나는 헤더·필터 영역은 `Wrap` 및 `showSelectedIcon: false`로 줄바꿈/압축 안전 처리.
- **글꼴 크기(`fontScale`)**: `MediaQuery.textScaler`로 앱 전역 `0.85x ~ 1.30x` 실시간 조절 지원.

### 1.6 플랫폼별 조작(인터랙션) 룰
| 플랫폼 | 날짜 이동 (드래그) | 컨텍스트 메뉴 | 단축키 |
| :--- | :--- | :--- | :--- |
| **데스크탑 (macOS / Windows)** | 마우스 왼쪽 버튼 드래그 앤 드롭 (단일/며칠간/할 일) | 마우스 오른쪽 버튼 클릭 | `⌘/Ctrl+Z`(실행 취소), `⌘/Ctrl+V`(복사 항목 붙여넣기), `ESC`(이동/복사 모드 해제) |
| **모바일 / 태블릿 (iOS / Android)** | **0.45초** 길게 눌러 들어올린 뒤 드래그 (손가락 위 플로팅 카드 + 상단 호버 날짜 배너) | **0.95초** 제자리 유지 시 햅틱 + 컨텍스트 메뉴 오픈 | 외장 키보드 연결 시 데스크탑과 동일 단축키 동작 |

---

## 2. 구조별 앱 기능 정의 (Architecture & Features by Module)

### 2.1 진입점 & 오프닝/온보딩 (`lib/main.dart`, `lib/features/onboarding/`)
- **오프닝 스플래시 (`_OpeningSplashGate`)**: `opening_splash.png` 노출 및 페이드 전환.
- **온보딩 (`OnboardingScreen`)**:
  - 제로 서버(Zero-Server) 프라이버시 요약 배너
  - **라이프스타일 4종 1탭 맞춤 시작 (`applyOnboardingLifestylePreset`)**: `💼 직장인·개인` / `🩺 교대·유연 근무` / `🎒 학생·학부모` / `🎂 가족·기념일` 중 하나를 고르면 해당 사용자에게 꼭 필요한 탭만 자동으로 켜고 시작
  - **Google로 계속하기 (권장)**: 원탭 OAuth 2.0 연동 시도
  - **로그인 없이 시작**: 로컬 전용 제한 사항 안내 다이얼로그 확인 후 기기 달력만으로 즉시 시작

### 2.2 유니버설 적응형 쉘 (`lib/core/adaptive_shell/`)
- **`adaptive_layout.dart`**: 4단계 `WindowSizeClass`, 폴더블 `DisplayFeature` 힌지 계산, `showAdaptiveModal` 공용 모달 라우터.
- **`universal_shell.dart`**:
  - 기본 3개 탭(**달력** · **할 일** · **더보기**) + 더보기에서 ON/OFF 가능한 선택형 독립 탭 5개(**👥 공동 달력**(기본 ON), **학교·가족 시간표**, **🩺 교대·유연 근무표**, **🎂 기념일 전용 탭**, **학습·루틴 프로젝트 트래커**) — enum 기반 탭 관리 + 모바일 가로 스크롤 탭바로 탭 수에 무관하게 오버플로우 0건 유지
  - **전역 통합 검색 진입점**: 상단 돋보기(`UniversalSearchDialog`)로 일정·할 일·자유 메모·쇼핑 리스트·시간표·프로젝트를 100% 온디바이스 통합 검색 (쇼핑 결과 탭 시 쇼핑 세그먼트로 직행)
  - 전역 키보드 단축키(`Undo`, `Paste`, `CancelMode`) 및 하단 중앙 컴팩트 `Undo · 되돌리기` 캡슐(5초 자동 숨김)
  - 모바일 무료 미니 배너(데스크탑은 기본 무광고)

### 2.3 통합 달력 뷰 & 레이아웃 엔진 (`lib/features/calendar/`, `lib/domain/calendar_engine/`)
- **뷰 모드 (`month_calendar_view.dart`, `year_overview_view.dart`)**: **월간(5~6주 동적 계산, 31일 잘림 방지)** · **주간 타임라인** · **일간 상세** · **연간 한눈에 보기(12개월 반응형 미니 그리드 + 52주 포모도로·프로젝트 달성 잔디 히트맵 + 연간 KPI 요약)**.
- **멀티데이 연결선 (`spanning_layout.dart`)**: 며칠간 이어지는 일정을 주별 레인(Interval Packing)으로 겹침 없이 연속 바(Bar) 렌더링.
- **반복(RRULE) & 한국 공휴일/음력**: 매일·매주·격주(`INTERVAL=2`)·매월·매년·`UNTIL` 전개, 한국 법정 공휴일 및 음력 날짜 표시.
- **필수 일정(Must-Keep) & 10종 벡터 스티커 (`calendar_stickers.dart`)**:
  - `★ 필수만 보기` 원탭 필터 칩
  - 필수 일정: 솔리드 고대비 칩/바, 일간 상세 최상단 고정, 이동/등록 시 시간 충돌 보호 경고 + `[다른 빈 시간으로 자동 조정]`
  - 10종 벡터 스티커(별·불꽃·하트·약·생일·비행기·계약·운동·선물·주의): 날짜 셀 우상단 배지 표시, 필수 토글과 독립 사용 가능.
- **컨텍스트 메뉴 & 복사·붙여넣기 (`calendar_context_menu.dart`)**:
  - 항목 메뉴: 퀵 스티커 바, 필수 토글, 카테고리 빠른 변경, D-Day 토글, **복사(여러 날짜 연속 붙여넣기 배너 / `Cmd+V` / 빈 날짜 메뉴)**, **날짜 탭 정밀 이동 모드**, 스마트 공유, 4대 지도 길찾기, 삭제(휴지통/Undo).
  - 빈 날짜 메뉴: 새 일정, 새 할 일, AI 텍스트 추출, 복사한 항목 바로 붙여넣기.
- **일정 도장(템플릿) 바**: 자주 쓰는 일정/할 일을 원탭으로 선택 날짜에 즉시 등록.
- **제로 서버 달력 날씨 (`weather_models.dart`, `met_norway_client.dart`, `calendar_weather_widgets.dart`)**:
  - 상용 무료 **MET Norway (`api.met.no`, CC BY 4.0)** 기반 최대 9일 예보 + 3시간 로컬 캐시 (API 키·서버 0).
  - 더보기 설정에서 **기본 OFF** 토글, **도시 직접 선택(17개 도시) / 현재 위치 자동 감지**, **표시 항목 선택(월간 셀 배경 워시 · 기온 · 습도 · 비/눈 날 예상 강우·강설량)** 지원.

### 2.4 일정·할 일 에디터 (`lib/features/calendar/event_editor_dialog.dart`)
- Google Calendar 표준 필드(제목, 종일/시작·종료 일시, 소속 캘린더, 카테고리, RRULE 반복, 장소/주소, 설명/메모)와 To-Do 마감일·마감 시간 통합 편집.
- **AI 자동 추출 입력창**: 카톡·문자·LINE·인스타 DM 문구를 붙여넣어 날짜·시간·장소·카테고리 자동 채움.
- **스마트 자동완성**: 과거 반복 이력 기반 제목 입력 시 시간·장소·알림·반복 규칙 원탭 자동완성.
- **실시간 충돌 감지**: 기존 일정과 겹침 시 경고 배너 표시(필수 일정과 겹치면 보호 경고 + 빈 시간 자동 조정).

### 2.5 마감일 할 일(To-Do) & 정밀 알림 (`lib/features/todo/`, `lib/domain/calendar_engine/reminder_scheduler.dart`)
- **할 일 탭 (`todo_view.dart`, `shopping_list_panel.dart`)**:
  - 필수 항목 최상단 정렬, 마감일·카테고리·메모·미리 알림 배지, 체크박스 완료 토글
  - **초경량 범용 쇼핑 · 장보기 리스트 (더보기 ON/OFF, 기본 OFF)**: 활성화 시 할 일 탭 상단에 `할 일 | 🛍 쇼핑` 세그먼트 표시. 기본 4개 그룹(`🛒 장보기`, `✏️ 문구·교재`, `👕 의류·잡화`, `📦 온라인·기타`) + 사용자 커스텀 그룹 + 자주 사는 물건 1탭 담기 + 카톡 공유 + Google Drive LWW 동기화.
  - **태블릿/폴더블 방향별 적응형 레이아웃**: 가로 모드 & 본문 폭 `≥ 820dp`에서만 좌우 2단(62:38) 분할, **태블릿 세로 모드에서는 상단 컴팩트 달성률 카드 + 풀폭 1단**으로 전환해 제목 가독성 보장
  - **우→좌 스와이프 삭제 (`SwipeToDeleteWrapper`)**: 진행 중/완료됨 할 일 및 일간 상세 패널의 일정·할 일 카드를 오른쪽에서 왼쪽으로 스와이프하면 빨간 `삭제` 배경 + 삭제 확인 팝업 표시 (삭제 후 Undo 복구 지원)
- **정밀 미리 알림 (`reminder_scheduler.dart`)**:
  - 시간 지정/종일 일정 및 To-Do의 미래 트리거 시각을 정확히 계산해 OS 로컬 알림(`UNUserNotificationCenter` / Android `AlarmManager.setAndAllowWhileIdle` + `ReminderReceiver`) 및 `EventKit EKAlarm` / `CalendarContract.Reminders` 예약
  - 수정·완료·삭제·Undo·초기화 시 이전 알림(유령 알림) 즉시 Prefix/전체 취소.

### 2.6 온디바이스 AI 추출 & 스마트 추천 (`lib/features/ai_capture/`, `lib/domain/calendar_engine/smart_suggestion_engine.dart`)
- **100% 온디바이스 한국어 NLP & 가정통신문 OCR 파서 (`ai_extractor_service.dart`, `quick_capture_confirm_sheet.dart`)**: 서버 전송 없이 자연어·가정통신문(`<제목>`, 요일 포함 다일 기간, 하단 발행일 오인 방지, 날짜 없는 참고 공지 구분)에서 일정/할 일을 추출.
- **Android OS 공유 시트 & ML Kit 한국어 오프라인 OCR (`MainActivity.kt`, `clipboard_schedule_detector.dart`)**: 카카오톡·갤러리·리로스쿨에서 텍스트/공지 이미지를 `ShareCal`로 공유하면 Cold/Warm Start 누락 없이 수신해 오프라인 ML Kit 한국어 OCR로 즉시 추출하고, 앱 복귀 시 클립보드 일정 패턴 감지 배너 제공 (iOS 공유 확장은 [FUTURE_BACKLOG.md](./docs/FUTURE_BACKLOG.md)에 보류 기록).
- **스마트 반복·추천 엔진 (`smart_suggestion_engine.dart`)**:
  - 주간/격주/월간/연간 반복 패턴 자동 감지, 다가오는 To-Do 빈 시간 타임블록 추천, D-2 준비·징검다리 연휴 추천
  - **5대 Decay(자동 중단) 기준**: ① 주기 2.2배 초과 공백 ② 최근 180일/3년 롤링 윈도우 ③ 사용자 영구 차단/1회 건너뛰기 ④ 기존 RRULE·중복 일정 존재 ⑤ 종료 키워드(`종강`, `완료`, `퇴사` 등) 감지 시 추천 즉시 중단.

### 2.7 스마트 공유 & 4대 지도 (`lib/features/share_and_maps/`)
- **하이브리드 스마트 카드 공유 (`smart_share_sheet.dart`)**:
  - 일정(종일·며칠간·시간) 및 할 일(마감일·완료 상태 옵션 반영)을 고화질 PNG 이미지로 렌더링(`RepaintBoundary` + 예약 공유 탭 전환 시 PNG 캐시) + 깔끔한 요약 텍스트 동시 공유
  - **Google 캘린더 바로 추가 링크 (`구글 캘린더 링크 포함` 옵션 칩, 기본 ON)**: 별도 서버 없이 `https://calendar.google.com/calendar/render?action=TEMPLATE&...` 링크를 메시지에 함께 첨부해 수신자가 원탭으로 본인 구글 캘린더에 등록 가능
  - **SNS/메신저별 전용 네이티브 공유 (`shareToTargetApp`)**:
    - Android: 7대 앱 `<queries>` + `FileProvider` URI 권한으로 Instagram 스토리(`ADD_TO_STORY`)/피드(`ADD_TO_FEED`)/DM, Facebook 스토리/포스트/Messenger, Threads, X, 카카오톡, LINE 직접 호출
    - iOS: `UIPasteboard` 기반 Instagram/Facebook 스토리 직접 전달 + `UIActivityViewController`
  - **다회차·복수 수신자 예약 공유**: 기기 연락처에서 수신자 선택, 이미 지난 과거 시점 자동 비활성화/제외, 등록된 예약 공유 삭제(및 예약 알림 취소) 지원.
- **이번 주 가족/팀 일정 요약 1장 카드 (`weekly_summary_card_dialog.dart`, `weekly_summary_card_engine.dart`)**: 달력 상단 `[주간 카드]` 버튼으로 월~일 7일치 핵심 일정·방과후/준비물 시간표·마감 할 일·D-Day를 3단계 스코프(`가족 전체` / `나만` / `프로필별`)와 **고정 지출 금액 숨김(프라이버시)** 토글을 적용해 2.5x 고화질 PNG 1장(또는 텍스트)으로 1탭 공유.
- **방문 횟수 · 추정 소비 공유 카드 (`visit_counter_share_dialog.dart`)**: 더보기 탭 방문 통계 카드 및 달력 탭 방문 카운터 바 양쪽의 `Icons.share_rounded` 버튼에서 주간·월간·연간 방문 횟수를 **추정 금액 포함 ON/OFF**(기본 OFF)와 함께 텍스트 복사 또는 2.5x PNG 에디토리얼 카드로 공유.
- **기념일 1장 공유 카드 (`anniversary_share_dialog.dart`)**: 기념일 탭 상단 `[공유]` 버튼에서 다가오는 기념일 또는 전체 기념일을 D-Day·날짜(음력 포함)·`N주년 · N일째`와 함께 2.5x PNG 에디토리얼 카드 또는 텍스트로 공유 (**경조사 금액·선물 기록은 자동 숨김**).
- **월별 근무표 1장 공유 카드 (`shift_share_card_dialog.dart`)**: 근무표 탭에서 월별 교대·유연 근무 일정을 급여·수당 정보 없이 2.5x PNG 카드 또는 텍스트로 공유.
- **4대 지도 선택기 (`map_selector_dialog.dart`)**: 네이버 지도 · 카카오맵 · Google Maps · Apple Maps(iOS/macOS) 원탭 길찾기 연동.

### 2.8 제로 서버 하이브리드 동기화 & 로컬 저장소 (`lib/data/`)
- **방식 1 (OS 기본 달력 3년 구간 전체 자동 연동)**:
  - **Android (`CalendarContract.Instances`)**: `LIMIT` 없이 `과거 1년 ~ 미래 2년(총 3년)` 구간의 단일·반복 일정(`RRULE`, 생일, 공휴일, 개별 수정 회차) 전체 전개, 종일 일정 UTC 자정→로컬 날짜 정확 보정, `createDeviceEvent` 역저장 및 `CALENDAR_COLOR` 반영
  - **iOS / macOS (`EventKit`)**: `과거 1년 ~ 미래 2년` 확장 조회 + 회차별 고유 ID(`ek_ev_{id}_{startMs}`) 부여로 반복 일정 누락 방지
  - **달력 목록 정렬 (`compareHangulThenAlpha`)**: 더보기·기기 달력 및 데스크탑 사이드바에서 **한글(가나다순) → 영문(A–Z) → 숫자/기호 순** 자동 정렬
- **방식 2 (원탭 Google 클라우드 LWW 동기화)**:
  - `google_oauth_service.dart`: RFC 7636 `S256` PKCE + 데스크탑 Loopback + Silent Refresh + 비민감 스코프(`drive.appdata`), 토큰은 OS 네이티브 키체인(`Security` / Android Private Prefs)에 안전 보관
  - `google_lww_client.dart`: 개발자 중앙 DB 없이 사용자 개인 Google Drive `appDataFolder`에 JSON 스냅샷을 Last-Write-Wins(`updatedAtMs`) 기준으로 병합 동기화.
- **상태 관리 (`app_state.dart`, `app_state_persistence.dart`, `app_state_controller.dart`)**: 불변 상태 모델·로컬 JSON 영속화·Riverpod 컨트롤러 3분리 + 30단계 Undo 스택 + Google 연동 해제 시 기기 OS 달력 계정/이메일 자동 감지 배너 + 테스트 배포용 무광고/전체 기능 활성화 플래그(`--dart-define=TEST_UNLOCKED=true`).

### 2.9 리포트 · 설정 (`lib/features/settings/more_and_reports_view.dart`)
- **통합 월간 리포트**: 일정 건수 + To-Do 완료율 + **주간/월간 포모도로 누적 집중 시간** + **활성 프로젝트별 달성률(%)** + **예정 고정 지출 합계** 시각화
- **매일 아침 브리핑 알림**: 지정 시각(기본 `08:00`)에 오늘 일정·할 일·준비물·프로젝트 D-Day 요약 OS 알림 예약 및 즉시 미리보기 테스트
- **데이터 백업 · 호환**: 표준 `.ics` 일정 내보내기/가져오기 + 전체 데이터 JSON 백업/복원(LWW 안전 병합)
- 기기 달력(가나다→알파벳순 정렬) & Google 원탭 동기화 관리 (수동 토큰/API 키 입력 UI 배제)
- **선택형 모듈 스위치**: `학교 · 가족 시간표 탭 사용`, `학습 · 루틴 프로젝트 트래커 탭 사용` (기본 OFF)
- **앱 언어 설정 (`시스템 | 한국어 | English`)**, 테마(라이트/다크/시스템), 글꼴 크기 슬라이더, 음력·스마트 추천 토글
- 제로 서버 개인정보처리방침(앱 내 팝업 + `--dart-define=PRIVACY_POLICY_URL` 외부 웹 링크) 및 로컬 데이터 초기화 (영구 실수 복원함 UI 제거).

### 2.11 신규 모듈별 상세 명세 (`docs/modules/`)
- [01_calendar_and_todo.md](./docs/modules/01_calendar_and_todo.md) — 달력·할 일·프로젝트 목표일(D-Day) 뱃지·시간표 겹쳐보기
- [02_shared_calendars.md](./docs/modules/02_shared_calendars.md) — 가족·팀 공동 달력
- [03_timetable.md](./docs/modules/03_timetable.md) — 학교·가족 시간표(한국 표준 프리셋·과거 아카이브·다자녀 겹쳐보기·NEIS 안내)
- [04_project_tracker_and_pomodoro.md](./docs/modules/04_project_tracker_and_pomodoro.md) — 학습·루틴 프로젝트 트래커(3단계 체크 + 포모도로 집중 타이머 + D-Day 역산 플래너)
- [05_profile_search_reports_sync.md](./docs/modules/05_profile_search_reports_sync.md) — 공용 `FamilyProfile`·통합 검색·통합 리포트·Google LWW 동기화 확장
- [06_MOBILE_SHARE_CAPTURE_SPEC.md](./docs/modules/06_MOBILE_SHARE_CAPTURE_SPEC.md) — Android OS 공유 시트 · ML Kit 한국어 오프라인 OCR · 클립보드 감지기
- [07_WEEKLY_CARD_AND_YEAR_HEATMAP_SPEC.md](./docs/modules/07_WEEKLY_CARD_AND_YEAR_HEATMAP_SPEC.md) — 주간 가족/팀 요약 1장 카드 · 연간 한눈에 보기 & 52주 잔디 히트맵
- [08_NOTEPAD_TODO_AND_GOOGLE_TASKS_SPEC.md](./docs/modules/08_NOTEPAD_TODO_AND_GOOGLE_TASKS_SPEC.md) — 포스트잇 메모 보드(소프트 섀도우 · 1탭 고정 · 1탭 완료 체크) & Google Tasks 하이브리드 동기화
- [09_SHOPPING_LIST_SPEC.md](./docs/modules/09_SHOPPING_LIST_SPEC.md) — 초경량 범용 쇼핑 리스트 & 현장 가격/무료주차 합계 계산기 설계서
- [10_VISIT_COUNTER_SPEC.md](./docs/modules/10_VISIT_COUNTER_SPEC.md) — 자주 가는 공간 1탭 방문 카운터 & 주/월/연 통계·공유 카드 (`visit_counter_share_dialog.dart`)
- [11_ANNIVERSARY_AND_GIFT_HISTORY_SPEC.md](./docs/modules/11_ANNIVERSARY_AND_GIFT_HISTORY_SPEC.md) — 음력 기념일 전용 탭 · 경조사 히스토리 장부 · 공유/ICS 프라이버시 격리
- [12_SHIFT_SCHEDULE_SPEC.md](./docs/modules/12_SHIFT_SCHEDULE_SPEC.md) — 교대·유연 근무표 전용 탭 · 근로기준법 제56조 수당 계산(월급제/시급제) · 월별 근무표 공유 카드
- [FUTURE_BACKLOG.md](./docs/FUTURE_BACKLOG.md) — iOS Share Extension(Apple Developer 권한 확보 후) 및 향후 확장 백로그

### 2.10 네이티브 플랫폼 브릿지 & 스토어 준수 (`lib/platform_bridges/`, `ios/`, `macos/`, `android/`, `windows/`)
- **단일 MethodChannel (`com.smartcal/native`, `com.smartcal/contacts`)**: OS 달력 읽기/쓰기(`EventKit` / `CalendarContract`), 백그라운드 지속 알림(`UNUserNotificationCenter` / `AlarmManager`+`ReminderReceiver`), 연락처 피커, `FileProvider` PNG 공유 및 SNS 타깃 Intent(`shareToTargetApp`), OS 키체인 보안 저장소 제공.
- **스토어 심사 대응**: iOS/macOS `PrivacyInfo.xcprivacy` 번들 등록 완료(`NSPrivacyAccessedAPICategoryUserDefaults`, `FileTimestamp`), 한/영 정적 개인정보처리방침([docs/privacy-policy.html](./docs/privacy-policy.html)) 및 지원 페이지([docs/support.html](./docs/support.html)) 구비.
- **멀티윈도우 & 폴더블 설정**: iPadOS 4방향 회전 + Split View/Stage Manager 기본 활성화, Android `android:resizeableActivity="true"` 적용, 공동 달력 세로 풀폭 1열 / 가로 동적 `Wrap` 2열 적용.

---

## 3. 디렉터리 구조 요약

```text
apps/calendar_app/
├── assets/images/                  # app_icon.png, opening_splash.png
├── lib/
│   ├── main.dart                   # 앱 진입점, 오프닝 스플래시, 다국어·테마 루트
│   ├── core/
│   │   ├── adaptive_shell/         # adaptive_layout.dart (4단계+폴더블), universal_shell.dart
│   │   ├── l10n/                   # app_l10n.dart (시스템 우선 한/영)
│   │   ├── theme/                  # app_theme.dart (컬러·1.2px 통일 윤곽선 테마)
│   │   ├── utils/                  # html_description_cleaner.dart
│   │   └── widgets/                # calendar_stickers.dart, brand_logos.dart, swipe_to_delete.dart
│   ├── domain/
│   │   ├── models/                 # calendar_models, anniversary_models, shift_models, profile_models, timetable_models, project_tracker_models, shopping_models, visit_counter_models
│   │   └── calendar_engine/        # spanning_layout, reminder_scheduler(Gateway DIP), smart_suggestion_engine,
│   │                               # ics_and_backup_service(Schema v4), reverse_planner_engine, clipboard_schedule_detector,
│   │                               # weekly_summary_card_engine(3단계 스코프·타임라인), year_overview_engine
│   ├── data/
│   │   ├── billing/                # tip_jar_service.dart (직접 배포 외부 후원 링크 + 스토어 소모성 IAP 3종 겸용)
│   │   ├── feedback/               # feedback_service.dart (무서버 피드백 전달 · GitHub Issues / 설문 폼 / 이메일 / 복사)
│   │   ├── update/                 # app_update_service.dart (GitHub Releases 자동 업데이트 확인 · 스토어 빌드 시 자동 비활성화)
│   │   ├── local/                  # app_state.dart, app_state_persistence.dart, sample_data_factory.dart,
│   │   │                           # app_state_controller.dart + 7 mixin parts (sync, timetable, tracker, lifestyle, shift, weather, shared)
│   │   ├── google_cloud/           # google_oauth_service.dart, google_calendar_api_client.dart(양방향 공동 달력 동기화),
│   │   │                           # google_tasks_api_client.dart, google_lww_client.dart
│   │   ├── neis/                   # neis_timetable_client.dart
│   │   └── weather/                # met_norway_client.dart (MET Norway CC BY 4.0 · 3시간 캐시)
│   ├── features/
│   │   ├── onboarding/             # onboarding_screen.dart (3단계 첫 실행 설정 마법사 · 5종 프리셋 · Google 연동 · 편의 기능/API 키)
│   │   ├── calendar/               # month_calendar_view.dart(고정 앵커 헤더), calendar_timeline_views.dart,
│   │   │                           # year_overview_view.dart, visit_counter_strip.dart, event_editor_dialog.dart, calendar_context_menu.dart
│   │   ├── anniversary/            # anniversary_tab_view.dart
│   │   ├── shift/                  # shift_schedule_view.dart, shift_share_card_dialog.dart
│   │   ├── todo/                   # todo_view.dart, todo_memo_board.dart, shopping_list_panel.dart
│   │   ├── timetable/              # timetable_view.dart, neis_import_sheet.dart
│   │   ├── tracker/                # project_tracker_view.dart, pomodoro_timer_panel.dart, project_achievement_card_dialog.dart, reverse_planner_sheet.dart
│   │   ├── shared/                 # shared_calendars_view.dart
│   │   ├── search/                 # universal_search_dialog.dart
│   │   ├── ai_capture/             # ai_extractor_service.dart, quick_capture_confirm_sheet.dart
│   │   ├── share_and_maps/         # smart_share_sheet.dart, weekly_summary_card_dialog.dart, visit_counter_share_dialog.dart, anniversary_share_dialog.dart, map_selector_dialog.dart
│   │   └── settings/               # more_and_reports_view.dart, more_support_dialogs.dart, visit_counter_report_card.dart, anniversary_report_card.dart
│   └── platform_bridges/           # native_platform_bridge.dart, device_contacts_bridge.dart
└── test/                           # widget_test.dart + ui_overflow_test.dart = 총 45개 테스트 (81개 파일 · 0 위반)
```
