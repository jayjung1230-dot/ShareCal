# ShareCal — 디자인 룰 & 구조별 기능 정의서 (Design Rules & Feature Spec)

> **문서 버전**: v1.1 (2026-11-29 기준 최신 코드 반영)  
> **대상 앱**: **ShareCal** (`공유하는 우리들의 달력 ShareCal`, Flutter Universal App)  
> **지원 플랫폼**: iPhone / iPad (iOS 16+), Android 스마트폰 / 태블릿 / 폴더블 (API 30+), macOS (26+), Windows  
> **관련 문서**: [PRD.md](./PRD.md) · [ARCHITECTURE.md](./ARCHITECTURE.md) · [개인정보처리방침](./docs/privacy-policy.html) · [고객 지원](./docs/support.html)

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

### 1.2 컬러 토큰 (`lib/core/theme/app_theme.dart`)
| 구분 | 라이트 모드 (Light) | 다크 모드 (Dark) | 용도 |
| :--- | :---: | :---: | :--- |
| **Primary** | `#4F46E5` (Soft `#EEF2FF`) | `#818CF8` | 주요 CTA, 선택 상태, 포커스 윤곽선 |
| **Background / Surface** | `#F8FAFC` / `#FFFFFF` | `#0F172A` / `#1E293B` | 앱 배경 / 카드·입력창 서피스 |
| **Card & Divider Border** | `#E2E8F0` | `#334155` | 카드 외곽선, 구분선 |
| **Control Outline (통일 규칙)** | **`#CBD5E1` (`1.2px`)** | **`#475569` (`1.2px`)** | **모든 입력창·드롭다운·스위치 박스·버튼·칩 공통 윤곽선** |
| **Semantic Accent** | Coral `#F43F5E` · Sky `#0EA5E9` · Emerald `#10B981` · Amber `#F59E0B` · Violet `#8B5CF6` | 동일 | 일요일/경고 · 일정 · 완료/달성률 · 할 일 · 공유/배지 |
| **Must-Keep 강조 컬러 5종** | 크림슨 `#DC2626` · 딥로즈 `#BE123C` · 로얄인디고 `#4338CA` · 딥앰버 `#D97706` · 에메랄드 `#059669` | 동일 | 필수 일정 솔리드 배지·테두리 강조 |

### 1.3 통합 윤곽선 & 폼 컨트롤 룰 (Unified Control Outline Rule)
- **모든 인터랙티브 입력 요소는 예외 없이 동일한 윤곽선 체계를 따른다.**
  - **기본 윤곽선**: 라이트 `#CBD5E1` / 다크 `#475569`, 두께 **`1.2px`**
  - **포커스/선택 윤곽선**: Primary 또는 강조 컬러, 두께 **`1.6px ~ 1.8px`**
  - **모서리 반경(`borderRadius`)**:
    - 입력창(`TextField`), 드롭다운(`DropdownButtonFormField`), 스위치 박스(`SwitchListTile` 컨테이너), `OutlinedButton`, `SegmentedButton`: **`14px`**
    - 칩(`FilterChip`, `ChoiceChip`, `ActionChip`), 스티커 타일: **`12px`**
    - 카드(`Card`), 필수 일정 박스: **`16px ~ 18px`**
    - 바텀시트 / 적응형 다이얼로그: **`24px ~ 28px`**
- **선택 상태 칩 규칙**: Material 3 기본값과 달리, `FilterChip`/`ChoiceChip`이 선택(`selected: true`)되어도 윤곽선이 사라지지 않고 `1.2px` 강조 윤곽선을 유지한다.

### 1.4 4단계 능동 해상도 & 폴더블 힌지 룰 (`lib/core/adaptive_shell/adaptive_layout.dart`)
실시간 창 논리 해상도(`dp`/`pt`)와 `MediaQuery.displayFeatures`(폴더블 힌지)에 따라 자동 전환된다.

