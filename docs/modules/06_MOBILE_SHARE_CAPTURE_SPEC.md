# Module 06: Android · iOS OS 공유 시트 & 스마트 클립보드 일정 추출 설계서

> **구현 상태 (2026-12-05)**: **Android OS 공유 시트 + ML Kit 한국어 오프라인 OCR + 클립보드 감지 + 가정통신문 파서 구현 및 테스트·APK 빌드 완료**. iOS Share Extension 및 `Vision` OCR은 Apple Developer 권한 확보 후 진행하도록 [docs/FUTURE_BACKLOG.md](../FUTURE_BACKLOG.md)에 보류 기록됨.
> **적용 대상 플랫폼**: **Android (API 30+)** 구현 완료 · **iOS / iPadOS (16+)** 추후 적용 (`Platform.isAndroid` 가드 적용, macOS/Windows 무영향)
> **아키텍처 불변식**: **계층 위반 0건 · 순환 참조 0건** 유지 (`domain` 순수 Dart, `platform_bridges`는 `MethodChannel`만 담당)

---

## 1. 사전 코드베이스 실측 검증 결과 (Verified Facts)

구현 전 실제 파일을 점검하여 확인된 핵심 사실 및 잠재 버그 차단 포인트입니다.

| 영역 | 실제 파일 / 현재 상태 | 검증된 주의 포인트 (버그 사전 차단) |
| :--- | :--- | :--- |
| **Android Manifest** | `apps/calendar_app/android/app/src/main/AndroidManifest.xml` | `MainActivity`에 이미 `android:launchMode="singleTop"` 적용됨. `ACTION_SEND` (`text/plain`, `image/*`) 인텐트 필터만 추가하면 Cold/Warm Start 모두 단일 액티비티로 수신 가능. |
| **Android MainActivity** | `apps/calendar_app/android/app/src/main/kotlin/com/smartcal/calendar_app/MainActivity.kt` | 기존 `com.smartcal/native` 채널과 `onNewIntent(intent)`(Google OAuth 스킴 처리 중)가 존재. **OAuth 스킴 처리 로직을 깨뜨리지 않도록 `else` 분기 또는 독립 헬퍼 `handleShareIntent(intent)`로 분리**해야 함. |
| **Android Gradle** | `apps/calendar_app/android/app/build.gradle.kts` | `minSdk = 30` (Android 11+), `JavaVersion.VERSION_17`. `com.google.mlkit:text-recognition-korean:16.0.1`은 API 21+ 지원이므로 호환성 100% 통과. |
| **iOS 생명주기** | `apps/calendar_app/ios/Runner/Info.plist`, `SceneDelegate.swift`, `AppDelegate.swift` | **중요**: `Info.plist`에 `UIApplicationSceneManifest`가 설정되어 `SceneDelegate: FlutterSceneDelegate`를 사용 중. 따라서 `sharecal://import-share` URL은 `AppDelegate`가 아니라 **`SceneDelegate.scene(_:willConnectTo:options:)`(Cold Start) + `scene(_:openURLContexts:)`(Warm Start)**에서 반드시 처리해야 함! |
| **iOS 16+ 클립보드** | `UIPasteboard.general` | 앱 복귀마다 자동 읽기 시 시스템이 *"ShareCal이 붙여넣기하려 합니다"* 배너를 매번 띄움. 따라서 **iOS는 상단 원탭 `[📋 클립보드 추출]` 버튼 방식**, **Android는 `AppLifecycleState.resumed` 자동 감지 + 배너**로 플랫폼 분기 필수. |
| **iOS Share Extension** | `ios/Runner.xcodeproj` | 별도 Extension 타깃 + App Group (`group.com.smartcal.calendarapp`) 필요. **120MB 메모리 제한** 때문에 Extension 내부에서는 OCR/파싱 금지 → **App Group 폴더에 `pending_share.json` + 이미지 저장 후 `sharecal://import-share` 호출만 수행**하는 경량 릴레이 구조로 고정. |
| **Flutter AI 파서** | `lib/features/ai_capture/ai_extractor_service.dart` | 현재 `AiExtractorService.extract(rawText:, referenceDate:, geminiApiKey:)`는 **텍스트 입력 전용**. 공유 이미지가 들어올 때는 네이티브 온디바이스 OCR(`extractImageTextNative`)로 먼저 텍스트를 추출한 뒤 동일한 `extract()` 파이프라인에 합류시킴. |
| **Flutter 쉘** | `lib/core/adaptive_shell/universal_shell.dart` | 현재 `_UniversalShellState`는 `WidgetsBindingObserver`를 아직 mixin하지 않음. `with WidgetsBindingObserver` 추가 및 `dispose()`에서 `removeObserver(this)` 해제 필수. |

