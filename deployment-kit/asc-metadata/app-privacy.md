# App Privacy (App Store) / 데이터 보안 (Google Play) 답변

App Store는 이 항목을 바꾸는 공개 API가 없어서 App Store Connect에서 직접 입력한다.
Google Play는 API(`applications.dataSafety`)로 올릴 수 있다. 전체 답변을 CSV로 덮어쓰는 방식이라 Play Console에서 내보낸 현재 CSV를 고쳐서 써야 한다(스크립트는 아직 없음, 2026-12-16 확인).
아래는 2026-12-09 Firebase Analytics 추가 이후 기준이다.

## SDK별로 수집하는 데이터

| SDK | 수집 데이터 | 용도 |
|---|---|---|
| 자체 이벤트 (`/api/events`) | 무작위 설치 ID, 플랫폼, 앱 버전, 이벤트 이름 | 분석 |
| Google Analytics for Firebase | 앱 인스턴스 ID, 기기 모델·OS·앱 버전, 언어, IP 기반 대략적 국가·지역, 세션, 이벤트 | 분석 |
| Firebase Crashlytics | 크래시 로그, 기기 모델·OS·앱 버전, 설치 ID | 분석, 앱 기능 |
| AdMob (광고 보고 Pro 효과 1회 사용) | 광고 식별자, 기기 정보, 광고 상호작용 | 서드파티 광고 |
| 로그인 (Apple/Google/Kakao) | 이름, 이메일, 사용자 ID | 앱 기능 |
| FCM 푸시 | 푸시 토큰 | 앱 기능 |
| 자동 자막 (`/api/captions/transcribe` → Gemini API) | 영상 클립의 오디오(최대 5분), 저장하지 않음 | 앱 기능 |
| AI 장면 자막 (`/api/captions/scene` → Gemini API) | 1초 1장으로 줄인 영상 화면(앞 60초, 소리·위치 정보 없음), 저장하지 않음 | 앱 기능 |

설정:
- Analytics에 사용자 ID(`setUserId`)를 넣지 않는다 → 사용자와 **연결되지 않음**
- 광고 개인화 신호 끔 (iOS `GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS`, Android `google_analytics_default_allow_ad_personalization_signals`)
- iOS IDFV 수집 끔, ATT(추적 권한) 요청 없음 → Analytics는 **추적에 사용하지 않음**
- 디버그 빌드는 Analytics 수집 끔 (`AnalyticsService.enabled`)

## App Store Connect → 앱 → App Privacy

기존 답변(로그인, 푸시, AdMob 등)은 그대로 두고 아래를 **추가**하거나 용도에 **Analytics**를 체크한다.

| 데이터 유형 | 용도 | 사용자와 연결 | 추적 |
|---|---|---|---|
| Identifiers → Device ID | Analytics (+ 기존 Third-Party Advertising 유지) | 아니요 | Analytics 용도는 아니요 |
| Usage Data → Product Interaction | Analytics | 아니요 | 아니요 |
| Diagnostics → Crash Data | Analytics, App Functionality | 아니요 | 아니요 |
| Location → Coarse Location (IP 기반 국가·지역) | Analytics | 아니요 | 아니요 |

입력 후 **게시(Publish)** 를 눌러야 반영되고, 게시하지 않으면 버전 제출이 막힌다.

## Google Play Console → 앱 콘텐츠 → 데이터 보안

| 데이터 유형 | 수집 | 공유 | 용도 | 선택 사항 |
|---|---|---|---|---|
| 앱 활동 → 앱 상호작용 | 예 | 아니요 (Google은 서비스 제공업체) | 분석 | 아니요 |
| 앱 정보 및 성능 → 비정상 종료 로그, 진단 | 예 | 아니요 | 분석, 앱 기능 | 아니요 |
| 기기 또는 기타 ID | 예 | 예 (AdMob) | 분석, 광고 | 아니요 |
| 위치 → 대략적인 위치 | 예 | 아니요 | 분석 | 아니요 |

- 데이터는 전송 중 암호화됨: 예
- 개인정보 처리방침 URL: `/privacy` (2026-12-09 개정본에 Firebase Analytics·Crashlytics 반영)

## 자동 자막 (2026-12-10 추가, Gemini 클라우드 인식)

오디오는 서버를 거쳐 Gemini API로만 가고 저장하지 않는다(일시 처리).

- App Store Connect: **User Content → Audio Data** 추가 · 용도 App Functionality · 사용자와 연결 안 됨 · 추적 아님
- Google Play: **오디오 → 음성 또는 소리 녹음** · 수집 예 · 공유 아니요 (Google은 서비스 제공업체) · **일시적으로 처리됨** 체크 · 용도 앱 기능 · 선택 사항 예 (기능을 쓸 때만)

## AI 장면 자막 (2026-12-16 추가, Gemini 클라우드 인식)

이 기능이 든 버전을 제출하기 전에 추가한다. 화면은 서버를 거쳐 Gemini API로만 가고 저장하지 않는다(일시 처리).

- App Store Connect: **User Content → Photos or Videos** 추가 · 용도 App Functionality · 사용자와 연결 안 됨 · 추적 아님
- Google Play: **사진 및 동영상 → 동영상**(사진 프로젝트도 있으니 **사진**도) · 수집 예 · 공유 아니요 (Google은 서비스 제공업체) · **일시적으로 처리됨** 체크 · 용도 앱 기능 · 선택 사항 예
