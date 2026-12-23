# Small Steps · 작은 발자국

[이기진 · Kijin Lee](https://github.com/ken-do-it) · [한국어 포트폴리오](https://kenjustdoit.com/#/project/steps) · [English portfolio](https://kenjustdoit.com/en/#/project/steps)

## 일정을 미션으로 바꿀 때 · When an event becomes a mission

항공편이나 휴가까지 성장 목표로 기록되지 않도록 사용자가 선택한 일정만 미션으로 바꾸게 했습니다. 반복 항목이 중복 표시됐을 때는 기기와 서버의 항목 수 차이를 보고하고 Android 수정 빌드에서 같은 증상이 사라졌는지 확인했습니다.

I chose an explicit conversion step because a flight or holiday isn’t necessarily a personal goal. When recurring items appeared twice, I reported the mismatch between device and server counts and checked the fix on Android. AI tools helped implement and debug the changes. My device check covered that specific symptom.

- [Calendar integration](lib/cloud_account.dart#L306) → [일정 선택 · Create a mission](lib/main.dart#L2151) · 이미 연결된 이벤트 ID를 확인합니다. The app checks whether the event is already linked before creating a task.
- [중복 처리 · Duplicate IDs](lib/main.dart#L1352-L1401) · 같은 ID의 항목을 병합하고 원본을 백업하는 경로입니다. Follow conflict resolution and the on-device backup of duplicate data.

[공개 범위 · Source snapshot](PUBLICATION.md) · [소개 사이트 · Website repository](https://github.com/ken-do-it/small-steps-app)

아래 실행 안내는 공개용 Flutter 소스 기준입니다. The setup below applies to the curated Flutter snapshot, separate from the store release pipeline.

## 선택 기준 · Why opt in?

규칙으로 일정을 자동 분류하면 예외가 많고, AI 분류는 비용과 대기 시간이 늘어납니다. 매번 다시 입력할 필요 없이 기존 일정에서 미션을 만드는 방식을 택했습니다.

Rules struggled with exceptions, and an AI classifier would add cost and latency. Letting people choose an existing event avoids making them type it again.

## Android 동기화 확인 · Checking sync on Android

ChatGPT, Claude, Codex가 코드 작성과 디버깅에 상당 부분 참여했습니다. 저는 이전 삭제 작업의 범위를 설명해 원인 추정을 바로잡고, 빌드 35를 기기에서 사용해 중복 표시가 사라진 것을 확인했습니다. 공개 소스는 이후 버전인 `1.3.6+36`입니다.

I clarified which items had been deleted during debugging and checked the fix in build 35. The public snapshot is version `1.3.6+36`. The original app repository remains private.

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

The commands above document the intended checks; this curated snapshot has not yet been compiled or tested with Flutter in the preparation environment.

## Snapshot scope

Based on source commit `6066a52` (version `1.3.6+36`). Production backend identifiers have been replaced with build-time configuration. Internal development notes, store submissions, screenshots and unrelated React prototype files are excluded. The original application repository remains private.

See [PUBLICATION.md](PUBLICATION.md). This repository is for source review and discussion, not the store release pipeline.
