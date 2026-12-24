# 유니버설 스마트 캘린더 앱 시스템 설계도 (ARCHITECTURE)

> **기반 문서**: [PRD.md](./PRD.md) (v2.4) · [DESIGN_AND_FEATURE_SPEC.md](./DESIGN_AND_FEATURE_SPEC.md) (v2.9)  
> **문서 버전**: v4.9 (Google 공동 달력 일정 양방향 Push/Pull 및 초대 달력 자동 발견 완성 · 월급제/시급제 주휴수당 월 경계 보강 · 70개 파일 40개 테스트 0-위반)  
> **작성일**: 2026-12-06  
> **모듈별 상세 설계서**: [01 달력·할일](./docs/modules/01_calendar_and_todo.md) · [02 공동 달력](./docs/modules/02_shared_calendars.md) · [03 학교·가족 시간표](./docs/modules/03_timetable.md) · [04 프로젝트·포모도로·역산 플래너](./docs/modules/04_project_tracker_and_pomodoro.md) · [05 프로필·검색·리포트·동기화·위젯](./docs/modules/05_profile_search_reports_sync.md) · [06 Android 공유·ML Kit OCR](./docs/modules/06_MOBILE_SHARE_CAPTURE_SPEC.md) · [07 주간 요약 카드·연간 히트맵](./docs/modules/07_WEEKLY_CARD_AND_YEAR_HEATMAP_SPEC.md) · [08 포스트잇 메모 보드·Google Tasks](./docs/modules/08_NOTEPAD_TODO_AND_GOOGLE_TASKS_SPEC.md) · [09 쇼핑 리스트·주차 합계](./docs/modules/09_SHOPPING_LIST_SPEC.md) · [10 방문 카운터·통계](./docs/modules/10_VISIT_COUNTER_SPEC.md) · [11 기념일·경조사 히스토리](./docs/modules/11_ANNIVERSARY_AND_GIFT_HISTORY_SPEC.md) · [12 교대·유연 근무표](./docs/modules/12_SHIFT_SCHEDULE_SPEC.md) · [향후 백로그](./docs/FUTURE_BACKLOG.md)  
> **핵심 아키텍처 원칙**: **개발자 서버비 0원 · 인증 심사비 0원 · 수동 설정 0회** — ① 기기 OS 달력(`EventKit`/`CalendarContract`) 0초 자동 연동(방식 1) + ② 클라이언트 직접 원탭 Google OAuth 2.0(`google_sign_in`/PKCE) 기반 개인 Google 클라우드(`Google Calendar` + `Google Drive appDataFolder`) LWW 동기화(방식 2) + ③ 100% 온디바이스 추천·알림·한국어 NLP 엔진

---

## 1. 핵심 설계 결정 및 안전장치 (6대 아키텍처 포인트)

| # | 핵심 과제 | 무서버(Zero-Server) · 무비용(Zero-Cost) 설계 해결책 |
| :--- | :--- | :--- |
| **1** | **서버비 0원으로 6대 기기(폰·태블릿·PC) 동기화** | **방식 1(기기 OS 달력 브릿지)**로 폰·Mac의 기존 달력을 0초 만에 즉시 표시하고, **방식 2(클라이언트 직접 Google OAuth)**로 Google Calendar 및 **Google Drive `appDataFolder`(무료 15GB 개인 공간)**에 To-Do·카테고리·도장·설정을 직접 동기화하여 개발자 DB/트래픽 비용 **영구 0원** 달성 |
| **2** | **사용자 편의성 극대화 (토큰/이메일 수동 입력 0회)** | 수동 토큰·이메일 입력창 대신 **`[Google로 계속하기]` 원탭 OAuth 2.0(네이티브 계정 피커 + 데스크탑 Loopback PKCE)**을 적용. 로그인 즉시 ID 토큰에서 이메일을 자동 추출해 중복 달력을 숨기고, OS 보안 저장소(Keychain/Keystore)에서 토큰을 무음 자동 갱신(Silent Refresh) |
| **3** | **Google 보안 심사비(CASA 유료 감사) 0원 유지** | 토큰을 개발자 서버로 절대 전송하지 않는 **100% 온디바이스 클라이언트 OAuth 구조**를 채택하고, 앱 고유 데이터 동기화에는 Google의 비민감 권장 권한인 **`drive.appdata`(앱 전용 숨김 폴더 한정)**를 우선 사용하여 서버형 앱에 부과되는 유료 보안 감사(CASA) 비용을 원천 회피 |
| **4** | **마지막 입력 시간 기준(LWW) 충돌 및 덮어쓰기 방지** | 파일 통째 덮어쓰기 대신 **개별 레코드 단위 `updated_at_ms`(UTC 밀리초)** + 소프트 삭제 표식(`is_deleted`)으로 병합하여, 서로 다른 일정은 모두 보존하고 동일 항목 충돌 시에만 마지막 입력본 채택 |
| **5** | **사용자 조작 실수 및 잘못된 동기화 복구** | 모든 변경 직전 스냅샷을 로컬 `undo_stack`에 기록 → **즉시 `[Undo · 되돌리기]` 5초 캡슐 + `Cmd/Ctrl+Z`** 제공(더보기 내 영구 복원함 UI는 제거해 화면 단순화). 복원 시 현재 시각으로 `updated_at_ms`를 갱신해 전 기기에 복원본 전파 |
| **6** | **AI 및 공유 카드 운영비 0원 보장** | ① 기본 일정 추출·반복 추천·통합 검색은 **100% 온디바이스 한국어 NLP/인덱스 엔진(비용 0원)**으로 처리하고, ② 고도화 AI만 무상태 Cloudflare Worker 무료 티어(일 10만 요청 무료)로 중계하며, ③ 공유 카드는 실제 PNG 렌더링 + 무상태 URL 방식으로 DB 비용 0원 유지 |
| **7** | **선택형 모듈 아키텍처 (시간표 · 근무표 · 기념일 · 프로젝트 트래커)** | 일반 사용자에게 불필요한 복잡도를 주지 않도록 `학교·가족 시간표`, `교대·유연 근무표`, `기념일 전용 탭`, `학습·루틴 프로젝트 트래커(+포모도로·D-Day 역산 플래너)`는 **더보기에서 ON/OFF하는 독립 모듈**로 분리하고, 공용 `FamilyProfile` + Google Drive `appDataFolder` LWW 동기화로 전 기기 일관성 보장 |
| **8** | **엄격한 5계층 단방향 모듈화 & 자동 하이브리드 동기화** | 총 **70개 Dart 파일 · 계층 위반 0건 · 순환 참조 0건 · 39개 단위/오버플로우/대비 테스트 통과** 준수 (`ReminderNotificationGateway` DIP, `AppStateNotifier` 6개 도메인 `part`/`mixin` 분리: `core`·`sync`·`timetable`·`tracker`·`lifestyle`·`shift`). Google OAuth(Android `GOOGLE_ANDROID_CLIENT_ID` 자동 분기 · 12초 HTTP 타임아웃) 연결 시 **5초 디바운스 자동 백그라운드 동기화 + 앱 복귀(30초 쿨다운) 자동 동기화**, **Google Tasks → Google Drive LWW 순차 병합**(`ek_ev_` OS 이벤트 중복 업로드 차단 · 오류 시 로컬 데이터 100% 보존), 백업 Schema v4/ICS 복원 후 알림 자동 재동기화, Android ML Kit 한국어 오프라인 OCR 및 홈 위젯 3종 내장 |

