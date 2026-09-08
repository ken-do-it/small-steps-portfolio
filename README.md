# Small Steps · 작은 발자국

**일정과 성장 미션을 구분하는 Flutter 할 일·다이어리 앱**

[Kijin Lee / 이기진](https://github.com/ken-do-it) · Android closed testing · Source snapshot: `1.3.6+36`

## Product idea

할 일을 기록하고 작은 성장을 돌아보는 앱입니다. 캘린더에 들어온 모든 일정이 성장 목표는 아니라는 점을 중요하게 생각했습니다. 여행이나 휴가 일정은 일정으로 유지하고, 사용자가 원할 때 미션으로 전환하는 방향을 선택했습니다.

## My role & AI assistance

개인 프로젝트의 목적과 동작 규칙을 정하고, 실제 Android 앱을 사용하며 오류를 보고하고 수정 결과를 확인했습니다. ChatGPT·Claude·Codex가 코드 생성과 디버깅에 상당 부분 참여했습니다.

I used AI to help implement the app, while defining requirements, challenging proposals that did not fit the product, and checking fixes on the device. This portfolio does not claim that all code was independently hand-written.

## Decision 1: schedules are not automatically goals

- **문제:** 캘린더의 비행·휴가 같은 일정까지 할 일로 들어오면 성장 기록의 의미가 흐려집니다.
- **검토한 대안:** 규칙으로 자동 분류하기, AI로 분류하기, 사용자가 다시 입력하기.
- **판단:** 규칙은 예외가 많고, AI는 비용·지연·복잡도를 더하며, 재입력은 사용자 부담이 큽니다.
- **선택:** 일정과 미션을 구분하고 필요한 일정만 선택적으로 미션으로 전환합니다.
- **설명할 코드:** `lib/main.dart`의 일정 표시와 미션 전환 흐름, `lib/cloud_account.dart`의 캘린더 연동 경계.

## Decision 2: duplicate items after sync

- **문제:** 앱에서 보이는 반복 항목 수와 서버의 항목 수가 달랐습니다.
- **내가 한 일:** 실제 증상을 보고하고, 이전 삭제 작업의 범위를 설명해 원인 추정을 바로잡았습니다.
- **AI가 도운 구현:** 같은 ID의 항목 중복 제거와 동기화 진단 정보 추가.
- **확인:** 수정된 build 35를 업로드하고 중복 문제가 해결되었음을 실제 사용으로 확인했습니다. 이후 릴리스 빌드에서 진단 표시를 숨기는 변경이 포함되었습니다.
- **한계:** 이 확인이 모든 동기화 충돌 상황을 검증했다는 뜻은 아닙니다.

## Code review map

| Area | Entry point |
|---|---|
| App UI, tasks, recurrence and growth experience | `lib/main.dart` |
| Accounts, calendar and cloud integration | `lib/cloud_account.dart` |
| Database ownership and conflict rules | `supabase/migrations/` |
| Server-side account deletion and token refresh | `supabase/functions/` |
| Existing automated checks | `test/`, `supabase/tests/` |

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
