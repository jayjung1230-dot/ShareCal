# 모듈 12: 🩺 교대 · 유연 근무표 & 월별 근무시간·수당 집계 설계서

> **버전**: v1.0 (2026-12-06 구현 완료 · `v1.0.0+16`)  
> **활성화 방식**: 선택형 독립 탭 (기본 OFF → **더보기 > 🩺 교대 · 유연 근무표 탭 사용** 토글로 활성화)  
> **구현 파일**:
> - [shift_models.dart](../../apps/calendar_app/lib/domain/models/shift_models.dart) — 순수 Dart 도메인 모델(`ShiftTypePreset`, `kDefaultShiftPresets`, `ShiftAssignment`, `ShiftPayConfig`, `ShiftMonthlySummary`) 및 `ShiftLaborEngine`
> - [app_state_controller_shift.dart](../../apps/calendar_app/lib/data/local/app_state_controller_shift.dart) — `_AppStateShiftMixin` (`setEnableShiftTab`, `assignShiftToDate`, `assignCustomShiftToDate`, `applyShiftPattern`, `clearShiftOnDate`, `saveShiftPreset`, `deleteShiftPreset`, `updateShiftPayConfig`)
> - [shift_schedule_view.dart](../../apps/calendar_app/lib/features/shift/shift_schedule_view.dart) — 1탭 근무 도장 · 매 입력 시 1탭 식사/휴게 선택 · 패턴 자동 채우기 · 월별 달력 그리드 · 월별 근무시간 & 예상 수당 요약 카드 · 상단 `[공유]` 버튼
> - [shift_share_card_dialog.dart](../../apps/calendar_app/lib/features/shift/shift_share_card_dialog.dart) — **월별 근무표 1장 공유 카드** (`RepaintBoundary` 2.5x PNG 이미지 공유 + 카톡/문자 텍스트 복사, 급여·예상 수당은 프라이버시 보호를 위해 자동 숨김)
> - [google_lww_client.dart](../../apps/calendar_app/lib/data/google_cloud/google_lww_client.dart) & [ics_and_backup_service.dart](../../apps/calendar_app/lib/domain/calendar_engine/ics_and_backup_service.dart) — Google Drive `appDataFolder` LWW 병합 및 JSON 백업 Schema v4 자동 포함

## 1. 핵심 기능 및 사용자 요구사항 반영
1. **1탭 근무 도장 & 커스텀 프리셋**:
   - 기본 도장 5종: `D 주간(07:00~15:30)`, `E 오후(14:30~23:00)`, `N 심야(22:30~07:30 익일)`, `근무(09:00~18:00)`, `OFF 휴무`.
   - `[+ 도장 추가]` 및 도장 길게 누르기로 출근/퇴근 시각·기본 휴게시간·색상·휴무 여부를 자유롭게 추가·수정·삭제.
2. **입력 시 1탭 식사·휴게시간 선택 (전역 설정 고정 배제)**:
   - 날짜마다 점심만(1시간), 점심+저녁(1.5시간), 30분, 2시간, 휴게 없음이 달라지는 현실을 반영하여, **도장 입력 바 및 일자 상세 시트에서 즉시 1탭 버튼(`프리셋 기본 | 없음 | 30분 | 1시간 | 1.5h (점심+저녁) | 2시간`)으로 공제**하도록 설계.
3. **주/월 교대 패턴 자동 채우기 (`🔁 패턴 채우기`)**:
   - 도장을 순서대로 탭해 패턴(예: `D-D-E-E-N-N-OFF-OFF`)을 만들고 시작일·기간(1주/2주/1개월)·식사/휴게시간을 선택해 일괄 배정.
4. **근로기준법 제56조 기준 월별 근무시간 & 선택형 예상 수당 계산 (`ShiftLaborEngine`)**:
   - **익일 근무 자동 처리**: `endMinutes <= startMinutes`이면 익일 종료(`+1440분`)로 계산.
   - **심야(22:00~06:00) 정확 공제**: 식사·휴게시간은 비심야 구간에서 우선 공제한 뒤 초과분만 심야 구간에서 공제.
   - **주간 + 심야 = 총 실근무 일치**: `regularDayMinutes = totalNetMinutes - nightMinutes`로 직관적 합계 일관성 유지.
   - **휴일 자동 감지**: 일요일 및 한국 공휴일(`CalendarLayoutEngine.getKoreanHoliday`) 자동 판별.
   - **선택형 급여 설정 (`⚙ 급여 설정`) — 월급제(풀타임) / 시급제(파트타임) 2모드**:
     - **월급제 (풀타임)**: 월급(통상임금) ÷ 월 기준 소정근로시간(기본 209h)으로 통상시급을 산출해 5인 이상 사업장 선택 시 연장(1.5x)·심야(+0.5x)·휴일(1.5x/2.0x) 예상 추가 가산수당을 계산.
     - **시급제 (파트타임 · 시간제)**: 시급 입력 + **주휴수당 자동 계산 토글(주 15시간 이상 주별 비례 산출)** + **5인 이상 사업장 가산 토글**을 제공하며, 기본급(1.0x) 중복 없이 순수 가산분(+0.5x/+1.0x)만 합산해 **이번 달 예상 총 급여**를 계산.
     - 금액 미입력 시 근무 일수·시간만 깔끔하게 표시하며, 공유 카드(PNG/텍스트)에는 급여·수당 정보를 절대 노출하지 않음.