---

## 2. 아키텍처 & 파일별 정확한 변경 명세

### 2-1. 계층별 신규/수정 파일 목록
```text
apps/calendar_app/
├── lib/
│   ├── domain/calendar_engine/
│   │   └── clipboard_schedule_detector.dart        [NEW] 순수 Dart: 일정/공지 패턴 사전 필터 + 중복 해시 차단
│   ├── platform_bridges/native_bridge/
│   │   └── native_platform_bridge.dart             [MOD] SharedCapturePayload 모델 + MethodChannel 4종 추가
│   ├── features/ai_capture/
│   │   └── quick_capture_confirm_sheet.dart        [NEW] 공유/클립보드/OCR 통합 1탭 확인·저장 시트
│   └── core/adaptive_shell/
│       └── universal_shell.dart                    [MOD] Android/iOS 공유 수신 스트림 + 클립보드 배너 + iOS 원탭 버튼
├── android/app/
│   ├── build.gradle.kts                            [MOD] ML Kit 한국어 OCR 의존성 추가 (선택 옵션 A 기준)
│   └── src/main/
│       ├── AndroidManifest.xml                     [MOD] ACTION_SEND (text/plain, image/*) 인텐트 필터 2개 추가
│       └── kotlin/com/smartcal/calendar_app/
│           └── MainActivity.kt                     [MOD] Cold/Warm 공유 수신, cacheDir 안전 복사, ML Kit OCR 핸들러
└── ios/Runner/
    ├── Info.plist                                  [MOD] CFBundleURLTypes (sharecal) 등록
    ├── SceneDelegate.swift                         [MOD] sharecal://import-share Cold/Warm 수신 릴레이
    └── AppDelegate.swift                           [MOD] getPendingIncomingShare, readClipboardPayload, Vision ko-KR OCR
```

---

## 3. MethodChannel 계약 (`com.smartcal/native`)

기존 채널(`com.smartcal/native`)을 그대로 확장하여 채널 난립을 방지합니다.

| 방향 | 메서드명 | 파라미터 | 반환값 |
| :--- | :--- | :--- | :--- |
| Flutter → Native | `getPendingIncomingShare` | 없음 | `Map<String, dynamic>?` (`text`, `imagePath`, `source`, `receivedAtMs`) — **호출 즉시 네이티브 버퍼 비움(1회성 소비)** |
| Native → Flutter | `onIncomingShare` | `Map<String, dynamic>` (`text`, `imagePath`, `source`, `receivedAtMs`) | `void` (Warm Start 시 즉시 푸시) |
| Flutter → Native | `extractImageText` | `{ "imagePath": String }` | `String` (온디바이스 OCR 추출 텍스트; 실패/미지원 시 빈 문자열) |
| Flutter → Native | `readClipboardPayload` | 없음 | `Map<String, dynamic>?` (`text`, `imagePath`) — iOS `UIPasteboard` 텍스트+이미지 동시 지원용 |

---

## 4. 핵심 모듈 상세 구현 명세

### 4-1. `domain/calendar_engine/clipboard_schedule_detector.dart` (순수 Dart)
- **목적**: 일반 복사 텍스트(URL, 계좌번호, 단순 단어 등)에 배너가 뜨는 오탐을 차단.
- **판별 기준 (`looksLikeSchedule(String raw)`)**:
  - 길이 제한: `4 <= trimmed.length <= 1500`
  - **시간/날짜 신호 1개 이상 매칭 필수**:
    - 상대일: `오늘|내일|모레|이번\s*주|다음\s*주|담주|월요일|화요일|수요일|목요일|금요일|토요일|일요일`
    - 절대일: `\d{1,2}\s*월\s*\d{1,2}\s*일` 또는 `\d{4}[./-]\d{1,2}[./-]\d{1,2}` 또는 `\d{1,2}[./]\d{1,2}`
    - 시각: `(오전|오후|저녁|아침|점심)?\s*\d{1,2}\s*(시|:\d{2})`
    - 마감/공지 키워드 + 숫자 조합: `(마감|제출|시험|모임|약속|회식|예약|준비물|가정통신문|안내)`
