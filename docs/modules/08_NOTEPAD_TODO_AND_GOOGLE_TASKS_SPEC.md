# Module 08: 할 일 포스트잇 메모 보드 & Google Drive + Google Tasks 하이브리드 연동 설계서

> **설계 목표**: 별도 메모장 탭을 늘리지 않고 기존 **`할 일` 탭을 포스트잇 메모장처럼** 쓰게 하면서, **Google Drive `appDataFolder`(전체 속성 LWW) + Google Tasks API v1(구글 캘린더 우측 사이드바 양방향 동기화)**의 하이브리드 무서버 동기화를 구현합니다.
> **정책·비용 검증**: `https://www.googleapis.com/auth/tasks`는 Google OAuth **Sensitive(민감)** 등급(Restricted 아님)이므로 **유료 CASA 보안 감사 비용 0원 · 개발자 서버비 0원** 원칙을 100% 유지합니다.

---

## 1. 하이브리드 동기화 아키텍처 (Zero-Server Dual-Sync)

Google Tasks API는 `제목(title)`, `긴 메모 본문(notes)`, `마감일(due — 선택/없음 가능)`, `완료 여부(status)`를 공식 지원하지만 **포스트잇 색지·📌 상단 고정·미리 알림·반복·고정비** 속성은 지원하지 않습니다. 따라서 **두 Google 서비스를 역할 분담**하여 데이터 손실 0%와 구글 웹/앱 호환성을 동시에 달성합니다.

```mermaid
flowchart TD
    subgraph Client["ShareCal 클라이언트 (단방향 5계층 유지)"]
        UI["TodoTabView\n☰ 리스트 ↔ ⊞ 2열 포스트잇 메모 보드\n+ 0.5초 빠른 메모 입력 바\n+ 종이 노트 에디터"]
        MODEL["TodoItem (domain/models)\n+ isFreeMemo (기한 없는 자유 메모)\n+ isPinned (📌 상단 고정)\n+ noteColorValue (색지 6종)\n+ googleTaskId (Tasks 매핑 ID)"]
        CTRL["AppStateNotifier + AppStatePersistence\n로컬 즉시 저장 (오프라인 100% 동작)"]
    end

    subgraph GoogleCloud["사용자 본인 개인 Google 클라우드 (서버비 0원)"]
        DRIVE["Google Drive appDataFolder\n(drive.appdata · LWW 전체 백업)\n색지 · 📌 고정 · 알림 · 반복 · 고정비 포함"]
        TASKS["Google Tasks API v1\n(tasks · @default 목록 양방향 동기화)\n제목 · 본문(notes) · 마감일(선택) · 완료상태"]
    end

    UI <--> CTRL
    CTRL --> MODEL
    CTRL <-->|"1차: 전체 속성 LWW 병합"| DRIVE
    CTRL <-->|"2차: 웹/구글캘린더 가시성 동기화"| TASKS
```

---

## 2. 도메인 모델 확장 (`lib/domain/models/calendar_models.dart`)

기존 `TodoItem`에 **100% 하위 호환되는 4개 선택 필드**만 추가합니다. (기존 저장 데이터/백업 JSON은 기본값으로 자동 마이그레이션)

| 필드명 | 타입 | 기본값 | 용도 |
| :--- | :---: | :---: | :--- |
| `isFreeMemo` | `bool` | `false` | `true`면 기한 없는 **자유 메모**(달력 셀에는 표시하지 않아 달력 깔끔 유지, 메모 보드·Google Tasks에는 표시). `📅 마감일 붙이기` 1탭 시 `false`로 승격 |
| `isPinned` | `bool` | `false` | `true`면 리스트·메모 보드 최상단에 📌 고정 |
| `noteColorValue` | `int?` | `null` | 파스텔 색지 6종 (`노랑 #FEF9C3`, `민트 #DCFCE7`, `스카이 #E0F2FE`, `라벤더 #F3E8FF`, `피치 #FFEDD5`, `기본 화이트 null`) |
| `googleTaskId` | `String?` | `null` | Google Tasks API `@default` 목록 항목 ID 매핑 (중복 생성 방지) |

---

## 3. Google OAuth & Google Tasks API v1 클라이언트 설계

### 3-1. OAuth 스코프 확장 (`lib/data/google_cloud/google_oauth_service.dart`)
- 기존 `defaultScopes`에 `https://www.googleapis.com/auth/tasks` 추가:
  ```text
  openid email profile
  https://www.googleapis.com/auth/drive.appdata
  https://www.googleapis.com/auth/calendar
  https://www.googleapis.com/auth/tasks
  ```
- **기존 로그인 사용자 대응**: 이미 Google 계정이 연결된 사용자가 `tasks` 스코프 없이 토큰을 보유한 경우, `GoogleTasksApiClient`가 `HTTP 403 insufficientPermissions`를 감지하면 크래시 없이 조용히 건너뛰고 설정 화면에 *"Google Tasks 연동을 위해 계정 재연결 필요"* 안내 배너만 표시.