---

## 2. 전체 무서버(Zero-Server) 시스템 아키텍처

```mermaid
flowchart TD
    subgraph Client["유니버설 클라이언트 앱 (Flutter: iOS 16+ / iPadOS / Android 11+ / macOS / Windows)"]
        UI["반응형 UI & 입력 어댑터<br/>(1/2/3단 뷰 · 점선 추천 카드 · 스마트 자동완성)"]
        Undo["Undo / 복원 매니저<br/>(스낵바 · Cmd/Ctrl+Z · 30일 스냅샷)"]
        Suggest["온디바이스 반복·추천 엔진<br/>(패턴 감지 · 5대 Decay · 빈시간 할일 매칭)"]
        Remind["정밀 미리 알림 스케줄러<br/>(다중 예약 · 수정/완료/삭제 시 즉시 취소)"]
        LocalDB["온디바이스 메인 DB<br/>(로컬 영속 저장소 — 오프라인 100% 동작)"]
        LWW["LWW 동기화 엔진<br/>(항목별 updated_at_ms 병합 & 중복 제거)"]
        Bridges["플랫폼 브릿지 계층<br/>(EventKit / CalendarContract / 공유시트 / UNUserNotificationCenter / NotificationManager)"]
    end

    subgraph UserCloud["사용자 본인의 개인 Google 클라우드 (개발자 서버비 0원)"]
        GCal["Google Calendar API v3<br/>(개인 일정 & Google 공유 기반 공동 달력)"]
        GDrive["Google Drive appDataFolder<br/>(앱 전용 숨김 폴더: To-Do · 카테고리 · 도장 · 설정 JSON)"]
        GDriveFiles["Google Drive 앱 폴더<br/>(프로 전용: 사진 · 영수증 · PDF 첨부파일)"]
    end

    subgraph StatelessEdge["데이터 미저장 초경량 무료 엣지 (Cloudflare 무료 티어)"]
        AIProxy["Stateless AI Gatekeeper Worker<br/>(API 키 보호 전용 · 데이터 저장 안 함)"]
        StaticCard["무서버 정적 공유 웹 카드 (Cloudflare Pages)<br/>(URL 내장 데이터 복호화 · 복사 · .ics · 4대 지도)"]
    end

    subgraph Monetization["수익화 & 외부 앱 연동"]
        Gemini["Gemini Flash API"]
        Ads["Google AdMob<br/>(모바일 무료 배너 & 충전 보상형 광고)"]
        Sub["RevenueCat (iOS/Android/macOS)<br/>& LemonSqueezy/Stripe 라이선스 (Windows)"]
        Maps["4대 지도 URL Scheme<br/>(Google · Apple · Kakao · Naver)"]
    end

    UI <--> Undo <--> LocalDB
    LocalDB --> Suggest --> UI
    LocalDB --> Remind --> Bridges
    LocalDB <--> LWW
    LWW <--> Bridges
    LWW <--> GCal
    LWW <--> GDrive
    UI --> GDriveFiles
    UI --> AIProxy --> Gemini
    UI --> StaticCard
    StaticCard --> Maps
    UI --> Maps
    UI --> Ads
    UI --> Sub
```

---

## 3. 온디바이스 DB 스키마 및 개인 클라우드 동기화 구조

모든 데이터는 기기 내부 **SQLite(`Drift`)**가 1차 저장소이며, Google 계정이 연결된 경우에만 백그라운드에서 개인 Google 클라우드와 병합합니다.