- **중복 방지**: `String contentFingerprint(String raw)`로 정규화 해시를 생성해, 이미 닫았거나 등록한 텍스트는 세션 중 재노출 금지.

### 4-2. Android 네이티브 구현 (`MainActivity.kt` + `AndroidManifest.xml` + `build.gradle.kts`)
1. **`AndroidManifest.xml`** (`MainActivity` 내부에 추가):
   ```xml
   <intent-filter>
       <action android:name="android.intent.action.SEND" />
       <category android:name="android.intent.category.DEFAULT" />
       <data android:mimeType="text/plain" />
   </intent-filter>
   <intent-filter>
       <action android:name="android.intent.action.SEND" />
       <category android:name="android.intent.category.DEFAULT" />
       <data android:mimeType="image/*" />
   </intent-filter>
   ```
2. **`MainActivity.kt` 보안·안정성 가드**:
   - `onCreate`에서 초기 `intent`를, `onNewIntent`에서 새 `intent`를 `handleShareIntent(intent)`로 처리.
   - `Intent.EXTRA_STREAM` (`Parcelable` URI — API 33+ `getParcelableExtra(name, Uri::class.java)` 분기 준수):
     - `contentResolver.openInputStream(uri)`로 복사 시 **최대 15MB 스트림 제한** (악성/초대형 파일 OOM 방지).
     - 저장 경로: `File(cacheDir, "shared_imports/share_${System.currentTimeMillis()}.jpg")`
     - 복사 시 `shared_imports` 폴더 내 24시간 지난 잔여 파일 자동 정리.
   - `extractImageText` (옵션 A: ML Kit `KoreanTextRecognizerOptions.Builder().build()`):
     - `InputImage.fromFilePath(this, Uri.fromFile(File(imagePath)))` → 비동기 `addOnSuccessListener` / `addOnFailureListener`로 `result.success(text)` 반환.
     - **주의**: `MethodChannel.Result`는 반드시 1회만 호출되도록 가드.
3. **`build.gradle.kts`** (옵션 A 선택 시):
   ```kotlin
   dependencies {
       implementation("com.google.mlkit:text-recognition-korean:16.0.1")
   }
   ```

### 4-3. iOS 네이티브 구현 (`Info.plist` + `SceneDelegate.swift` + `AppDelegate.swift`)
1. **`Info.plist`**:
   ```xml
   <key>CFBundleURLTypes</key>
   <array>
     <dict>
       <key>CFBundleTypeRole</key>
       <string>Editor</string>
       <key>CFBundleURLName</key>
       <string>com.smartcal.calendarapp.share</string>
       <key>CFBundleURLSchemes</key>
       <array>
         <string>sharecal</string>
       </array>
     </dict>
   </array>
   ```
2. **`SceneDelegate.swift`**:
   - `scene(_:willConnectTo:options:)` 및 `scene(_:openURLContexts:)`에서 `url.scheme == "sharecal" && url.host == "import-share"` 감지 → `AppDelegate.handleIncomingShareURL(url)` 호출.
3. **`AppDelegate.swift`**:
   - `AppGroup`: `FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.smartcal.calendarapp")`에서 `pending_share.json`을 읽고(없으면 URL query fallback), 읽은 직후 JSON 삭제.
   - `readClipboardPayload`: `UIPasteboard.general.image`가 있으면 `NSTemporaryDirectory()/share_clip_<ts>.jpg`로 JPEG(0.85) 저장 후 경로 반환, 없으면 `UIPasteboard.general.string` 반환.
   - `extractImageText` (**iOS 16+ 내장 `Vision` 프레임워크 — 0MB 추가**):
     ```swift
     let request = VNRecognizeTextRequest()
     request.recognitionLanguages = ["ko-KR", "en-US"]
     request.recognitionLevel = .accurate
     request.usesLanguageCorrection = true
     ```
     백그라운드 `DispatchQueue.global(qos: .userInitiated)`에서 실행 후 메인 스레드에서 `result(recognizedText)` 반환.
