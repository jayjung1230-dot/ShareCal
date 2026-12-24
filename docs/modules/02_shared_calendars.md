# 모듈 02: 가족 · 팀 공동 달력 (Shared Calendars)

> **담당 경로**: `lib/features/shared/shared_calendars_view.dart`, `lib/data/google_cloud/google_calendar_api_client.dart`

## 1. 책임 범위
- 가족·커플·팀 단위 공동 달력 생성·수정·삭제 및 멤버 초대/권한 관리(`owner`, `writer`, `reader`).
- Google 연동 시 Google Calendar API v3 ACL(`/calendars/{id}/acl`)과 자동 동기화하며, 오프라인/로컬 모드에서도 100% 정상 동작.
- 공동 달력 상세 화면(`SharedCalendarDetailPage`)에서 일정 추가, 스마트 공유, 멤버 관리 제공.

## 2. 타 모듈 연계
- 시간표 탭의 **`[+ 가족 모임 잡기]`** 버튼이 `cal_shared_family` 공동 달력을 기본 대상 달력으로 자동 지정한다.
- 태블릿 세로 모드에서는 풀폭 1단 카드로 렌더링해 한글 제목 잘림을 방지한다.
