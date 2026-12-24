# 모듈 05: 공용 프로필 · 온디바이스 통합 검색 · 통합 리포트 · Google LWW 동기화

> **담당 경로**: `lib/domain/models/profile_models.dart`, `lib/features/search/universal_search_dialog.dart`, `lib/features/settings/more_and_reports_view.dart`, `lib/data/google_cloud/google_lww_client.dart`

## 1. 공용 가족 프로필 (`FamilyProfile`)
- 기존 `TimetableProfile`을 공용 도메인 모델 `FamilyProfile`(`typedef TimetableProfile = FamilyProfile` 하위 호환 유지)로 승격한다.
- 시간표 탭이 꺼져 있어도 **프로젝트 트래커 탭에서 직접 프로필을 추가·수정**할 수 있으며, 시간표와 트래커가 동일 프로필 목록을 공유한다.

## 2. 온디바이스 통합 검색 (`UniversalSearchDialog`)
- 메인 쉘 상단(모바일/태블릿/데스크탑 공통) 돋보기 버튼으로 즉시 호출.
- **일정(제목·장소·설명)**, **할 일(제목·메모)**, **시간표(학기명·과목·장소·준비물)**, **프로젝트 트래커(프로젝트명·항목명)**를 100% 온디바이스로 실시간 검색한다.
- 결과 항목을 탭하면 해당 탭/날짜로 즉시 이동한다.

## 3. 통합 월간 리포트 · 아침 브리핑 · 로컬 JSON 백업 (`MoreAndReportsView`)
- 일정 건수 + To-Do 완료율에 더해 **최근 7일/30일 포모도로 누적 집중 시간**, **활성 프로젝트별 달성률(%)**, **예정 고정 지출 합계**를 시각화한다.
- **매일 아침 브리핑 알림**: 지정 시각(`morningBriefingTime`)에 오늘 일정·마감 할 일·시간표 준비물·프로젝트 D-Day를 1줄로 요약 발송한다.
- **무서버 로컬 JSON 전체 백업/복원 (`ShareCalBackupPayload`)**: 클라우드 미연동 환경에서도 모든 데이터를 JSON으로 내보내고 LWW 안전 병합으로 복원할 수 있다.
- 영구 `실수 복원함` 카드는 제거하여 설정 화면을 간결하게 유지한다.

## 4. Google Drive `appDataFolder` LWW 클라우드 동기화 확장
- `GoogleLwwCloudClient` 스냅샷 JSON에 기존 `events`, `todos`, `categories`, `dismissedSuggestionKeys`에 더해 **`profiles` (`FamilyProfile`), `timetables` (`SchoolTimetable`), `trackerProjects` (`TrackerProject`)**를 추가하고 `updatedAtMs` 기준 Last-Write-Wins 병합을 수행한다.
- 기존 구버전 클라우드 JSON에는 해당 키가 없을 수 있으므로, 역직렬화 시 null-safe 기본값(`[]`) 및 `DateTime.tryParse`로 100% 하위 호환성과 파싱 안전성을 유지한다.

## 5. 네이티브 위젯 3종 · 음성 비서 단축어 (`macos/`, `android/`, `ios/`)
- **Android 홈 위젯 3종** (`AndroidManifest.xml` 등록 · `sharecal_widget` SharedPreferences 공유 · 포모도로/일정 갱신 간 상태 보존):
  1. **오늘 일정 · 할 일 · 근무표 통합 위젯** (`ShareCalWidgetProvider.kt`, `sharecal_widget.xml`): 오늘 근무표(`🩺 오늘 근무`), 가장 가까운 D-Day, 오늘 일정·할 일, 포모도로 진행 배너를 기기 크기(`2×2`~`4×3+`)에 맞춰 동적 줄 수로 표시.
  2. **🎂 기념일 · D-Day 카운트다운 위젯** (`ShareCalDdayWidgetProvider.kt`, `sharecal_dday_widget.xml`): 다가오는 기념일·D-Day TOP 3(음력 반복·만 N주년 배지 포함)를 홈 화면에 상시 표시.
  3. **⏱ 포모도로 집중 타이머 위젯** (`ShareCalPomodoroWidgetProvider.kt`, `sharecal_pomodoro_widget.xml`): 남은 집중 시간(`mm:ss`), 진행/일시정지 배지, 집중 항목명을 표시하고 탭 시 앱으로 바로 진입.
- **macOS 상단 메뉴바 위젯** (`MainFlutterWindow.swift`, `AppDelegate.swift`): 상단 메뉴바(`NSStatusBar`) 라이브 포모도로 타이머(`⏱ mm:ss`) + **오늘 근무표** + **다가오는 기념일·D-Day TOP 3** + 오늘 일정·할 일 드롭다운 + macOS 13+ Siri `AppIntents`.
- **iOS (`ios/Runner/AppDelegate.swift`)**: `UserDefaults` 위젯 스냅샷 저장 + iOS 16+ Siri `AppIntents`.
