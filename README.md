# Small Steps · 작은 발자국

[이기진 · Kijin Lee](https://github.com/ken-do-it) · [이력서](https://kenjustdoit.com/#/resume) · [Resume](https://kenjustdoit.com/en/#/resume) · [한국어 사례](https://kenjustdoit.com/#/project/steps) · [Case study](https://kenjustdoit.com/en/#/project/steps) · [코드 · Code](https://github.com/ken-do-it/small-steps-portfolio/blob/main/lib/main.dart#L2151) · [kenjustdoitkr@gmail.com](mailto:kenjustdoitkr@gmail.com)

**2026년 9월 Google Play 비공개 테스트** · 개인 Flutter 앱 · 일정 전환 방식 설계와 Android 동기화 수정 검증

**Google Play closed testing in September 2026** · Personal Flutter app · Designed the calendar workflow and verified a sync fix on Android

[Run 3 widget tests](./TESTING.md) · [위젯 테스트 3개 실행](./TESTING.ko.md)

<!-- career-links -->
## 공개 코드에서 확인할 부분 · In the public snapshot

### [중복 할 일 처리 / Duplicate tasks](https://github.com/ken-do-it/small-steps-portfolio/blob/main/lib/main.dart#L1352-L1401)

제목이 같은 별개의 할 일을 지우지 않도록 같은 ID를 가진 항목만 병합합니다. 저는 동기화 전후의 상태와 반복 일정 삭제 범위를 전달하고 Android 빌드 35에서 중복이 사라진 것을 확인했습니다.

The fix merges only entries with the same ID, preserving distinct tasks with identical titles. I reported the sync state and which occurrences I had deleted, then verified the fix on Android build 35.

<!-- career-links -->

## 일정을 미션으로 바꿀 때 · When an event becomes a mission

항공편이나 휴가도 캘린더에 표시되지만 목표에 포함할지는 사용자에게 맡겼습니다. 사용자가 선택한 일정만 미션이 되고, 이미 연결된 일정은 ID로 확인합니다.

Flights and holidays still appear on the calendar. Users decide which events count as goals, and the app checks the event ID before adding a mission.

- [Calendar integration](lib/cloud_account.dart#L306) → [일정 선택 · Create a mission](lib/main.dart#L2151) · 이미 연결된 이벤트 ID를 확인합니다. The app checks whether the event is already linked before creating a task.
- [중복 처리 · Duplicate IDs](lib/main.dart#L1352-L1401) · 같은 ID의 항목을 병합하고 원본을 백업하는 경로입니다. Follow conflict resolution and the on-device backup of duplicate data.

[공개 범위 · Source snapshot](PUBLICATION.md) · [소개 사이트 · Website repository](https://github.com/ken-do-it/small-steps-app)

아래 실행 안내는 공개용 Flutter 소스 기준입니다. The setup below applies to the curated Flutter snapshot, separate from the store release pipeline.

## 선택 기준 · Why opt in?

규칙으로 일정을 자동 분류하면 예외가 많고, AI 분류는 비용과 대기 시간이 늘어납니다. 매번 다시 입력할 필요 없이 기존 일정에서 미션을 만드는 방식을 택했습니다.

Rules struggled with exceptions, and an AI classifier would add cost and latency. Letting people choose an existing event avoids making them type it again.

## Android 동기화 확인 · Checking sync on Android

삭제 당시 ‘이후 일정’을 선택한 점을 추가로 전달해 재현 조건을 좁혔습니다. 기기에서 확인한 빌드는 35이며 공개 소스는 이후 버전인 `1.3.6+36`입니다. 구현과 디버깅에는 AI 도구의 도움을 폭넓게 받았습니다.

I narrowed down the steps by clarifying that I had selected future occurrences when deleting a task. I tested build 35 on Android. The public snapshot is a later version, `1.3.6+36`. I used AI tools extensively for implementation and debugging.

## Stack

Flutter / Dart · SharedPreferences · flutter_secure_storage · Supabase · Google Calendar integration

## Development setup

Use a Flutter SDK containing Dart compatible with `^3.12.2` (see `pubspec.yaml`). The Android application was the tested target; this snapshot does not claim iOS release readiness.

```bash
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=SUPABASE_URL=https://YOUR-DEV-PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR-DEV-PUBLISHABLE-KEY
```

Configure your own development Supabase project, database schema, OAuth callback and functions before using account/calendar features. The source callback scheme is `com.smallsteps.tododiary://login-callback`. Server OAuth secrets belong in the server environment, never in Dart defines. Android release signing credentials are not included. A fresh checkout may need the standard Flutter/Android generated tooling to be restored for the installed SDK.

The three calendar widget tests passed on the public snapshot with the review tests added. The full suite, platform builds and live integrations were outside this check.

## Snapshot scope

Based on source commit `6066a52` (version `1.3.6+36`). Production backend identifiers have been replaced with build-time configuration. Internal development notes, store submissions, screenshots and unrelated React prototype files are excluded. The original application repository remains private.

See [PUBLICATION.md](PUBLICATION.md). This repository is for source review and discussion, not the store release pipeline.
