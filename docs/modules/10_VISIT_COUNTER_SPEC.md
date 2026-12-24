# Module 10: 자주 가는 공간 1탭 방문 카운터 & 주/월/연 통계 그래프 설계서

> **설계 원칙**: 영수증 금액 입력 없이 `1탭 = +1 / 길게 = -1`로 하루 다회 방문을 0.5초 기록 · 선택적 1회 평균 예상 단가로 월·주·연 추정 소비 자동 계산 · 더보기 ON/OFF(기본 `OFF`) · Google Drive `appDataFolder` LWW 동기화
> **담당 경로**: `lib/domain/models/visit_counter_models.dart`, `lib/features/calendar/visit_counter_strip.dart`, `lib/features/settings/visit_counter_report_card.dart`, `lib/features/share_and_maps/visit_counter_share_dialog.dart`

---

## 1. 데이터 모델 (`lib/domain/models/visit_counter_models.dart`, 순수 Dart)
- **`VisitPlaceCounter`**:
  - `id` (`String`), `name` (`String`), `emoji` (`String`), `colorValue` (`int`)
  - `estimatedUnitWon` (`int`, 기본 `0` — 선택적 1회 평균 예상 금액, `0`이면 횟수 전용)
  - `dailyCounts` (`Map<String, int>`, key: `'yyyy-MM-dd'`, 하루 다회 `1, 2, 3...` 지원)
  - `updatedAtMs` (`int`), `isDeleted` (`bool`)
- 기본 프리셋 4종: `☕ 커피숍 (5,000원)`, `🍽 외식 (15,000원)`, `🏪 편의점 (6,000원)`, `🏋️ 운동 (0원·횟수 전용)` + 사용자 커스텀 공간 추가/편집/삭제.

---

## 2. 주간 · 월간 · 연간 통계 및 그래프 옵션 (`VisitStatsPeriod`)
- **기간 전환 (`주간 | 월간 | 연간`)**:
  - **주간 (`week`)**: 이번 주(월~일) 7일 버킷 집계 + 주간 합계/추정 소비
  - **월간 (`month`)**: 이번 달 1~5주차 버킷 집계 + 지난달 대비 증감(`▲/▼`) + 월간 추정 소비
  - **연간 (`year`)**: 올해 1월~12월 12개 버킷 집계 + 연간 총 방문 횟수/추정 소비
- **그래프 모드 전환 (`가로 바` ↔ `추이 막대 그래프`)**:
  - **가로 바 그래프**: 공간별 방문 횟수·비중·추정 소비를 한눈에 비교
  - **기간 추이 세로 막대 그래프**: 선택한 기간(`월~일` / `1~5주` / `1~12월`)의 방문 추이를 순수 Flutter 경량 막대 차트로 시각화 (외부 차트 의존성 0개)

---

## 3. UI 배치 · 공유 카드 & LWW 동기화
- **더보기 → `방문 카운터 사용`** 스위치 (기본 `OFF`).
- 활성화 시 **달력 상단 퀵 바 (`VisitCounterStrip`)** 표시 (`탭 +1 · 길게 -1` + Undo 스낵바 + `공유` 칩), **더보기 → 통합 리포트**에 `VisitCounterReportCard`(주/월/연 `toolbarSegmented` 전환 + 가로바/추이그래프 + `Icons.share_rounded` 공유 버튼) 자동 노출.
- **방문 횟수 공유 카드 (`visit_counter_share_dialog.dart`)**: 주간·월간·연간 전환, **추정 금액 포함 ON/OFF**(기본 OFF), 텍스트 복사(`VisitCounterStatsEngine.buildPlainTextShareSummary`) 및 2.5x PNG 에디토리얼 카드 공유 지원.
- **Google Drive `appDataFolder` LWW**: `visitCounters` 목록을 `updatedAtMs` 기준으로 전 기기 양방향 병합.
