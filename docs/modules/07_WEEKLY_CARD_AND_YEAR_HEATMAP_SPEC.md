# Module 07: 주간 가족/팀 요약 1장 카드 & 연간 한눈에 보기 + 집중·달성 잔디 히트맵 설계서

> **적용 범위**: 전 플랫폼 (Android · iOS · macOS · Windows) — 100% Flutter 순수 Dart + 기존 `NativePlatformBridge` 재사용
> **아키텍처 불변식**: **계층 위반 0건 · 순환 참조 0건** 유지 (`domain/` 순수 Dart 엔진 2종 → `features/` UI 2종)

---

## 1. [기능 2] 이번 주 가족/팀 일정 요약 1장 카드

### 1-1. 모듈 배치
- **도메인 엔진**: `lib/domain/calendar_engine/weekly_summary_card_engine.dart` (순수 Dart)
  - 입력: 기준 날짜(해당 주 월~일 자동 산출), `visibleEvents`, `visibleTodos`, `activeTimetables`, `WeeklySummaryOptions`
  - 옵션: `scope`(`WeeklySummaryScope`: `전체 가족` / `사용자 본인` / `개별 프로필` — 각 선택에 맞춰 일정·할 일·시간표 엄격 필터링), `profileId`, `includeTimetable`(학원·수업 시간표 포함), `includeTodoAndSupplies`(할 일·준비물 포함), `hideExpenseAmounts`(고정 지출 금액 숨김 프라이버시 토글), `목록 카드 | 타임라인 카드` 전환(겹침 없는 레인 분할 + 호버/롱프레스 툴팁)
  - 출력: `WeeklySummaryData` (7일치 요일별 항목, 총 건수, Must-Keep 건수, 가장 가까운 D-Day 배지, 준비물 하이라이트, 텍스트 폴백 `toPlainTextSummary()`)
- **UI 다이얼로그**: `lib/features/share_and_maps/weekly_summary_card_dialog.dart`
  - `RepaintBoundary`로 2.5x 고해상도 PNG 인포그래픽 카드 렌더링 → `NativePlatformBridge.openNativeShareSheet(text, imageBytes: pngBytes)`로 카카오톡·문자·밴드 1탭 공유 (+ 텍스트 복사 버튼)
  - 모바일(세로 리스트 7일 카드)과 태블릿/데스크톱(가로 그리드 카드) 모두 깔끔하게 렌더링되도록 반응형 레이아웃 적용
- **진입점**: [month_calendar_view.dart](file:///Users/jaehwanjung/Documents/Calendar%20app_Universal%20version/apps/calendar_app/lib/features/calendar/month_calendar_view.dart) 상단 툴바의 `[주간 카드]` 버튼

---

## 2. [기능 4] 연간 한눈에 보기 (Year-at-a-Glance) + 집중·달성 잔디 히트맵

### 2-1. 모듈 배치
- **상태 열거형 확장**: `lib/data/local/app_state.dart` — `CalendarViewMode { month, week, day, year }`
- **도메인 엔진**: `lib/domain/calendar_engine/year_overview_engine.dart` (순수 Dart)
  - 입력: `year`, `events`, `trackerProjects`
  - 출력: `YearOverviewData`
    - `dayMap` (`'yyyy-MM-dd'` → `YearDaySummary`: 일정 수, D-Day 여부, 필수 일정 여부, 장기(다일) 일정 여부, 포모도로 집중 분, 프로젝트 완료/부분달성 건수, 잔디 레벨 `0..4`)
    - 연간 통계: `totalFocusMinutes`, `longestStreakDays`, `completedDdayCount`, `activeDaysCount`
- **UI 뷰**: `lib/features/calendar/year_overview_view.dart`
  - 상단 연도 이동(`◀ 2026년 ▶`) + **12개월 미니 그리드** (폭에 따라 2/3/4/6열 자동 반응형 배치, 오늘·시험/D-Day·장기 일정 하이라이트, 월 탭 시 해당 월 `CalendarViewMode.month`로 즉시 이동)
  - 하단 **52주 집중·달성 잔디 히트맵** (가로 스크롤 가능, 날짜 칸 탭 시 해당 날짜 상세 집중 시간·완료 항목 툴팁 카드 표시) + **연간 요약 KPI 카드 3종**
- **진입점**: [month_calendar_view.dart](file:///Users/jaehwanjung/Documents/Calendar%20app_Universal%20version/apps/calendar_app/lib/features/calendar/month_calendar_view.dart) `SegmentedButton<CalendarViewMode>`에 `연간` 세그먼트 추가 (`CalendarViewMode.year`는 전체 폭 사용)