```mermaid
erDiagram
    CALENDARS ||--o{ EVENTS : contains
    CALENDARS ||--o{ TODOS : contains
    CATEGORIES ||--o{ EVENTS : classifies
    CATEGORIES ||--o{ TODOS : classifies
    EVENTS ||--o{ SCHEDULED_SHARES : schedules
    UNDO_LOGS }o--|| EVENTS : snapshots
    UNDO_LOGS }o--|| TODOS : snapshots

    CALENDARS {
        string id PK
        string name
        string source_type "local_only | google_primary | google_shared | apple_eventkit | android_contract"
        string account_email "중복 달력 자동 감지용 이메일"
        string color_hex
        boolean is_visible
        int updated_at_ms "UTC 밀리초 (LWW 기준)"
    }

    CATEGORIES {
        string id PK
        string name
        string color_hex
        string icon_name
        int google_color_id "1~11 매핑"
        int updated_at_ms
        boolean is_deleted "LWW 삭제 전파용 Tombstone"
    }

    EVENTS {
        string id PK
        string calendar_id FK
        string category_id FK
        string title
        boolean is_all_day
        int start_at_ms
        int end_at_ms
        string timezone
        string rrule "Google 표준 반복 규칙"
        boolean is_lunar
        int lunar_month
        int lunar_day
        boolean is_leap_month
        string location_name "4대 지도 연결 주소/상호"
        string description
        string conference_url
        string attendees_json
        string reminders_json "무료 2개 / 프로 5개"
        string attachments_json "개인 Google Drive 파일 링크 배열"
        string visibility "default | public | private"
        string transparency "opaque | transparent"
        boolean show_dday
        string external_event_id "Google/EventKit/Android 매핑 ID"
        int updated_at_ms "마지막 입력 시각 (LWW 기준)"
        boolean is_deleted
    }

    TODOS {
        string id PK
        string calendar_id FK
        string category_id FK
        string title
        string memo
        string due_date "YYYY-MM-DD (달력 표시 기준)"
        string due_time "HH:mm (선택)"
        boolean auto_rollover
        string reminders_json "미리 알림 설정 배열"
        boolean is_completed
        int completed_at_ms
        string google_task_id "선택 연동 ID"
        int updated_at_ms "마지막 입력 시각 (LWW 기준)"
        boolean is_deleted
    }

    TEMPLATES {
        string id PK
        string name "일정 도장 이름"
        string item_type "event | todo"
        string payload_json
        int updated_at_ms
        boolean is_deleted
    }

    SCHEDULED_SHARES {
        string id PK
        string item_id FK "일정 또는 할 일 ID"
        int trigger_at_ms "예약 공유 알람 시각 (복수 회차 등록 가능)"
        string label "예: D-7 1차 공유 | D-1 리마인드 | 당일 2시간 전"
        string custom_message "회차별 맞춤 리마인드 인사말"
        string recipients_json "복수 수신 대상 배열 [{name, channel: kakao|sms|line|os, phone_or_memo, sent: bool}]"
        string status "pending | sent | skipped"
        int updated_at_ms "LWW 동기화 기준"
        boolean is_deleted
    }

    UNDO_LOGS {
        int seq PK "자동 증가 시퀀스"
        string action_type "create | update | move | complete | delete | batch_ai"
        string target_table "events | todos | categories | templates"
        string target_ids_json "영향받은 항목 ID 목록"
        string before_snapshot_json "변경 직전 전체 레코드 JSON"
        string after_snapshot_json "변경 직후 전체 레코드 JSON (Redo용)"
        int created_at_ms "30일 경과 시 자동 정리"
    }
```

---

## 4. 핵심 엔진 동작 명세

### 4.1 마지막 입력 시간 기준(LWW) 무서버 동기화 엔진
Google 계정이 연결된 기기들이 서버 없이 데이터 정합성을 유지하는 절차입니다.

```mermaid
sequenceDiagram
    participant DeviceA as 내 아이폰 (로컬 DB)
    participant Drive as 내 Google Drive (appDataFolder)
    participant GCal as 내 Google Calendar
    participant DeviceB as 내 PC 데스크탑 (로컬 DB)

    Note over DeviceA: 사용자가 할 일 수정 (11:20:05 UTC)
    DeviceA->>DeviceA: Undo 스냅샷 저장 후 updated_at_ms = 11:20:05 기록
    DeviceA->>Drive: sync_state.json 읽기 → 항목별 updated_at_ms 비교 병합 후 업로드
    DeviceA->>GCal: 일정 변경분 Google Calendar API 반영

    Note over DeviceB: PC 앱 실행 또는 주기적 동기화
    DeviceB->>Drive: sync_state.json 다운로드
    DeviceB->>DeviceB: 항목별 비교: 원격(11:20:05) > 로컬(10:00:00) → 원격 값 채택!
    DeviceB->>GCal: syncToken 증분 일정 동기화
```

* **시계 오차 보정**: 기기 시스템 시간이 수동으로 잘못 맞춰져 있을 경우를 대비해, Google API 응답 헤더의 서버 표준시(`Date` 헤더)와 기기 시간의 오프셋을 계산해 정확한 UTC `updated_at_ms`를 기록합니다.
* **삭제 전파 (`Tombstone`)**: 항목을 지울 때 DB에서 즉시 행을 없애면 다른 기기에서 다시 살아날 수 있으므로, `is_deleted = true`와 삭제 시점의 `updated_at_ms`를 기록해 모든 기기에 삭제를 전파한 뒤 30일 후 영구 정리합니다.

### 4.2 Undo(실행 취소) & 복원 엔진 설계
1. **모든 쓰기 작업의 트랜잭션 래핑**: `Create / Update / Move / Delete / Complete / AI 일괄 추가` 실행 시 반드시 하나의 DB 트랜잭션 안에서 `UNDO_LOGS`에 `before_snapshot_json`을 함께 기록합니다.
2. **즉시 Undo 실행 (스낵바 탭 또는 `Cmd/Ctrl+Z`)**:
   * 가장 최근 `UNDO_LOGS`의 `before_snapshot_json`을 꺼내 해당 레코드를 원상 복구합니다.
   * 이때 복구된 레코드의 **`updated_at_ms`를 현재 시각(`now()`)으로 새롭게 갱신**합니다. 그래야 이미 Google 클라우드로 잘못된 수정본이 올라갔더라도 "복구된 상태"가 가장 마지막 입력으로 인정되어 모든 기기에서 깔끔하게 되돌려집니다.
3. **Google 연동 미설정 시 보호**: Google 미연동 로컬 모드에서도 `UNDO_LOGS`와 30일 휴지통이 100% 동일하게 동작하여 데이터 유실을 방지합니다.

### 4.3 방식 1(OS 달력 브릿지) + 방식 2(클라이언트 원탭 Google OAuth) 통합 아키텍처
사용자의 **편의성(수동 입력 0회)**과 **무비용(서버비·API 과금·보안 감사비 0원)**을 동시에 달성하기 위해 2계층 하이브리드 인증·연동 파이프라인으로 동작합니다.

