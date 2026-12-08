# 복용 도우미 (Flutter)

`week15/test.html`(약·영양제 복용 도우미 웹 페이지)을 Flutter 앱으로 옮긴 것입니다.

## 기능

- 약 등록: 이름(필수), 1회 양, 주기(매일 / N일마다 / 요일 지정), 시간대(아침·점심·저녁·자기 전), 식사 관계(식전·식후·상관없음), 시작일
- 오늘 먹을 약: 시작일과 주기로 코드가 계산 (N일마다는 `시작일부터 지난 날 수 % N == 0`, 요일 지정은 오늘 요일 비교)
- 전체 목록과 삭제 (삭제 전에 확인 창)
- 저장: `shared_preferences`로 폰 안에 저장. 앱을 껐다 켜도 남는다. 저장 형식(JSON)은 test.html의 localStorage `meds`와 같다.

## 파일

- `lib/main.dart`: 화면 (오늘 먹을 약, 등록 폼, 전체 목록)
- `lib/medication.dart`: 약 데이터와 "오늘 먹는 날인가" 계산
- `lib/storage.dart`: 저장/불러오기
- `test/widget_test.dart`: 주기 계산 단위 테스트 6개 + 화면 테스트 2개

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
