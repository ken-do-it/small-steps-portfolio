# Small Steps · 자동화 테스트 3개

[English](./TESTING.md)

프로젝트를 만들고 나서 코드 검토용으로 추가한 회귀 테스트입니다. Windows에서 아래 공개 코드에 테스트 파일을 추가해 실행했습니다. 첫 설치에는 인터넷이 필요합니다. 운영 키, 개인 데이터, .env 파일은 필요 없습니다.

검증한 소스 · [ab303e5](https://github.com/ken-do-it/small-steps-portfolio/tree/ab303e5bbff91562da4491a3ba8879e0bb6ce63f)  
Flutter 3.44.9 · Dart ^3.12.2  
테스트 코드 · [test/calendar_mission_test.dart](./test/calendar_mission_test.dart)

## 저장소 최상위에서 실행

현재 폴더에 test 폴더와 위 테스트 파일이 있는지 확인하세요.

~~~sh
flutter pub get --enforce-lockfile
flutter test --no-pub --reporter expanded test/calendar_mission_test.dart
~~~

성공 기준 · **+3: All tests passed!** · 종료 코드 0. 테스트 수가 예상보다 적거나 건너뛴 항목이 있으면 결과를 다시 확인하세요.

## 확인할 동작

- 일정 미리보기만으로 미션이 저장되지 않습니다.
- 화면을 다시 그리기 전에 두 번 눌러도 미션은 한 번만 저장됩니다.
- 제목이 같아도 일정 ID가 다르면 각각 별도의 미션으로 저장됩니다.

## 검증 범위

공개 버전 1.3.6+36의 위젯에 가상 계정과 테스트용 SharedPreferences를 사용합니다. 에뮬레이터가 필요 없습니다. 실제 Google Calendar, 클라우드 동기화, Android 빌드 35에서 확인한 반복 일정 오류나 스토어 배포는 검증 범위에 포함되지 않습니다.

## 실행이 안 될 때

패키지 버전 충돌 시 flutter --version으로 SDK를 확인하고 잠금 파일을 유지한 채 위 버전에서 재시도하세요.

실패하면 첫 실패 항목과 예상값·실제값을 비교하고 위 소스 버전과 일치하는지 확인하세요.