```mermaid
sequenceDiagram
    participant User as 사용자
    participant App as SmartCal (온디바이스)
    participant OS as 방식 1: OS 기본 달력 (EventKit / CalendarContract)
    participant GAuth as 방식 2: Google OAuth 2.0 (네이티브 계정 선택 / PKCE)
    participant GCloud as 내 Google 클라우드 (Drive appDataFolder + Calendar API)

    Note over User,OS: [1단계: 0초 즉시 사용] 로그인 없이도 기기 달력 자동 표시
    App->>OS: 달력 권한 요청 (최초 1회)
    OS-->>App: 기기에 로그인된 Google · iCloud · 삼성 달력 일정 즉시 반환

    Note over User,GCloud: [2단계: 원탭 클라우드 연동] 토큰·이메일 타이핑 없이 버튼 1번 클릭
    User->>App: [Google로 계속하기] 원탭 클릭
    App->>GAuth: OS 계정 선택 시트(iOS/Android) 또는 시스템 브라우저 PKCE(Desktop) 호출
    User->>GAuth: 내 Google 계정 터치 & [허용] 1회 클릭
    GAuth-->>App: email + AccessToken + RefreshToken 발급 (기기 Keychain/Keystore 보안 저장)
    App->>App: 발급된 email과 동일한 OS 내 Google 달력 자동 중복 숨김(Deduplication)
    App->>GCloud: 기존 로컬 일정·To-Do·카테고리·도장 무손실 LWW 자동 병합
```

1. **사용자 편의성 설계 (Zero Friction)**:
   * **토큰/API 키 입력창 제거**: 일반 사용자 화면에서는 OAuth 토큰이나 API 키 입력란을 완전히 숨기고, 오직 **`[Google로 계속하기]`** 원탭 로그인과 **`[연동 계정 해제]`** 버튼만 제공합니다.
   * **무음 자동 갱신 (Silent Token Refresh)**: Access Token(1시간 유효)이 만료되어도 기기 보안 저장소(`Keychain` / `EncryptedSharedPreferences`)에 보관된 Refresh Token으로 백그라운드에서 자동 갱신하므로 **최초 1회 로그인 후 재로그인이 필요 없습니다.**
   * **중복 달력 자동 정리**: 사용자가 이메일을 직접 타이핑하지 않아도 Google 로그인 시 반환되는 `email` 프로필 정보를 읽어, 방식 1(`EventKit`/`CalendarContract`)로 불러온 동일 이메일의 Google 달력을 자동으로 중복 숨김 처리합니다.
2. **비용 0원 보장 설계 (Zero Cost & Zero Audit Fee)**:
   * **Google API 호출 비용 0원**: Google Calendar API v3 및 Google Drive API v3는 개발자에게 호출당 요금을 부과하지 않는 **무료 API**이며, 저장 용량 또한 각 사용자의 Google 계정 기본 무료 공간(15GB)을 사용합니다.
   * **CASA 유료 보안 감사 회피**: 서버가 사용자의 Google 토큰을 수집·보관하면 Google로부터 매년 유료 보안 감사(CASA Tier 2, 수백만 원 상당)를 요구받을 수 있으나, SmartCal은 **① 토큰이 개발자 서버로 절대 전송되지 않는 100% 로컬 클라이언트 구조**이며, **② 일정은 OS 달력 브릿지(방식 1)를 우선 활용하고 기기 간 동기화는 비민감(Non-Sensitive) 범위인 `drive.appdata`(앱 전용 숨김 폴더)**를 사용하므로 유료 감사 비용 없이 무료로 Google OAuth 검증을 통과할 수 있습니다.
   * **로컬 전용 모드 → 추후 Google 연결 시 무손실 병합(Migration)**: 처음엔 로그인 없이 쓰다가 나중에 `[Google로 계속하기]`를 누르면 기존 기기에 쌓인 일정·할 일·카테고리·도장을 `updated_at_ms` 기준으로 개인 Google 클라우드에 최초 1회 자동 병합합니다.

### 4.4 무서버 환경에서의 '공동 달력 할 일(Shared To-Do)' 정합성 해결
* **기술적 제약 해결**: Google Drive의 `appDataFolder`는 정책상 **본인 계정 전용**이어서 다른 가족·팀원 계정과 직접 공유할 수 없습니다.
* **무서버 해법**:
  * **개인 할 일(Personal To-Do)**: 내 `Google Drive appDataFolder`(+ 선택 시 Google Tasks)에 LWW로 동기화.
  * **공동 달력 할 일(Shared To-Do)**: 참여자 전원이 접근 권한을 가진 **해당 Google 공유 캘린더** 내부에 특수 메타데이터(`extendedProperties.shared = { itemType: "todo", isCompleted: "true|false", dueTime: "HH:mm", category: "..." }`)를 가진 항목으로 저장합니다.
  * **효과**: 별도 서버 없이도 가족·커플·팀원 모두의 달력 날짜 칸에 `☐ 할 일`이 똑같이 나타나고, 한 명이 `☑ 완료` 처리하면 Google 공유 캘린더를 통해 다른 멤버 기기에도 즉시 전파되어 잔여 마감 알림이 자동으로 꺼집니다.

### 4.5 무서버 동적 프리뷰 공유 카드 & 4대 지도 팝업
* **동적 Open Graph + 데이터 내장 URL (`?d=...` 방식)**:
  * 메신저·SNS 크롤러(카톡, LINE, 인스타DM, 페북, Threads, X)는 브라우저 해시(`#`)나 클라이언트 JS를 읽지 못하므로, 반드시 쿼리 파라미터(`https://카드도메인/s?d={Base64URL_압축데이터}`)를 사용합니다.
  * DB가 없는 무상태 **Cloudflare Pages Function**이 URL의 `d` 값만 즉시 복호화해 `<meta property="og:title">`과 동적 카드 이미지(`/api/og?d=...`)를 HTML 헤더에 넣어 반환합니다.
  * 이로써 **서버 DB 저장 용량 0바이트**를 유지하면서도 상대방 채팅방에는 **그래픽 카드 형태 + 복사 가능한 요약 텍스트**가 세트로 표시되고, 클릭 시 웹에서 텍스트 복사·달력 추가(`.ics`/Google)·4대 지도 이동이 작동합니다.
