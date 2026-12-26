# Small Steps · 3 automated tests

[한국어](./TESTING.ko.md)

I added these regression tests after the project for code review. I ran them on Windows against the public revision below with the test files added. Initial dependency installation requires internet access. No production keys, personal data or .env files are needed.

Tested source · [ab303e5](https://github.com/ken-do-it/small-steps-portfolio/tree/ab303e5bbff91562da4491a3ba8879e0bb6ce63f)  
Flutter 3.44.9 · Dart ^3.12.2  
Test source · [test/calendar_mission_test.dart](./test/calendar_mission_test.dart)

## Run from the repository root

Check that the test directory contains the test file linked above.

~~~sh
flutter pub get --enforce-lockfile
flutter test --no-pub --reporter expanded test/calendar_mission_test.dart
~~~

Success · **+3: All tests passed!** · Exit code 0. Check the count and confirm that no tests were skipped.

## What to verify

- Previewing a calendar event creates no mission.
- Two taps before the next frame save only one mission.
- Events with identical titles and different IDs remain separate missions.

## Scope

The tests exercise widgets from the 1.3.6+36 snapshot with a fake account and mock SharedPreferences. No emulator is required. They do not cover Google Calendar, cloud sync, the recurring task issue checked manually in Android build 35 or store releases.

## Troubleshooting

For dependency conflicts, check flutter --version and retry with the SDK above, keeping pubspec.lock intact.

If an assertion fails, compare its expected and actual values and confirm the source revision above.