4. **iOS Share Extension 경량 릴레이 템플릿** (`ios/ShareExtension/ShareViewController.swift` 준비):
   - 메모리 120MB 제한 준수: `NSExtensionContext`의 `UTType.plainText` / `UTType.image`를 App Group 컨테이너에 복사 → `pending_share.json` 기록 → `extensionContext?.completeRequest(...)` + `sharecal://import-share` 오픈.
   - *(Xcode `.pbxproj` 타깃 추가 및 App Group 서명 연결은 Apple Developer Team 설정 시 1분 내 활성화 가능)*

### 4-4. Flutter 통합 확인 시트 (`quick_capture_confirm_sheet.dart`) & `UniversalShell` 연동
1. **`UniversalShell` (`Platform.isAndroid || Platform.isIOS` 분기)**:
   - `initState()`:
     - `WidgetsBinding.instance.addObserver(this)`
     - `NativePlatformBridge.setIncomingShareHandler(_handleIncomingShare)` 등록
     - 첫 프레임 후 `NativePlatformBridge.getPendingIncomingShare()` 호출(Cold Start 소비)
   - `didChangeAppLifecycleState(AppLifecycleState.resumed)`:
     - **Android 전용**: `Clipboard.getData(Clipboard.kTextPlain)` → `ClipboardScheduleDetector.looksLikeSchedule(text)` 통과 & 미처리 해시일 때 상단에 5초/닫기 가능 인라인 배너 표시 (*"복사한 일정 감지: '금요일 7시 강남역...' [추출하기]"*).
   - **iOS 전용**: 달력/할 일 상단 앱바에 컴팩트 **`[📋]` 원탭 클립보드 추출** 아이콘 배치 → 탭 시 `NativePlatformBridge.readClipboardPayload()` 호출 → 즉시 `QuickCaptureConfirmSheet` 오픈.
2. **`QuickCaptureConfirmSheet` 흐름**:
   - 이미지 경로가 있으면 상단 썸네일 표시 + `NativePlatformBridge.extractImageText(imagePath)` 실행(로딩 인디케이터) → 추출 텍스트를 편집 가능한 입력창에 채움.
   - `AiExtractorService.extract()` 자동 실행 → 파싱된 유형(`일정` / `할 일`), 제목, 날짜/시간, 장소를 미리보기 카드로 표시.
   - 액션 2종:
     - **`[1탭 바로 저장]`**: `notifier.saveEvent(...)` 또는 `notifier.saveTodo(...)` 즉시 저장 + Undo 스낵바.
     - **`[상세 편집]`**: 파싱된 값을 초기값으로 `showEventOrTodoEditor(...)` 오픈.
   - `dispose()` 시 임시 파일(`imagePath`가 `shared_imports` 또는 `share_clip_`인 경우) 안전 삭제(`try { File(p).deleteSync(); } catch (_) {}`).

---

## 5. 구현 후 필수 검증 체크리스트

1. **단위 테스트 (`test/widget_test.dart`)**:
   - `ClipboardScheduleDetector`: 한국어 일정/공지 문구 매칭(True), URL·계좌번호·단순 텍스트 거절(False), 동일 텍스트 중복 해시 차단 검증.
   - `SharedCapturePayload` 파싱 및 빈 값/널 안전성 검증.
2. **정적 분석 & 아키텍처 감사**:
   - `flutter analyze` 경고 **0건**
   - `flutter test` 전체 통과
   - 계층 위반 **0건** · 순환 참조 **0건** 확인
3. **실제 빌드 검증**:
   - Android arm64 Release APK 빌드 (`TEST_UNLOCKED=true`) 성공 및 APK 용량 확인
   - macOS Release 빌드 영향 없음 확인 (`Platform.isAndroid || Platform.isIOS` 가드 검증)
