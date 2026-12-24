# ShareCal 향후 작업 백로그 (Future Backlog)

> 현재 구현 범위에서 의도적으로 보류했거나, 추후 계정/권한/사용자 수요에 맞춰 순차 적용할 기능들을 모아둔 문서입니다.

---

## 1. iOS / iPadOS 전용 보류 항목 (Apple Developer 권한 확보 후 진행)

### 1-1. iOS OS 공유 시트 (Share Extension) + App Groups
- **보류 사유**: 다른 앱(카카오톡·사진·사파리)의 공유 시트에서 `ShareCal`로 이미지/텍스트를 전달하려면 Xcode `Share Extension` 타깃과 `App Groups`(`group.com.smartcal.calendarapp`) 프로비저닝이 필요하며, 이는 **정식 Apple Developer Program 권한**이 필요합니다.
- **구현 청사진**: [docs/modules/06_MOBILE_SHARE_CAPTURE_SPEC.md](docs/modules/06_MOBILE_SHARE_CAPTURE_SPEC.md) 섹션 4-3 참고.
  - `ios/Runner/Info.plist`에 `CFBundleURLTypes` (`sharecal`) 등록
  - `ios/Runner/SceneDelegate.swift`의 `scene(_:willConnectTo:options:)` 및 `scene(_:openURLContexts:)`에서 `sharecal://import-share` 수신
  - 경량 Share Extension(120MB 메모리 제한 준수): App Group 컨테이너에 `pending_share.json` + 이미지 복사 후 메인 앱 호출
- **함께 적용할 iOS 네이티브 기능**:
  - **iOS 16+ 내장 `Vision` 프레임워크 한국어 OCR** (`VNRecognizeTextRequest`, `ko-KR`, 앱 용량 증가 0MB, 100% 오프라인)
  - **iOS 원탭 `[📋 클립보드 추출]` 버튼** (iOS 16+ 자동 클립보드 읽기 팝업 피로도 회피, `UIPasteboard.general` 텍스트+이미지 동시 지원)

### 1-2. iOS App Store 배포용 Google OAuth Client ID & 홈 위젯 App Group
- Apple Developer 계정 확보 후:
  - Google Cloud Console에서 iOS OAuth Client ID 발급 및 `Info.plist` URL Scheme 등록
  - 홈 위젯(`WidgetKit`)용 `UserDefaults(suiteName: "group.com.smartcal.calendarapp")` 전환

---

## 2. 공지 관리 고도화 (학교·학원 가정통신문 / 리로스쿨)

- **현재 적용된 기반**: Android OS 공유 시트 + ML Kit 한국어 오프라인 OCR로 리로스쿨·알림장·가정통신문 스크린샷을 바로 공유해 일정·기간·메모 추출 가능.
- **추후 확장 아이디어**:
  1. **전용 "공지 보관함(참고 공지)" 탭 또는 폴더**: 성취평가 분할점수표처럼 **특정 날짜가 없는 참고용 가정통신문**을 이미지+OCR 텍스트로 분류 보관하고 통합 검색(`⌘K`)에서 바로 찾기.
  2. **시험 시간표 표(Grid) 자동 일괄 등록**: 기말고사 시간표 이미지에서 1~3교시 과목·시간을 날짜별 개별 일정으로 한 번에 등록하는 표 구조화 파서(Gemini Vision 선택 옵션 또는 온디바이스 좌표 기반 행/열 매칭).
  3. **NEIS 학사일정(`SchoolSchedule`) API 연동**: 기존 NEIS 시간표 클라이언트를 확장해 학교 공식 학사일정(개교기념일, 방학, 시험기간) 원탭 가져오기.

---

## 3. 이전에 검토한 추가 기능 아이디어 (우선순위 후보)

1. **이동 시간(Travel Buffer) 자동 블록 & "지금 출발" 알림**
   - 일정/시간표 항목에 이동 시간(15/30/45/60분) 설정 → 일간/주간 뷰 앞쪽 빗금 버퍼 블록 표시 + 앞 일정과 겹칠 시 경고 + 출발 시각 로컬 알림 & 1탭 지도 길찾기.
2. **무서버 "빈 시간 카드" 생성 & 약속 조율**
   - `TimetableFreeSlotEngine` + 달력 일정 기반으로 선택한 기간의 가능 시간대만 추출해 카톡/문자 공유용 텍스트·이미지 카드로 1탭 복사.
3. **일요일 저녁 "1분 주간 회고" & 만성 미룸 할 일 정리**
   - 주간 완료율·집중 시간 요약 + 3회 이상 자동 이월된 할 일 1탭 정리(재예약/쪼개기/삭제) + 다음 주 Must-Keep 미리보기.
4. **데스크톱(macOS · Windows) Drag & Drop / `⌘V` 이미지·텍스트 즉시 추출**
   - 앱 창에 스크린샷이나 텍스트를 떨구거나 붙여넣기 시 동일한 `QuickCaptureConfirmSheet`로 합류.
