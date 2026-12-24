# 모듈 01: 통합 달력 · 마감일 할 일(To-Do) · 스마트 공유

> **담당 경로**: `lib/features/calendar/`, `lib/features/todo/`, `lib/features/share_and_maps/`, `lib/domain/calendar_engine/`

## 1. 책임 범위
- **통합 달력 (`month_calendar_view.dart`)**: 월간(5~6주 동적 계산)·주간·일간 뷰, 멀티데이 연속 바(`spanning_layout.dart`), RRULE 반복 및 한국 공휴일/음력, 필수 일정(`Must-Keep`) 및 10종 벡터 스티커.
- **타 모듈 연계 표시**:
  - **시간표 겹쳐보기**: `enableTimetableTab && showTimetableOnCalendar`가 ON이면 선택일 상세 패널 상단에 해당 요일의 활성 시간표를 자동 표시.
  - **프로젝트 목표일(D-Day) 자동 뱃지**: `enableTrackerTab`이 ON이면 보관되지 않은 프로젝트의 목표일(`targetDate ?? endDate`)에 해당하는 달력 날짜 셀 및 상세 패널에 `🎯 프로젝트명` 뱃지를 자동 표시.
- **일정·할 일 에디터 (`event_editor_dialog.dart`)**: Google Calendar 표준 필드, AI 텍스트 자동 추출(`ai_extractor_service.dart`), 충돌 감지 및 `initialTitle`/`initialStartTime`/`initialEndTime`/`initialDescription` 사전 입력 지원(시간표의 가족 모임 잡기·준비물 To-Do 연동).
- **마감일 할 일 (`todo_view.dart`)**:
  - 필수 항목 최상단 정렬, 우측 상단 **공유·수정·삭제** 아이콘, 스와이프 삭제(`SwipeToDeleteWrapper`), 정밀 OS 미리 알림(`reminder_scheduler.dart`).
  - **반복 할 일 (`DAILY` / `WEEKLY` / `MONTHLY`) & 자동 이월**: 완료 시 다음 주기 할 일을 자동 생성(1월 31일→2월 28일 말일 클램프 포함), 앱 실행 시 미완료 지난 할 일을 오늘로 자동 이월(`rolloverOverdueTodos`).
  - **사회 초년생 고정 지출 · 구독 리마인더**: 예정 금액(`amountWon`) 입력·반복 승계, 1탭 고정비 프리셋(`월세·통신비·카드결제·OTT·적금`) 및 예정 고정비 합계 표시.
- **`.ics` 표준 호환 (`ics_and_backup_service.dart`)**: RFC 5545 `VCALENDAR` 내보내기 및 가져오기 지원.
- **스마트 공유 & 4대 지도 (`smart_share_sheet.dart`, `map_selector_dialog.dart`)**: 고화질 PNG 카드 공유, Google 캘린더 1탭 추가 링크(`action=TEMPLATE`), 7대 SNS 타깃 공유, 다회차 예약 공유.

## 2. 의존성 규칙
- 순수 도메인 모델(`calendar_models.dart`, `timetable_models.dart`, `project_tracker_models.dart`)과 `appStateProvider`를 단방향으로 구독한다.
- 타 기능 모듈(`timetable`, `tracker`, `shared`)을 역참조하지 않는다.
