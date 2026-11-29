# AI Gatekeeper Worker (Stateless — Zero DB)

클라이언트 앱에 Gemini API 결제 키를 직접 내장하지 않기 위한 초경량 무상태 중계 워커입니다.
사용자 일정 데이터나 개인정보는 일절 저장하지 않습니다.

## 역할
1. 정식 앱 요청 검증 및 Gemini Flash API 중계 (`/parse-schedule`)
2. Windows 데스크탑 등 교차 OS 구독 확인용 RevenueCat REST 검증 (`/verify-entitlement`)
