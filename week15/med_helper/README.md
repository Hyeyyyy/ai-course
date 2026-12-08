# 복용 도우미 (Flutter)

`week15/test.html`(약·영양제 복용 도우미 웹 페이지)을 Flutter 앱으로 옮긴 것입니다.

## 휴대폰에서 사용

- 웹(iPhone·Android): https://med-helper-week15.sweet-slug-3831.chatgpt.site
  - 사이트 소유자의 ChatGPT 계정으로 로그인합니다.
  - 휴대폰 브라우저의 홈 화면 추가 기능으로 앱처럼 열 수 있습니다.
- Android 테스트 APK: https://github.com/Hyeyyyy/ai-course/releases/download/week15-v1.0.0-test-20261208/med-helper-week15.apk
  - 기존 테스트 키로 서명한 직접 설치용 APK입니다. 스토어 등록용 서명은 아닙니다.
- 기록은 사용하는 기기·앱·브라우저 안에 저장되며 서로 동기화되지 않습니다.
- 배포와 검증 범위: [`../deployment/verification.md`](../deployment/verification.md)

웹에서 사진을 읽을 때는 같은 사이트의 `/api/gemma`를 사용합니다. 원래 실습 서버는
브라우저의 CORS 사전 요청을 허용하지 않아 `../hosting/worker.mjs`가 고정 주소로 중계합니다.
Android 앱은 실습 서버를 직접 호출합니다.

웹을 다시 빌드하려면:

```powershell
flutter build web --release --base-href / --dart-define=GEMMA_URL=/api/gemma
```

Sites에 배포할 파일은 저장소 루트에서 다음 명령으로 준비합니다. 이후 Sites의 소스 저장·배포 도구를 사용합니다.

```powershell
node week15/hosting/build-site.mjs "<Sites checkout의 절대 경로>"
```

## 기능

- **오늘** 탭: 오늘 먹을 것을 시간대별로 묶어 보여 주고, 하나씩 "먹었음" 체크 (체크한 시각 표시)
- **약 관리** 탭: 약 등록(이름, 1회 양, 주기: 매일 / N일마다 / 요일 지정, 시간대, 식전·식후, 시작일), 전체 목록, 삭제
  - **사진으로 채우기**: 약 봉투나 라벨을 찍거나 고르면 실습 서버의 gemma4가 읽어 칸을 채운다. 확인 후 "등록"을 눌러야 저장된다.
- **기록** 탭: 최근 14일 동안 먹은 것 / 빠뜨린 것
- 오늘 먹는 날 계산은 코드가 한다 (N일마다는 `시작일부터 지난 날 수 % N == 0`, 요일 지정은 요일 비교)
- 저장: `shared_preferences`로 폰 안에 저장 (앱을 껐다 켜도 남음)

## 파일

- `lib/main.dart`: 화면 (오늘 / 약 관리 / 기록 탭, 등록 폼)
- `lib/medication.dart`: 약 데이터, 오늘 먹는 날 계산, 먹었음 기록
- `lib/gemma.dart`: gemma4 호출 (`ask`, `parseJson`, 사진 줄이기), 모델 답을 등록 칸 값으로 정리
- `lib/storage.dart`: 저장/불러오기
- `test/`: 단위·화면 테스트 23개 (`flutter test`)
- `test_live/`: 실제 gemma4 서버에 `../test-images/` 사진을 보내 보는 확인 (`flutter test test_live`)

## 실행

```powershell
flutter pub get
flutter analyze
flutter test
```

Android 폰에서 실행 (USB 디버깅 켠 폰을 연결한 뒤):

```powershell
flutter run
```

APK 만들어 폰에 설치:

```powershell
flutter build apk --release
```

`build\app\outputs\flutter-apk\app-release.apk`를 폰으로 옮겨 설치합니다 (출처를 알 수 없는 앱 설치 허용 필요).