* **다회차 · 다중 수신자 예약 공유 엔진 (`SCHEDULED_SHARES`)**:
  * 하나의 일정에 여러 개의 `trigger_at_ms`(예: 내일 09:00, D-7, D-1, 당일 2시간 전) 레코드를 생성하고 OS 로컬 스케줄 알림(`flutter_local_notifications` / macOS·Windows 트레이 타이머)에 등록합니다.
  * 예약 시각 도달 시 나에게 리마인드 알람을 울리고, 알림 터치 시 **「예약 공유 발송 보드」**를 즉시 실행합니다.
  * **복수 수신자 처리**: ① SMS 다중 수신자는 OS 표준 다중 번호 스킴(iOS `sms:/open?addresses=번호1,번호2&body=...`, Android `smsto:번호1;번호2?sms_body=...`)으로 한 번에 묶어 호출하고, ② 카톡/LINE/타 메신저 혼합 수신자는 수신자별 원터치 전송 버튼 및 `☐ → ☑ 발송 완료` 체크리스트로 누락 없이 연속 발송을 지원합니다.
  * 발송 완료 상태(`status = sent`)는 `appDataFolder`를 통해 LWW로 동기화되어 다른 내 기기에서 중복 발송되지 않습니다.
* **지원 채널 범위 엄격 준수**:
  * **메신저**: 문자(SMS/iMessage), 카카오톡, LINE, Facebook Messenger, Instagram DM
  * **SNS**: Instagram, Facebook, Threads, X (4개 SNS로 명확히 한정)
* **4대 지도 확인 팝업 & 미설치 시 스토어 다운로드 안내**:
  * 주소 클릭 시 확인 모달을 띄우고, 사용자가 선택한 지도 앱의 설치 여부를 검사합니다.
  * **OS 권한 설정 필수 사항**: iOS 16+ `Info.plist`의 `LSApplicationQueriesSchemes`(`comgooglemaps`, `maps`, `kakaomap`, `nmap`) 및 Android 11+ `AndroidManifest.xml`의 `<queries>` 패키지 선언을 반드시 포함해야 설치 여부를 정확히 판별할 수 있습니다.
  * **미설치 시 스토어 이동 명세 (모바일 · 태블릿)**:
    * **Google 지도**: `comgooglemaps://` 미설치 시 → iOS `https://apps.apple.com/app/id585027354` / Android `market://details?id=com.google.android.apps.maps`
    * **카카오맵**: `kakaomap://` 미설치 시 → iOS `https://apps.apple.com/app/id304608425` / Android `market://details?id=net.daum.android.map`
    * **네이버 지도**: `nmap://` 미설치 시 → iOS `https://apps.apple.com/app/id311867728` / Android `market://details?id=com.nhn.android.nmap`
    * **Apple 지도**: iOS 기본 앱 삭제 시 `https://apps.apple.com/app/id915056765` 복구 안내 / Android는 Play 스토어에 공식 앱이 없으므로 안내 후 `https://maps.apple.com` 연결
    * *(데스크탑 macOS/Windows에서는 별도 설치형 모바일 지도 앱이 없으므로 각 지도 공식 웹/내장 앱으로 위치를 표시)*

### 4.6 무서버 AI 할당량 보호 & 교차 OS(모바일↔데스크탑) 프로 구독 동기화
* **무료 AI 월 15회 + 보상 광고 충전(+3회) 어뷰징 방지**:
  * Google 연동 시 `appDataFolder/quota.json`에 월별 사용량과 보상 광고 충전 횟수를 기록하고, 미연동 시 OS 보안 저장소(iOS `Keychain` / Android `EncryptedSharedPreferences`)에 보관해 앱 재설치로 인한 무단 초기화를 방지합니다.
* **모바일 ↔ 데스크탑 프로(Pro) 상태 연동**:
  * RevenueCat의 사용자 식별자(`app_user_id`)로 Google 계정의 고유 식별자(`google_sub_id`)를 사용합니다.
  * iPhone/Android/macOS에서 결제하면 RevenueCat SDK가 즉시 인식하며, 네이티브 SDK가 없는 **Windows 데스크탑 앱**은 `ai_gatekeeper` 워커를 통해 RevenueCat REST API로 해당 `google_sub_id`의 구독 활성 여부를 조회(및 서명된 캐시 보관)하여 **어느 기기에서 결제하든 모든 기기에서 프로 기능과 모바일 광고 제거가 동시에 적용**됩니다.

### 4.7 정밀 미리 알림 스케줄러 & 유령 알림(Ghost Notification) 차단 설계
1. **실제 발송 시각(`triggerAt`) 정밀 산출 (`ReminderScheduler`)**:
   * **시간 지정 일정 (`CalendarEvent`, `isAllDay = false`)**: `startAt - Duration(minutes: m)` (`m ∈ {0, 10, 30, 60, 1440}`).
   * **종일 일정 (`CalendarEvent`, `isAllDay = true`)**: 시작일 `09:00` 기준 `당일 09:00`(`m=0`), `하루 전 09:00`(`m=1440`), `3일 전 09:00`(`m=4320`)으로 자동 환산.
   * **마감일 할 일 (`TodoItem`)**: 날짜형(`3일 전 09:00`, `하루 전 09:00`, `당일 09:00`) 및 시간형(`1시간 전`, `30분 전`, `정각` — `dueTime` 미지정 시 `18:00` 기준) 실제 남은 초(`delaySeconds`) 산출. 이미 지난 과거 시각은 예약에서 제외합니다.
2. **결정적 알림 ID & 생명주기 즉시 취소**:
   * 알림 ID 규칙: `ev_{eventId}_{minutes}`, `todo_{todoId}_{index}`, `share_{shareId}`.
   * 일정/할 일의 **수정, 삭제(`isDeleted`), 완료(`isCompleted`), Undo 복원, 전체 초기화** 시 `cancelNotificationsByPrefix` / `cancelAllNotifications`를 호출하여 OS 알림 큐(`UNUserNotificationCenter` / Android `Handler`·`NotificationManager`)에서 잔여 알림을 즉시 제거합니다.

