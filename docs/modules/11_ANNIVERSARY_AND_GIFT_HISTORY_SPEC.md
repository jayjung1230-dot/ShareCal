# 모듈 11: 🎂 음력 기념일 · 경조사 히스토리 설계서

> **버전**: v2.0 (2026-12-06 기념일 전용 탭 · 시작 시기 기반 N주년/D-Day · 접기/펼치기 카드 · 식사/장소 메모 확장 완료)  
> **구현 파일**:
> - [anniversary_models.dart](../../apps/calendar_app/lib/domain/models/anniversary_models.dart) — 순수 Dart 모델(`AnniversaryKind`, `GiftDirection`, `GiftHistoryEntry` + `placeMealNote`) 및 `AnniversaryLedgerStats`, `AnniversaryMilestoneCalc`(만 N주년 · N일째)
> - [calendar_models.dart](../../apps/calendar_app/lib/domain/models/calendar_models.dart) — `CalendarEvent` 선택 필드(`anniversaryKind`, `anniversaryOriginDate`, `giftHistory`)
> - [app_state_controller_lifestyle.dart](../../apps/calendar_app/lib/data/local/app_state_controller_lifestyle.dart) — `addGiftHistoryEntry`(`placeMealNote` 포함), `deleteGiftHistoryEntry`
> - [app_state_controller_shift.dart](../../apps/calendar_app/lib/data/local/app_state_controller_shift.dart) — `setEnableAnniversaryTab` (선택형 독립 탭 토글)
> - [anniversary_tab_view.dart](../../apps/calendar_app/lib/features/anniversary/anniversary_tab_view.dart) — **🎂 기념일 전용 탭** (기본 OFF → 더보기에서 ON): D-Day 오름차순 정렬, `N주년 · N일째` 배지, **카드 접기/펼치기(Collapsible)**, 연도별 식사·장소·선물 추억 타임라인, `+ 새 기념일` / `+ 올해 기록 추가` / `🛍 쇼핑에 선물 추가` / `일정 수정`
> - [event_editor_dialog.dart](../../apps/calendar_app/lib/features/calendar/event_editor_dialog.dart) — `🎂 기념일·경조사` 칩, 분류 선택, **시작 시기(`anniversaryOriginDate`) 피커**, `🔔 D-7 준비 알림` 1탭 추가, 인라인 기록 관리
> - [month_calendar_view.dart](../../apps/calendar_app/lib/features/calendar/month_calendar_view.dart) — 선택일 상세 패널 히스토리 박스 + `+ 기록 추가` + `🛍 쇼핑에 선물 추가` 1탭 연동
> - [anniversary_report_card.dart](../../apps/calendar_app/lib/features/settings/anniversary_report_card.dart) — 공용 `showAddGiftHistoryDialog`(`🍽 식사 · 장소` 입력 포함) + 더보기 탭 다가오는 기념일 TOP 3 카드 + 전체 경조사 장부 모달
> - [universal_search_dialog.dart](../../apps/calendar_app/lib/features/search/universal_search_dialog.dart) — `경조사` 배지 통합 검색

## 핵심 설계 원칙
1. **선택형 독립 탭 + 달력 통합 병행**: 기본 OFF인 `🎂 기념일 전용 탭`을 더보기에서 켜면 기념일만 따로 모아 접었다 펼치며 추억을 관리할 수 있고, 탭을 꺼도 달력 상세·더보기 요약 카드·통합 검색에서 동일하게 동작.
2. **동기화·백업·음력·D-Day 자동 상속**: `CalendarEvent` 확장 구조로 Google Drive LWW, JSON 백업 v4, Undo, 음력 매년 반복(`CalendarLayoutEngine.expandRecurringEventsForRange`)이 별도 테이블 없이 자동 동작.
3. **프라이버시 격리**: 주간 가족 공유 카드(`WeeklySummaryCardEngine`) 및 `.ics` 내보내기(`IcsService`)에는 금액·선물·식사 히스토리를 절대 노출하지 않음.
