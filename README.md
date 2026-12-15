# 법인카드 영수증 등록 앱 (gw_card)

사내 그룹웨어에 법인카드 사용 내역을 등록하는 Flutter 앱입니다.
종이 영수증을 촬영하면 서버의 AI가 내용을 읽어 양식을 채우고, 사용자가 확인·수정한 뒤 등록합니다.

> 서버(그룹웨어 쪽 앱 API)는 이 저장소에 포함되어 있지 않습니다.

| 로그인 | 홈 (달력·내역) | 영수증 확인 | 다크 모드 | 메뉴 | 업데이트 알림 |
|:---:|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/login.png" width="160"> | <img src="docs/screenshots/home.png" width="160"> | <img src="docs/screenshots/review.png" width="160"> | <img src="docs/screenshots/home_dark.png" width="160"> | <img src="docs/screenshots/menu.png" width="160"> | <img src="docs/screenshots/update.png" width="160"> |

<sub>스크린샷은 가짜 데이터로 동작하는 데모 모드(`--dart-define=GW_DEMO=true`)에서 찍었습니다.</sub>

## 설치

[Releases](https://github.com/jslee-2int/gw-card/releases/latest)에서 내려받습니다.
처음 로그인할 때 **서버 설정**에 회사 그룹웨어 주소를 입력합니다.

- **Android**: `gw-card-<버전>-arm64.apk` (64비트). 내려받아 바로 설치.
- **iOS**: `gw-card-<버전>-unsigned.ipa` (iOS 15 이상). 서명되지 않은 파일이라 바로 설치되지 않고,
  [AltStore](https://altstore.io)나 [Sideloadly](https://sideloadly.io) 같은 도구로 본인 Apple ID로 서명해 설치합니다
  (무료 Apple ID는 7일마다 다시 서명 필요). iOS에서는 문서 스캐너 대신 일반 카메라로 촬영합니다.

새 버전이 Releases에 올라오면 앱 홈 화면에 **새 버전 안내**가 뜹니다 (12시간에 한 번 확인, 메뉴 → 앱 버전에서 바로 확인).

## 기능

- 그룹웨어 계정 로그인 (2단계 인증 지원), 토큰으로 30일 자동 로그인 — 비밀번호는 저장하지 않음
- ML Kit 문서 스캐너로 영수증 촬영 (테두리 자동 인식·원근 보정), 갤러리 선택, 사진 없이 직접 입력
- AI 분석 결과(카드·사용일·거래처·품명·금액) 확인·수정, 전에 쓴 품명 추천, 중복 등록 경고
- 월별 달력과 날짜별 내역, 영수증 없는 내역 표시, 카드별 필터
- 라이트 / 다크 / 시스템 화면 모드
- GitHub Releases 기준 새 버전 알림

## 빌드

Flutter 3 (Dart 3.10 이상)

```bash
flutter pub get
cp config/server.example.json config/server.json   # 그룹웨어 주소 입력 (저장소에 올라가지 않음)
flutter run --dart-define-from-file=config/server.json
```

서버 주소 없이 빌드하면 로그인 화면의 **서버 설정**에서 직접 입력합니다.

데모 모드 (서버 없이 가짜 데이터, 촬영은 예시 영수증 이미지로 대체):

```bash
flutter run --dart-define=GW_DEMO=true
```

### 배포용 APK

```bash
flutter build apk --release --split-per-abi --target-platform android-arm64 \
  --dart-define-from-file=config/server.json
```

릴리스 서명 키 위치는 `key.properties` 파일로 지정합니다 (기본 `~/dev/keys/gw_card/key.properties`,
환경변수 `GW_CARD_KEY_PROPERTIES`로 변경). 키가 없으면 릴리스 빌드가 멈춥니다.

```properties
storePassword=...
keyPassword=...
keyAlias=gw_card
storeFile=/path/to/gw_card-release.jks
```

### 새 버전 배포

1. `pubspec.yaml`의 `version`을 올리고 푸시한다 (예: `1.1.0+3`). 앱은 이 버전과 Release 태그를 비교한다.
2. 서버 주소 없이 APK를 빌드한다 (공개 Release에 회사 주소가 들어가지 않게).
3. 태그 `v<버전>`으로 Release를 만들고 APK를 첨부한다.
4. Release가 발행되면 GitHub Actions(`.github/workflows/ios-ipa.yml`)가 macOS에서 IPA를 빌드해 같은 Release에 붙인다.
   앱은 자기 플랫폼용 파일(APK/IPA)이 붙은 뒤에만 새 버전을 알린다.

```bash
flutter build apk --release --split-per-abi --target-platform android-arm64
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk gw-card-1.1.0-arm64.apk
gh release create v1.1.0 gw-card-1.1.0-arm64.apk --title "v1.1.0" --notes "변경 내용"
```

## 테스트

```bash
flutter analyze
flutter test
```

## 구조

```
lib/
  api/        서버 API 클라이언트와 모델
  auth/       로그인 세션 (토큰은 기기 보안 저장소에)
  screens/    로그인 · 2단계 인증 · 홈(달력/내역) · 영수증 확인
  services/   영수증 촬영 (문서 스캐너 → 1568px JPEG로 축소), 업데이트 확인 (GitHub Releases)
  demo/       데모 모드용 가짜 API·영수증
  ui/         테마(색상·다크 모드), 공용 위젯
tool/icon/    앱 아이콘 생성 스크립트 (`dart run flutter_launcher_icons`)
```

만든이: jslee