### 4.8 무서버 온디바이스 스마트 반복 · 추천 일정 엔진 (`SmartSuggestionEngine`)
1. **100% 온디바이스 연산**: 외부 서버 통신 없이 로컬 `events` · `todos` 기록만으로 ① 반복 패턴(주간/격주/월간/생활주기/연간), ② 미완료 할 일 빈 시간 배치(Time-Blocking), ③ 중요 일정 `D-2` 사전 점검 및 징검다리 연휴 추천을 생성합니다.
2. **5단계 과거 패턴 자동 중단(Decay) 알고리즘**:
   * **Rolling Window**: 단기·중기 패턴은 최근 `180일(6개월)`, 연간 패턴은 최근 `1095일(3년)` 이내 기록만 분석.
   * **Recency Decay**: `(기준일 - 마지막 발생일) > 평균주기 × 2.2` 인 경우 이미 종료된 과거 활동으로 판정해 추천 자동 중단.
   * **사용자 거절 학습**: `[이번만 건너뛰기]`(`skippedSuggestionInstances`) 및 `[이 추천 끄기]` 영구 차단(`dismissedSuggestionKeys`, `appDataFolder` 동기화 지원).
   * **중복 · 기등록 반복 제외**: 이미 `RRULE`/음력 반복이 설정된 제목이거나 예정일 `±2일` 내 동일 제목 일정이 존재하면 제외.
   * **종료 키워드 감지**: 마지막 일정에 `마지막`, `종강`, `종료`, `퇴사`, `완료`, `취소`, `final` 등이 포함되면 즉시 제외.

---

## 5. 유니버설 앱(Universal App) 6대 환경 복합 매트릭스

| 기능 영역 | iPhone (iOS 16+) | iPad (iPadOS 16+) | Android 폰 (11+) | Android 태블릿/폴더블 | macOS 데스크탑 (26+) | Windows 데스크탑 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **화면 레이아웃** | 1단 + 바텀시트 | 가변 1~3단 + 팝오버 | 1단 + 바텀시트 | 폴더블/태블릿 가변 2~3단 | 3단 뷰 + 메뉴바 상주 | 3단 뷰 + 시스템 트레이 상주 |
| **주요 입력 & Undo** | 터치 · 스와이프 · 하단 Undo 바 | 터치 · 펜슬 · 키보드 `Cmd+Z` | 터치 · 스와이프 · 하단 Undo 바 | 터치 · 펜 · 키보드 `Ctrl+Z` | 마우스 우클릭 · 드래그 · `Cmd+Z` | 마우스 우클릭 · 드래그 · `Ctrl+Z` |
| **기기 기본 달력** | `EventKit` | `EventKit` | `CalendarContract` | `CalendarContract` | `EventKit` | Google/CalDAV 클라우드 연동 |
| **AI 메시지 수집** | 공유 시트 · 단축어 · 음성 | 공유 시트 · Split 드롭 · 음성 | **알림 자동 감지** · 공유 시트 · 음성 | **알림 감지** · 멀티윈도우 드롭 | **창 파일/이미지 드롭** · 글로벌 단축키 | **창 파일/이미지 드롭** · 글로벌 단축키 |
| **무료 버전 광고** | 하단 미니 배너 (+보상형 충전) | 하단 미니 배너 (+보상형 충전) | 하단 미니 배너 (+보상형 충전) | 하단 미니 배너 (+보상형 충전) | **광고 없음 (무광고)** | **광고 없음 (무광고)** |
| **프로 구독 연동** | Apple IAP (RevenueCat) | Apple 유니버설 구매 | Google Play Billing | Google Play Billing | Mac App Store 유니버설 구매 | 웹 라이선스 결제 + Google Drive 구독 토큰 동기화 |

---

## 6. 프로젝트 폴더 구조 (모노레포 청사진)

```text
Calendar app_Universal version/
├── PRD.md                           # 마스터 기획서 (v2.0)
├── ARCHITECTURE.md                  # 무서버 유니버설 시스템 설계도 (v3.1)
│
├── apps/
│   ├── calendar_app/                # [Flutter] 6대 타겟 환경 단일 코드베이스
│   │   ├── lib/
│   │   │   ├── main.dart
│   │   │   ├── core/
│   │   │   │   ├── adaptive_shell/  # 실시간 창 너비 기반 1/2/3단 반응형 쉘
│   │   │   │   ├── input/           # Cmd/Ctrl+Z, 단축키, 우클릭 컨텍스트 메뉴, 외부 파일 드롭
│   │   │   │   └── theme/           # 다크 모드, 글자 크기 스케일, 음력/공휴일 계산기
│   │   │   ├── platform_bridges/    # OS별 기능 차이 추상화 브릿지
│   │   │   │   ├── contacts_bridge/ # CNContactStore(iOS/macOS) | ContactsContract(Android) 기기 연락처 선택
│   │   │   │   ├── calendar_bridge/ # EventKit(iOS/Mac) | CalendarContract(Android) | NoOp(Windows)
│   │   │   │   ├── inbound_bridge/  # ShareExtension | NotificationListener(Android) | DesktopDrop & Hotkey
│   │   │   │   ├── ads_bridge/      # AdMobBanner & Rewarded(iOS/Android) | NoAds(macOS/Windows)
│   │   │   │   ├── billing_bridge/  # RevenueCat(모바일/Mac) | WebCheckout(Windows)
│   │   │   │   └── window_tray/     # 모바일 위젯 갱신 | Mac 메뉴바 전광판 & Windows 트레이
│   │   │   ├── data/
│   │   │   │   ├── local/           # Drift(SQLite) 스키마, Undo 스냅샷 DAO
│   │   │   │   └── google_cloud/    # Google Calendar API, Google Drive appDataFolder LWW 클라이언트
│   │   │   ├── domain/
│   │   │   │   ├── lww_sync/        # 마지막 입력 시간(updated_at_ms) 병합기 & 시계 오차 보정기
│   │   │   │   ├── undo/            # Undo / Redo / 30일 복원함 매니저
│   │   │   │   └── calendar_engine/ # 며칠 연결선 레인 배치기, 중복 제거기, 일정 충돌 검사기
│   │   │   └── features/
│   │   │       ├── onboarding/      # Google 연동 시작 & 미연동 시 안내 팝업
│   │   │       ├── calendar/        # 월/주/일 뷰, 연결선 렌더러, Google 표준 입력 폼, 도장
│   │   │       ├── todo/            # 마감일 To-Do, 미리 알림, 완료 체크
│   │   │       ├── category/        # 카테고리 관리 및 필터 칩
│   │   │       ├── shared_spaces/   # Google 공유 캘린더 기반 가족·커플·팀 공동 달력
│   │   │       ├── ai_capture/      # 텍스트·이미지·음성 AI 추출, 월 무료 횟수 & 보상 광고 충전
│   │   │       ├── share_and_maps/  # 하이브리드 공유 미리보기, 4대 지도 확인 팝업
│   │   │       ├── reports/         # 월간·카테고리 리포트 & 데스크탑 PDF 출력
│   │   │       └── settings/        # 복원함(휴지통), 연동 달력 관리, 프로 구독 관리
│   │   ├── ios/
│   │   ├── android/
│   │   ├── macos/
│   │   └── windows/
│   │
│   └── share_web/                   # [무상태 엣지/정적 웹] 동적 OG 프리뷰 카드 + URL 복호화 공유 페이지 (DB 없음)
│
└── workers/
    └── ai_gatekeeper/               # [무상태 Worker] API 키 보호 & 교차 OS 구독 검증 초경량 함수 (DB 없음)
```

