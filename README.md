# 법인카드 영수증 등록 앱 (gw_card)

사내 그룹웨어에 법인카드 사용 내역을 등록하는 Flutter 앱입니다.
종이 영수증을 촬영하면 서버의 AI가 내용을 읽어 양식을 채우고, 사용자가 확인·수정한 뒤 등록합니다.

> 서버(그룹웨어 쪽 앱 API)는 이 저장소에 포함되어 있지 않습니다.

## 기능

- 그룹웨어 계정 로그인 (2단계 인증 지원), 토큰으로 30일 자동 로그인 — 비밀번호는 저장하지 않음
- ML Kit 문서 스캐너로 영수증 촬영 (테두리 자동 인식·원근 보정), 갤러리 선택, 사진 없이 직접 입력
- AI 분석 결과(카드·사용일·거래처·품명·금액) 확인·수정, 전에 쓴 품명 추천, 중복 등록 경고
- 월별 달력과 날짜별 내역, 영수증 없는 내역 표시, 카드별 필터
- 라이트 / 다크 / 시스템 화면 모드

## 빌드

Flutter 3 (Dart 3.10 이상)

```bash
flutter pub get
cp config/server.example.json config/server.json   # 그룹웨어 주소 입력 (저장소에 올라가지 않음)
flutter run --dart-define-from-file=config/server.json
```

서버 주소 없이 빌드하면 로그인 화면의 **서버 설정**에서 직접 입력합니다.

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
  services/   영수증 촬영 (문서 스캐너 → 1568px JPEG로 축소)
  ui/         테마(색상·다크 모드), 공용 위젯
tool/icon/    앱 아이콘 생성 스크립트 (`dart run flutter_launcher_icons`)
```

만든이: jslee
