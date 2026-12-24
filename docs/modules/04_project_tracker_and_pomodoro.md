# 모듈 04: 학습 · 루틴 프로젝트 트래커 & 포모도로 집중 타이머

> **담당 경로**: `lib/features/tracker/project_tracker_view.dart`, `lib/features/tracker/pomodoro_timer_panel.dart`, `lib/features/tracker/project_achievement_card_dialog.dart`, `lib/features/tracker/reverse_planner_sheet.dart`, `lib/domain/models/project_tracker_models.dart`, `lib/domain/calendar_engine/reverse_planner_engine.dart`

## 1. 활성화 정책
- **더보기 > `학습 · 루틴 프로젝트 트래커 탭 사용`** 토글(기본값 `false`)로 메인 네비게이션 독립 탭을 동적 ON/OFF한다.

## 2. 핵심 기능
- **범용 프로젝트 유형 (`TrackerCategory`)**: `학습·시험`, `운동·건강`, `독서·취미`, `업무·루틴` 모두 지원하며, 프로젝트별 목표일(**D-Day**), 전체 달성률(%), 보관함(`isArchived`) 및 공용 `FamilyProfile` 연동을 제공한다.
- **날짜 기준 매트릭스 UI**:
  - **좌측 고정 세로축**: 과목/행동 항목, 기간·반복요일(`매일`/`평일`/`주말`/개별 요일), 진도율(%), 연속 달성(`🔥N일`), 1탭 포모도로 시작(`▶`).
  - **우측 가로 스크롤 축**: 날짜·요일 컬럼(`7일` 또는 `14일`).
  - **3단계 체크박스**: 1탭 `☐ 미완료(0%) → ☑ 완료(100%) → △ 부분 달성(50%)` 순환, 길게 누르기 시 상태 직접 지정 및 날짜별 진행 메모 입력. 지난 미달성 칸은 코랄 테두리로 강조.
- **포모도로 집중 타이머 (`PomodoroController`) & 위젯 실시간 연동**:
  - Riverpod 전역 상태로 탭 이동 시에도 카운트다운 유지, macOS 상단 메뉴바(`⏱ mm:ss`) 및 Android 홈 화면 위젯 포모도로 배지로 실시간 송출.
  - 프리셋(`25분 기본`, `50분 수능·고3`, `15분 루틴`), 4세션 인디케이터, 세션 완료 시 OS 알림 + `TrackerDayRecord.focusMinutes` 자동 누적 + 1탭 `☑ 완료`/`△ 부분 달성` 반영.
  - 태블릿·데스크탑은 우측 도킹 패널, 모바일은 상단 미니 바 + 집중 모달 시트로 자동 전환.
- **프로젝트 성과 PNG 카드 (`project_achievement_card_dialog.dart`)**: 전체 달성률·총 누적 집중 시간·최장 연속 달성·항목별 진행률 바를 고화질 PNG 카드로 렌더링해 카톡/인스타 스토리 공유 지원.
- **D-Day 역산 플래너 (`reverse_planner_engine.dart`, `reverse_planner_sheet.dart`)**:
  - 프로젝트 탭 `[역산 플래너]`, 달력 일정 에디터(`D-Day 배지 표시` ON 시), 가정통신문 OCR 확인 시트 3곳에서 진입.
  - 기존 일정 + 활성 시간표 기반 **일별 바쁨 점수(`busyScore`)** 가중치 배분, **D-1~D-3 예비 버퍼일**, **휴식 요일 제외**(가용일 0일 시 자동 폴백), 과밀 경고, 1탭 `TrackerProject` 생성(탭 미활성화 시 자동 ON).