---

## 7. 사용자 의도 전수 검증 및 모듈 매핑표 (Traceability Matrix)

처음부터 지금까지 요청하신 모든 의도가 누락이나 모순 없이 실제 코드 모듈과 1:1로 연결되어 있는지 최종 검증한 표입니다.

| # | 핵심 사용자 의도 | PRD 반영 위치 | 설계도 담당 모듈 (`ARCHITECTURE.md`) | 논리 정합성 검증 |
| :--- | :--- | :--- | :--- | :--- |
| **1** | **유니버설 지원** (iPhone·iPad `iOS 16+`, Android 폰·태블릿 `11+`, `macOS`, `Windows`) | 1.3절 | `core/adaptive_shell/`, `platform_bridges/`, 5장 매트릭스 | 통과 (화면·입력·권한·결제 분리 완료) |
| **2** | **메시지·SNS 일정 수신** (문자, 카톡, LINE, 페북 메신저, 인스타DM + 인스타·페북·Threads·X 4대 SNS만) | 2.5절 | `platform_bridges/inbound_bridge/`, `features/ai_capture/` | 통과 (스토어 심사 통과 경로로만 구성) |
| **3** | **카드 형태 공유 + 내부 텍스트 복사·클릭 달력 추가** (하이브리드 공유 시트) | 2.6절 | `features/share_and_maps/`, `apps/share_web/` (`?d=` 동적 OG) | 통과 (채팅방 카드 노출 + 복사/추가 검증) |
| **4** | **4대 지도 연동** (주소 클릭 → 사용자 이동 확인 팝업 → **구글·애플·카카오·네이버** 선택 이동) | 2.7절 | `features/share_and_maps/` (네이티브 스킴 + 웹 폴백) | 통과 (비애플 기기 애플지도 웹 폴백 포함) |
| **5** | **개인 달력 이중 연동** (Google Calendar + 기기 기본 달력 동시 연동 & 중복 방지) | 2.1절 | `data/google_cloud/`, `calendar_bridge/`, `calendar_engine/` | 통과 (동일 이메일 자동 중복 제거 반영) |
| **6** | **공동 달력** (가족·커플·팀 공유, 약속 시간 투표는 제외) | 2.1절 | `features/shared_spaces/` (Google 공유 ACL + `extendedProperties.shared`) | 통과 (불필요한 투표 기능 배제 완료) |
| **7** | **기본 To-Do + 달력 마감일(Due Date) 표시 + 미리 알림** | 2.3절 | `features/todo/`, 4.4절 공동 할 일 공유 규칙 | 통과 (완료 시 공동 알림 자동 해제 포함) |
| **8** | **며칠간 일정 선 연결 표시 + Google Calendar 일정 입력 정보 표준** | 2.1절 | `EVENTS` 스키마, `calendar_engine/` 레인 배치기 | 통과 (주 넘김 연속 바 및 표준 필드 일치) |
| **9** | **일정·할 일 모두 카테고리(Categorize) 분류** | 2.4절 | `CATEGORIES` 스키마, `features/category/` | 통과 (`extendedProperties`로 구글 연동 유지) |
| **10** | **무서버 기기 간 연동 (마지막 입력 시간 기준) + 최초 Google 미연동 시 사전 안내** | 1.2절 | `domain/lww_sync/`, `features/onboarding/`, 4.1·4.3절 | 통과 (시계 오차 보정 및 로컬→클라우드 병합 반영) |
| **11** | **실수 발생 시 Undo(실행 취소) 표시 및 복원** | 2.2절 | `UNDO_LOGS` 테이블, `domain/undo/` (스낵바 + `Cmd/Ctrl+Z` + 복원함) | 통과 (복원 시 최신 시간 갱신으로 전 기기 반영) |
| **12** | **수익화 구분** (모바일 무료=배너·유료=무광고 / 데스크탑=무광고 + 기기별 프로 기능 분리) | 3.1~3.3절 | `ads_bridge/`, `billing_bridge/`, 4.6절 교차 OS 구독 검증 | 통과 (모바일·데스크탑 프로 혜택 명확히 분리) |
| **13** | **추가 완성도 10종** (위젯, 공휴일/음력, 오프라인, 다크/글자크기, 도장, 브리핑/D-Day, 충돌경고, 음성, 첨부, 리포트) | 2.5, 2.8절 | 각 `features/` 하위 모듈 및 로드맵 Phase 1~4 | 통과 (전 항목 데이터 스키마 매핑 완료) |
| **14** | **다회차 · 복수 수신자 예약 공유** (나에게 알람 + 타인 까먹음 방지 다회차 공유 · 기기 연락처 선택 전송) | 2.6절 | `SCHEDULED_SHARES` 테이블, `contacts_bridge/`, 발송 보드 | 통과 (복수 회차 타이머 & 기기 연락처 다중 수신 반영) |
| **15** | **월간 · 주간 · 일간 뷰 & 반복(RRULE/음력) 전개 & 카테고리/도장 직접 관리** | 2.1, 2.4절 | `calendar_engine/recurrence_engine.dart`, `month_calendar_view.dart` | 통과 (주간/일간 타임라인 및 사용자 CRUD 반영) |
| **16** | **네이티브 통합 브릿지 (`com.smartcal/native`)** — 실제 기기 달력(`EventKit`/`CalendarContract`), 실제 로컬 예약 알림(`UNUserNotificationCenter`), 실제 OS 공유 시트 | 2.1, 2.3, 2.6절 | `ios/Runner/AppDelegate.swift`, `macos/Runner/MainFlutterWindow.swift`, `MainActivity.kt` | 통과 (외부 플러그인 의존 없이 OS 공식 API 직접 연동) |
| **17** | **스토어 심사 리젝 방지 대안 5종** (빈 달력+실제 기기 달력 시작, 정식 페이월/구매복원, 네이티브 공유 시트 폴백, 개인정보처리방침 & 전체 데이터 초기화, 정식 앱 이름 `SmartCal`) | 5장 | `more_and_reports_view.dart`, `native_platform_bridge.dart` | 통과 (Apple Guideline 2.1 / 4.0 / 5.1.1 완벽 준수) |
| **18** | **실제 카드 PNG+텍스트 공유 · 4대 SNS 다중 전달 옵션(스토리/포스트/DM) · HTML 설명 줄바꿈 정제 · 음력 표시 설정** | 2.6, 2.8절 | `smart_share_sheet.dart` (`4×2`/`2×4`), `brand_logos.dart`, `html_description_cleaner.dart` | 통과 (데스크탑 브라우저 폴백 및 모바일 미설치 분기 포함) |
| **19** | **일정·할 일 정밀 미리 알림(복수 선택) & 수정·완료·삭제·Undo 시 잔여 알림 즉시 회수** | 2.3절 | `reminder_scheduler.dart`, `native_platform_bridge.dart`, 4.7절 | 통과 (실제 남은 초 계산, 과거 알림 방지, 유령 알림 취소 보장) |
| **20** | **무서버 온디바이스 반복·추천 일정 자동 제안 & 과거 패턴 5대 자동 중단(Decay) + 사용자 제어** | 2.9절 | `smart_suggestion_engine.dart`, `month_calendar_view.dart`, `event_editor_dialog.dart`, 4.8절 | 통과 (외부 서버 전송 0건, 점선 고스트 표시, 영구 차단/초기화 지원) |
| **21** | **필수 일정 강조(Must-Keep) · 달력 벡터 스티커 10종 · 최상단 고정 · 필수 일정 충돌 보호** | 2.8절 | `calendar_stickers.dart`, `calendar_models.dart`, `event_editor_dialog.dart`, `month_calendar_view.dart` | 통과 (`isMustKeep`/`stickerId`/`emphasisColorValue` LWW 무서버 동기화) |
| **22** | **데스크탑 우클릭·좌클릭 드래그·`Cmd/Ctrl+V` & 모바일 0.45초 하이브리드 드래그·0.95초 꾹 누르기 메뉴·복사/연속 붙여넣기** | 2.8절 | `calendar_context_menu.dart`, `month_calendar_view.dart`, `universal_shell.dart`, `app_state_controller.dart` | 통과 (손가락 위 피드백 카드, 호버 날짜 배지, 복사→다중 날짜 붙여넣기, 필수 충돌 경고, 전체 Undo 연동) |
| **23** | **다국어 지원 (OS 시스템 언어 우선 · 한국어 / English 실시간 설정 전환)** | 2.8절 | `core/l10n/app_l10n.dart`, `main.dart`, `more_and_reports_view.dart` | 통과 (재시작 없는 즉각 전환, 날짜/요일 포맷 및 전 화면 현지화) |