### 3-2. 신규 데이터 클라이언트 (`lib/data/google_cloud/google_tasks_api_client.dart`)
- **엔드포인트**: `https://tasks.googleapis.com/tasks/v1/lists/@default/tasks`
- **양방향 LWW 병합 규칙**:
  1. **Pull (`GET /lists/@default/tasks?showCompleted=true&showHidden=true&maxResults=100`)**:
     - `googleTaskId` 일치 항목 탐색 → 원격 `updated` (RFC3339 UTC ms) > 로컬 `updatedAtMs`일 때만 `title`, `memo`(`notes`), `isCompleted`(`status == 'completed'`), `isFreeMemo`(`due == null`), `dueDate`(`due` 날짜부) 갱신.
     - 로컬에 없는 원격 항목은 신규 `TodoItem`으로 추가 (`due == null`이면 자동으로 `isFreeMemo: true` 자유 메모로 생성!).
     - **중요 보호 규칙**: Google Tasks API의 `due` 필드는 날짜(`YYYY-MM-DDT00:00:00.000Z`)만 저장하고 시각(HH:mm)을 버립니다. 따라서 원격 날짜가 로컬 날짜와 같으면 로컬의 `dueTime`, `reminders`, `noteColorValue`, `isPinned`를 절대 덮어쓰지 않고 보존합니다.
  2. **Push (`POST` 신규 / `PATCH` 수정 / `DELETE` 삭제)**:
     - 로컬에서 `updatedAtMs`가 더 최신이거나 `googleTaskId == null`인 항목을 Google Tasks로 반영 후 반환된 `id`를 `googleTaskId`에 저장.
     - `isFreeMemo == true`인 항목은 `due: null`로 전송 → Google 캘린더 우측 Tasks 사이드바에도 깔끔하게 **기한 없는 메모**로 표시됨.

---

## 4. UI / UX 상세 설계 (`lib/features/todo/`)

### 4-1. `TodoTabView` 확장
- **상단 UI 단순화 (360dp 소형 폰 대응)**: `할 일 | 🛍 쇼핑` 세그먼트와 겹치지 않도록 **`☰ 리스트 ↔ ⊞ 메모 보드` 전환은 AppBar 우측의 컴팩트 1탭 아이콘 버튼**으로 배치 (보기 모드 로컬 영속화).
- 상단에 **0.5초 빠른 메모 입력 바 (`✏️ 메모나 할 일 빠르게 적기...`)** 배치:
  - 탭 시 복잡한 모달 대신 **종이 노트 스타일 `QuickNoteEditorSheet`** 오픈.
  - 기본은 `📝 자유 메모 (마감일 없음)` 상태 → 제목과 자유 본문만 쓰고 즉시 저장, 필요 시 하단 툴바에서 `📅 마감일 붙이기` / `🎨 색지 6종` / `📌 상단 고정` 1탭 토글.
- **2열 포스트잇 보드 (`⊞ 메모 보드`)**:
  - 모바일 2열 · 태블릿/데스크톱 3~4열 반응형 2단 컬럼(Masonry 스타일) 배치.
  - 상단 필터 칩: `전체` · `📌 고정` · `📅 마감일 있음` · `📝 자유 메모`.
  - 카드에 색지 배경, 📌 고정 표시, 마감일(또는 `자유 메모`) 배지, 제목 + 본문 최대 5줄 미리보기 표시.

### 4-2. 기존 기능과의 유기적 연결
- **달력 뷰 (`visibleTodos`)**: `isFreeMemo == true` 항목은 달력 날짜 셀에서 자동 제외해 달력이 지저분해지지 않도록 보호.
- **Android 가정통신문 OCR (`QuickCaptureConfirmSheet`)**: `hasExplicitDate == false`(예: 성취평가 분할점수 안내) 공지를 저장할 때 자동으로 **`isFreeMemo: true` + 노란 색지(`#FEF9C3`)**로 저장해 메모 보드에서 바로 꺼내 볼 수 있게 연결.
- **통합 검색 (`⌘K`)**: 자유 메모의 제목과 본문 전체를 100% 온디바이스 검색 대상에 포함.

---

## 5. 엣지 케이스 및 검증 체크리스트

| 엣지 케이스 | 방어 설계 |
| :--- | :--- |
| Google Tasks `due` 시각 손실 | 원격 `due` 날짜가 로컬 `dueDateOnly`와 동일하면 로컬 `dueTime`·`reminders` 보존 |
| 기존 사용자 `tasks` 스코프 미보유 (`403`) | 예외 삼킴 후 Drive LWW만 정상 완료 + 설정에 재연결 안내 표시 |
| 오프라인 상태에서 메모 작성/수정 | 로컬 `SharedPreferences` 즉시 저장 → 온라인 복귀 시 `updatedAtMs` 기준 LWW 자동 동기화 |
| 소형 화면(360dp + 1.3x 큰 글씨) 2열 포스트잇 | 카드 내부 `maxLines` + `TextOverflow.ellipsis` + 툴바 `Wrap` 적용 및 `ui_overflow_test.dart` 검증 |
| 계층 구조 준수 | `GoogleTasksApiClient`는 `data/google_cloud/`에 배치 → **계층 위반 0건 · 순환 참조 0건** 유지 |
