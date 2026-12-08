# 15주차 배포 및 동작 확인

확인일: 2026-12-08 (한국 시간)

## 웹 배포 확인

- 주소: https://med-helper-week15.sweet-slug-3831.chatgpt.site
- Sites 버전 1, 배포 상태 `succeeded`.
- 본인 ChatGPT 계정만 접근하도록 비공개 배포. 로그인하지 않은 직접 접속에서는 로그인 화면을 확인했다.
- `/`, `/flutter_bootstrap.js`, `/main.dart.js`, `/manifest.json`이 배포 서버에서 HTTP 200으로 응답했다.
- 배포본을 로컬의 임시 QA 중계로 읽어 브라우저 테스트했다. 서비스 인증 정보는 메모리에서만 사용했다.
- 390×844 세로 화면: 약 등록, 오늘 목록, 먹었음 체크, 새로고침 후 체크 유지, 최근 기록을 확인했다.
- 844×390 가로 화면: 사진 등록 폼과 스크롤 배치를 확인했다.
- 합성 사진 `test-images/3-label-vitd.jpg`를 웹의 앨범 선택으로 업로드했다. 배포된 프록시와 실제 gemma4를 거쳐 `고함량 비타민D 50,000IU`가 폼에 채워지고, 확인 후 등록하라는 안내가 표시됐다.
- 브라우저 콘솔에서 수집된 오류·경고는 없었다.
- 기기 크기 검사는 Chromium 기반 브라우저에서 진행했다. 실제 iPhone Safari 검증은 수행하지 않았다.

## 안드로이드 앱 확인

- `flutter build apk --release` 성공. 버전 1.0.0 (1), 최소 Android API 24.
- APK: https://github.com/Hyeyyyy/ai-course/releases/download/week15-v1.0.0-test-20261208/med-helper-week15.apk
- Pixel 8 에뮬레이터, Android 17 / API 37에서 `adb install -r` 성공 후 앱 실행을 확인했다.
- 오늘, 약 관리, 기록 세 화면이 표시됐고, 업데이트 설치 후 기존 등록·복용 체크가 남아 있었다.
- `android-history.png`에 설치 후 기록 화면을 저장했다.
- 수집한 AndroidRuntime/flutter 오류 로그에는 오류가 없었다.
- 기존 개발용 테스트 키로 서명한 APK이며 스토어 배포는 수행하지 않았다.

## 자동 검사

- `flutter analyze`: 문제 없음.
- `flutter test`: 기존 단위·위젯 테스트 23개 통과.
- `node --test week15/hosting/worker.test.mjs`: 프록시 검증 3개 통과.
- `flutter build web --release --base-href / --dart-define=GEMMA_URL=/api/gemma`: 성공.

## 실제 휴대폰에서 남은 확인

USB 또는 무선 디버깅으로 연결된 실제 휴대폰은 없었다. 따라서 사용자의 Android·iPhone에 직접 설치·접속하거나 실제 카메라를 테스트하지 못했다.

1. 휴대폰에서 웹 주소를 열고 소유자 ChatGPT 계정으로 로그인한다.
2. 테스트용 항목 하나를 등록하고 먹었음 체크 후, 브라우저를 다시 열어 유지되는지 확인한다.
3. 사진 찍기 또는 앨범에서 합성 라벨을 선택해 칸이 채워지는지 확인한다.
4. Android는 APK를 설치해 같은 흐름을 확인한다. iPhone은 웹으로 사용하며 iOS 네이티브 앱은 이번에 빌드하지 않았다.

브라우저·APK·다른 휴대폰 간 데이터는 동기화하지 않는다. 사진 선택 시에만 사진이 실습 서버로 전달되며, 저장 버튼을 누르기 전에는 복용 항목으로 등록하지 않는다.