| WindowSizeClass | 논리 너비 | 대표 기기 / 창 상태 | 네비게이션 | 달력 상세 패널 배치 | 모달 표시 방식 |
| :--- | :---: | :--- | :---: | :--- | :---: |
| **Compact** | `< 600` | 스마트폰, 폴더블 접힘, iPad 1/3 분할 | 하단 `NavigationBar` | 날짜 탭 시 하단 바텀시트 | 하단 바텀시트 |
| **Medium** | `600 ~ 839` | iPad mini 세로, 11" 세로·1/2 분할, **Z Fold 펼침** | 좌측 `NavigationRail` | 세로: 상하 분할(58:42) / 가로: 좌우 분할(62:38) | 중앙 팝업 다이얼로그 (`maxWidth 580~600`) |
| **Expanded** | `840 ~ 1199` | iPad 11" 가로, iPad Pro 13" 세로, Galaxy Tab 가로 | 좌측 `NavigationRail` | 좌우 분할 (달력 62% : 상세 38%) | 중앙 팝업 다이얼로그 |
| **Large** | `≥ 1200` | iPad Pro 13" 가로, Tab Ultra 14.6", 데스크탑 | 좌측 풀 사이드바 (`248px`) | 좌우 분할 (달력 66% : 상세 34%) | 중앙 팝업 다이얼로그 |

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
  - 제로 서버(Zero-Server) 프라이버시 안내 및 기기 간 동기화 구조 소개
  - **Google로 계속하기 (권장)**: 원탭 OAuth 2.0 연동 시도
  - **로그인 없이 시작**: 로컬 전용 제한 사항 안내 다이얼로그 확인 후 기기 달력만으로 즉시 시작

### 2.2 유니버설 적응형 쉘 (`lib/core/adaptive_shell/`)
- **`adaptive_layout.dart`**: 4단계 `WindowSizeClass`, 폴더블 `DisplayFeature` 힌지 계산, `showAdaptiveModal` 공용 모달 라우터.
- **`universal_shell.dart`**:
  - 4개 메인 탭 전환: **달력** · **할 일(To-Do)** · **공동 달력** · **리포트·복원함·설정**
  - 전역 키보드 단축키(`Undo`, `Paste`, `CancelMode`) 및 하단 중앙 컴팩트 `Undo · 되돌리기` 캡슐(5초 자동 숨김)
  - 모바일 무료 미니 배너(데스크탑은 기본 무광고)
  - **가족·커플·팀 공동 달력 (`_SharedSpacesOverview`)**: Google 공유 캘린더 기반 실시간 협업 현황(태블릿 2열 그리드).

### 2.3 통합 달력 뷰 & 레이아웃 엔진 (`lib/features/calendar/`, `lib/domain/calendar_engine/`)
- **뷰 모드 (`month_calendar_view.dart`)**: **월간(5~6주 동적 계산, 31일 잘림 방지)** · **주간 타임라인** · **일간 상세**.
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

### 2.4 일정·할 일 에디터 (`lib/features/calendar/event_editor_dialog.dart`)
- Google Calendar 표준 필드(제목, 종일/시작·종료 일시, 소속 캘린더, 카테고리, RRULE 반복, 장소/주소, 설명/메모)와 To-Do 마감일·마감 시간 통합 편집.
- **AI 자동 추출 입력창**: 카톡·문자·LINE·인스타 DM 문구를 붙여넣어 날짜·시간·장소·카테고리 자동 채움.
- **스마트 자동완성**: 과거 반복 이력 기반 제목 입력 시 시간·장소·알림·반복 규칙 원탭 자동완성.
- **실시간 충돌 감지**: 기존 일정과 겹침 시 경고 배너 표시(필수 일정과 겹치면 보호 경고 + 빈 시간 자동 조정).

### 2.5 마감일 할 일(To-Do) & 정밀 알림 (`lib/features/todo/`, `lib/domain/calendar_engine/reminder_scheduler.dart`)
- **할 일 탭 (`todo_view.dart`)**:
  - 필수 항목 최상단 정렬, 마감일·카테고리·메모·미리 알림 배지, 체크박스 완료 토글
  - **태블릿/폴더블 방향별 적응형 레이아웃**: 가로 모드 & 본문 폭 `≥ 820dp`에서만 좌우 2단(62:38) 분할, **태블릿 세로 모드에서는 상단 컴팩트 달성률 카드 + 풀폭 1단**으로 전환해 제목 가독성 보장
  - **우→좌 스와이프 삭제 (`SwipeToDeleteWrapper`)**: 진행 중/완료됨 할 일 및 일간 상세 패널의 일정·할 일 카드를 오른쪽에서 왼쪽으로 스와이프하면 빨간 `삭제` 배경 + 삭제 확인 팝업 표시 (삭제 후 Undo 복구 지원)
- **정밀 미리 알림 (`reminder_scheduler.dart`)**:
  - 시간 지정/종일 일정 및 To-Do의 미래 트리거 시각을 정확히 계산해 OS 로컬 알림(`UNUserNotificationCenter` / Android `AlarmManager.setAndAllowWhileIdle` + `ReminderReceiver`) 및 `EventKit EKAlarm` / `CalendarContract.Reminders` 예약
  - 수정·완료·삭제·Undo·초기화 시 이전 알림(유령 알림) 즉시 Prefix/전체 취소.