---

## 13. v3.5 아키텍처 확장 내역 (2026-11-29)
- **능동 반응형 & 폴더블 엔진 (`lib/core/adaptive_shell/adaptive_layout.dart`)**: `WindowSizeClass`(4단계) + `MediaQuery.displayFeatures` 기반 `FoldablePosture`(`halfOpenedBook`, `halfOpenedTabletop`) 계산 및 `showAdaptiveModal` 도입.
- **Android 네이티브 브릿지 고도화 (`MainActivity.kt`, `ReminderReceiver.kt`, `file_paths.xml`, `AndroidManifest.xml`)**:
  - `CalendarContract.Instances` 3년 구간(`-365d ~ +730d`) 반복 전개 + 종일 UTC→로컬 보정 + `createDeviceEvent` 역저장
  - `AlarmManager.setAndAllowWhileIdle` + `ReminderReceiver` 백그라운드 지속 알림 및 Prefix 일괄 취소
  - `FileProvider` + 7대 SNS `<queries>` + `shareToTargetApp` (Instagram/Facebook 스토리·피드·DM, Threads, X, 카카오톡, LINE 직접 실행)
- **iOS / macOS 네이티브 보강 (`AppDelegate.swift`, `MainFlutterWindow.swift`, `PrivacyInfo.xcprivacy`)**:
  - `EventKit` 3년 구간 확장 + 반복 회차 고유 ID(`ek_ev_{id}_{startMs}`)
  - iOS `UIPasteboard` 기반 Instagram/Facebook 스토리 직접 전달
  - Apple 스토어 필수 `PrivacyInfo.xcprivacy` 번들 등록 완료
- **공용 UX 컴포넌트 & 테스트 (`swipe_to_delete.dart`, `widget_test.dart`)**:
  - `compareHangulThenAlpha` (한글 가나다→영문 A–Z 정렬) 및 `SwipeToDeleteWrapper` (우→좌 스와이프 삭제 확인)
  - `smart_share_sheet.dart`: 무서버 `calendar.google.com/calendar/render?action=TEMPLATE` 링크 생성, 예약 공유 카드 캐시·과거 시점 차단·삭제 기능 추가
  - 총 14개 단위·위젯·적응형/폴더블·정렬 자동화 테스트 통과.
