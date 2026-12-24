# 모듈 03: 학교 · 가족 시간표 (School & Family Timetable)

> **담당 경로**: `lib/features/timetable/timetable_view.dart`, `lib/features/timetable/neis_import_sheet.dart`, `lib/data/neis/neis_timetable_client.dart`, `lib/domain/models/timetable_models.dart`

## 1. 활성화 정책
- **더보기 > `학교 · 가족 시간표 탭 사용`** 토글(기본값 `false`)로 메인 네비게이션 독립 탭을 동적 ON/OFF한다.

## 2. 핵심 기능
- **대한민국 표준 학교급 프리셋 (`SchoolLevel`)**: 초등(40분), 중등(45분), 고등(50분), 대학(50분 교시제 / 75분 블록제) + 1교시 시작 시각·교시 수·점심시간 커스터마이징.
- **2단 아카이브 (`FamilyProfile × 학기 드롭다운`)**: 정규 학기·계절학기·방학 특강을 프로필별로 영구 보관하며, **이전 학기 복제(`cloneTimetable`)** 지원.
- **다자녀 부모 모드 (`전체 한눈에 보기`)**:
  - **나란히 보기**: 오늘의 하교·학원·준비물 요약 카드 + 모바일 요일별 병렬 / 태블릿·데스크탑 주간 병렬.
  - **겹쳐 보기 · 빈 시간 찾기 (`TimetableFreeSlotEngine`)**: 선택된 자녀들의 시간표를 09:00~20:00 단일 그리드에 중첩하고, 모두가 비어 있는 구간(`>= 60/90/120분`)을 강조해 **`[+ 가족 모임 잡기]`** 원탭 일정 등록 연결.
- **NEIS 실시간 학교 시간표 불러오기 (`neis_import_sheet.dart`)**: `open.neis.go.kr` 무료 개인 키 발급 링크 + 키 보안 저장 + 학교명 검색 → 학년/반 선택 → 이번 주 정규 수업 실시간 자동 입력(기존 방과후·학원 유지).
- **차별화 기능**: 과목 셀 탭 → 준비물·숙제 To-Do 1탭 등록, 달력 겹쳐보기 토글, 1탭 PNG 공유, 최초 빈 화면 1탭 **고3·중2 예시 시간표** 불러오기.