### 2.6 온디바이스 AI 추출 & 스마트 추천 (`lib/features/ai_capture/`, `lib/domain/calendar_engine/smart_suggestion_engine.dart`)
- **100% 온디바이스 한국어 NLP (`ai_extractor_service.dart`)**: 서버 전송 없이 자연어에서 일정/할 일 구분, 날짜, 시간, 장소, 카테고리 추출(선택 시 사용자 개인 Gemini API 키 연동 지원).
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
- **4대 지도 선택기 (`map_selector_dialog.dart`)**: 네이버 지도 · 카카오맵 · Google Maps · Apple Maps(iOS/macOS) 원탭 길찾기 연동.

### 2.8 제로 서버 하이브리드 동기화 & 로컬 저장소 (`lib/data/`)
- **방식 1 (OS 기본 달력 3년 구간 전체 자동 연동)**:
  - **Android (`CalendarContract.Instances`)**: `LIMIT` 없이 `과거 1년 ~ 미래 2년(총 3년)` 구간의 단일·반복 일정(`RRULE`, 생일, 공휴일, 개별 수정 회차) 전체 전개, 종일 일정 UTC 자정→로컬 날짜 정확 보정, `createDeviceEvent` 역저장 및 `CALENDAR_COLOR` 반영
  - **iOS / macOS (`EventKit`)**: `과거 1년 ~ 미래 2년` 확장 조회 + 회차별 고유 ID(`ek_ev_{id}_{startMs}`) 부여로 반복 일정 누락 방지
  - **달력 목록 정렬 (`compareHangulThenAlpha`)**: 더보기·기기 달력 및 데스크탑 사이드바에서 **한글(가나다순) → 영문(A–Z) → 숫자/기호 순** 자동 정렬
- **방식 2 (원탭 Google 클라우드 LWW 동기화)**:
  - `google_oauth_service.dart`: RFC 7636 `S256` PKCE + 데스크탑 Loopback + Silent Refresh + 비민감 스코프(`drive.appdata`), 토큰은 OS 네이티브 키체인(`Security` / Android Private Prefs)에 안전 보관
  - `google_lww_client.dart`: 개발자 중앙 DB 없이 사용자 개인 Google Drive `appDataFolder`에 JSON 스냅샷을 Last-Write-Wins(`updatedAtMs`) 기준으로 병합 동기화.
- **상태 관리 (`app_state_controller.dart`)**: Riverpod 기반 단일 상태 트리 + `SharedPreferences` 로컬 영속화 + 30단계 Undo 스택 + 휴지통 복원 + 테스트 배포용 무광고/전체 기능 활성화 플래그(`--dart-define=TEST_UNLOCKED=true`).

### 2.9 리포트 · 복원함 · 설정 (`lib/features/settings/more_and_reports_view.dart`)
- 월간 일정·To-Do 달성률 리포트
- 기기 달력(가나다→알파벳순 정렬) & Google 원탭 동기화 관리 (수동 토큰/API 키 입력 UI 배제)
- **앱 언어 설정 (`시스템 | 한국어 | English`)**, 테마(라이트/다크/시스템), 글꼴 크기 슬라이더, 음력·스마트 추천 토글
- Undo 실행 취소 이력, 삭제된 항목 복원함, 제로 서버 개인정보처리방침(앱 내 팝업 + `--dart-define=PRIVACY_POLICY_URL` 외부 웹 링크) 및 로컬 데이터 초기화.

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
│   │   ├── models/                 # calendar_models.dart (Event, Todo, Category, Sticker 등)
│   │   └── calendar_engine/        # spanning_layout.dart, reminder_scheduler.dart, smart_suggestion_engine.dart
│   ├── data/
│   │   ├── local/                  # app_state_controller.dart (TEST_UNLOCKED 플래그 포함)
│   │   └── google_cloud/           # google_oauth_service.dart, google_lww_client.dart
│   ├── features/
│   │   ├── onboarding/             # onboarding_screen.dart
│   │   ├── calendar/               # month_calendar_view.dart, event_editor_dialog.dart, calendar_context_menu.dart
│   │   ├── todo/                   # todo_view.dart
│   │   ├── ai_capture/             # ai_extractor_service.dart
│   │   ├── share_and_maps/         # smart_share_sheet.dart, map_selector_dialog.dart
│   │   └── settings/               # more_and_reports_view.dart
│   └── platform_bridges/           # native_platform_bridge.dart, device_contacts_bridge.dart
└── test/widget_test.dart           # 14개 핵심 단위·위젯·적응형/폴더블·정렬 테스트
```
