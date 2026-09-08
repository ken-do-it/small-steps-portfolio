import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:small_steps/main.dart';
import 'package:small_steps/cloud_account.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    binding.platformDispatcher.localesTestValue = const [Locale('ko')];
  });

  tearDown(binding.platformDispatcher.clearLocalesTestValue);

  test('동일 ID 정규화는 최신 내용과 날짜 취소를 보존하고 다른 ID는 유지한다', () {
    final early = DateTime.utc(2026, 9, 7, 10);
    final late = early.add(const Duration(minutes: 1));
    final old = TodoItem(
      id: 'a',
      title: '같은 제목',
      date: early,
      updatedAt: early,
      completedDates: {'2026-09-07'},
    );
    final newer = TodoItem(
      id: 'a',
      title: '수정 제목',
      date: early,
      updatedAt: late,
      dateChanges: {
        'c:2026-09-07': {'at': late.toIso8601String(), 'value': false},
      },
    );
    final separate = TodoItem(id: 'b', title: '수정 제목', date: early);
    for (final input in [
      [old, newer, separate],
      [newer, old, separate],
    ]) {
      final result = normalizeTodoIdentities(input);
      expect(result.length, 2);
      expect(result.first.title, '수정 제목');
      expect(result.first.completedDates, isEmpty);
      expect(result.last.id, 'b');
      expect(normalizeTodoIdentities(result).length, 2);
    }
  });

  test('로컬 중복 원본을 보존하고 저장 및 재로딩 시 ID는 유일하다', () async {
    final item = TodoItem(id: 'a', title: '보존할 내용', date: DateTime.now());
    final raw = jsonEncode([item.toJson(), item.toJson()]);
    SharedPreferences.setMockInitialValues({'small_steps_todos_v1': raw});
    final store = LocalTodoStore();
    await store.save(await store.load());
    expect((await store.load()).length, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LocalTodoStore.duplicateBackupKey), raw);
    await store.save(await store.load());
    expect(prefs.getString(LocalTodoStore.duplicateBackupKey), raw);
  });

  testWidgets('같은 ID의 반복 템플릿 18개를 읽어도 하루에는 한 번만 표시한다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final template = TodoItem(
      id: 'duplicated-template',
      title: '반복 중복 재현',
      date: DateTime.now(),
      repeatRule: RepeatRule.daily,
      dynamicRecurrence: true,
      seriesId: 'duplicated-template',
    );
    final store = _MemoryTodoStore(
      List.generate(18, (_) => TodoItem.fromJson(template.toJson())),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ko')],
        home: DiaryPage(todoStore: store),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('반복 중복 재현').evaluate().length, 1);
    expect(find.text('0개 완료 / 1개 예정'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('2주 다이어리 기본 화면이 표시된다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    expect(find.text('작은 발자국'), findsOneWidget);
    expect(find.text('오늘'), findsWidgets);
    expect(find.text('Lv.1'), findsOneWidget);
    expect(find.byKey(const Key('open-growth-page')), findsOneWidget);
  });

  testWidgets('한국어 영어 일본어 스페인어 로케일을 지원한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(
      app.supportedLocales.map((locale) => locale.languageCode),
      containsAll(['ko', 'en', 'ja', 'es']),
    );
    expect(
      Localizations.localeOf(tester.element(find.byType(DiaryPage))),
      const Locale('ko'),
    );
  });

  testWidgets('캘린더와 계정 문구가 영어 일본어 스페인어로 번역된다', (tester) async {
    const expectations = {
      'en':
          "Today's missions|5 events|2 more events|All day|Google Calendar connection is required.|Delete your account?",
      'ja': '今日のミッション|予定5件|他2件の予定|終日|Google Calendarへの接続が必要です。|アカウントを削除しますか？',
      'es':
          'Misiones de hoy|5 eventos|2 eventos más|Todo el día|Es necesario conectar Google Calendar.|¿Quieres eliminar tu cuenta?',
    };

    for (final entry in expectations.entries) {
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(entry.key),
          supportedLocales: const [Locale('en'), Locale('ja'), Locale('es')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => Text(
              [
                context.tr('오늘의 미션'),
                context.calendarEventCount(5),
                context.moreCalendarEvents(2),
                context.tr('종일'),
                context.tr('Google Calendar 연결이 필요합니다.'),
                context.tr('계정을 삭제할까요?'),
              ].join('|'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(entry.value), findsOneWidget);
    }
  });

  testWidgets('로그인 없이 사용 가능하다는 안내와 Google 로그인 선택지를 표시한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final account = _FakeCloudAccountService();
    addTearDown(account.dispose);

    await tester.pumpWidget(SmallStepsApp(accountService: account));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-account-dialog')));
    await tester.pumpAndSettle();

    expect(find.text('계정 및 클라우드 기능'), findsOneWidget);
    expect(find.textContaining('로그인하지 않아도'), findsOneWidget);
    expect(find.byKey(const Key('google-sign-in')), findsOneWidget);

    await tester.tap(find.byKey(const Key('google-sign-in')));
    await tester.pump();
    expect(account.signInCount, 1);
  });

  testWidgets('로그인한 계정 이름을 더보기 메뉴에 표시한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _FakeCloudAccountService(
      const CloudUser(
        id: 'signed-in-user',
        email: 'kevin@example.com',
        displayName: 'Kevin k',
      ),
    );
    addTearDown(account.dispose);

    await tester.pumpWidget(SmallStepsApp(accountService: account));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('더보기'));
    await tester.pumpAndSettle();

    expect(find.text('Kevin k · 로그인됨'), findsOneWidget);
  });

  testWidgets('무료 베타에서는 Google Calendar 연결을 제공한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final account = _FakeCalendarAccountService(
      const CloudUser(id: 'calendar-user', email: 'kevin@example.com'),
    );
    addTearDown(account.dispose);

    await tester.pumpWidget(SmallStepsApp(accountService: account));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-account-dialog')));
    await tester.pumpAndSettle();

    expect(find.textContaining('미션으로 추가한 항목만 성장'), findsOneWidget);
    expect(find.byKey(const Key('connect-google-calendar')), findsOneWidget);
    expect(account.calendarAuthorizationCount, 0);
    await tester.tap(find.byKey(const Key('connect-google-calendar')));
    await tester.pump();
    expect(account.calendarAuthorizationCount, 1);
  });

  testWidgets('Google 일정의 미션 추가는 즉시 체크 가능한 할 일을 만든다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final account = _FakeCalendarSyncAccountService(
      const CloudUser(id: 'calendar-sync-user', email: 'kevin@example.com'),
      [
        CalendarEvent(
          id: 'google-event-1',
          title: '운동하기',
          startsAt: DateTime(now.year, now.month, now.day, 18),
          endsAt: DateTime(now.year, now.month, now.day, 19),
          allDay: false,
        ),
      ],
    );
    addTearDown(account.dispose);

    await tester.pumpWidget(SmallStepsApp(accountService: account));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('더보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kevin@example.com · 로그인됨'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sync-google-calendar')));
    await tester.pumpAndSettle();

    expect(find.text('Google Calendar에서 일정 1개를 가져왔습니다.'), findsOneWidget);
    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getString(
        'small_steps_calendar_last_sync_calendar-sync-user',
      ),
      isNotNull,
    );

    await tester.tap(find.byTooltip('더보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kevin@example.com · 로그인됨'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sync-google-calendar')));
    await tester.pumpAndSettle();
    expect(find.text('최신 상태입니다. 변경된 일정이 없습니다.'), findsOneWidget);

    await tester.tap(find.byTooltip('더보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kevin@example.com · 로그인됨'));
    await tester.pumpAndSettle();
    expect(find.text('최근 동기화: 방금 전'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('add-mission-google-event-1')), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
    await tester.tap(find.byKey(const Key('add-mission-google-event-1')));
    await tester.pumpAndSettle();

    expect(find.byType(Checkbox), findsOneWidget);
    expect(find.text('운동하기'), findsOneWidget);
    expect(find.byKey(const Key('add-mission-google-event-1')), findsNothing);
    expect(find.textContaining('Google Calendar ·'), findsOneWidget);
  });

  testWidgets('모바일 달력을 아래로 당기면 Google Calendar를 동기화한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _FakeCalendarSyncAccountService(
      const CloudUser(id: 'pull-sync-user', email: 'kevin@example.com'),
      const [],
      connected: true,
    );
    addTearDown(account.dispose);

    await tester.pumpWidget(SmallStepsApp(accountService: account));
    await tester.pumpAndSettle();
    account.syncCount = 0;

    await tester.drag(
      find.byKey(const Key('calendar-pull-to-sync')),
      const Offset(0, 300),
    );
    await tester.pumpAndSettle();

    expect(account.syncCount, 1);
  });

  testWidgets('하루 보기 스와이프는 같은 주에서 선택 날짜만 하루 이동한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final todayKey =
        'portrait-day-${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final direction = now.weekday == DateTime.saturday ? -1 : 1;
    final adjacent = DateTime(now.year, now.month, now.day + direction);
    final adjacentKey =
        'portrait-day-${adjacent.year.toString().padLeft(4, '0')}-'
        '${adjacent.month.toString().padLeft(2, '0')}-'
        '${adjacent.day.toString().padLeft(2, '0')}';
    final selectedAdjacentKey =
        'portrait-selected-date-${adjacent.year.toString().padLeft(4, '0')}-'
        '${adjacent.month.toString().padLeft(2, '0')}-'
        '${adjacent.day.toString().padLeft(2, '0')}';
    expect(find.byKey(ValueKey(todayKey)), findsOneWidget);

    await tester.drag(
      find.byKey(const Key('portrait-calendar')),
      Offset(-240.0 * direction, 0),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(ValueKey(todayKey)), findsOneWidget);
    expect(find.byKey(ValueKey(adjacentKey)), findsOneWidget);
    expect(find.byKey(ValueKey(selectedAdjacentKey)), findsOneWidget);
  });

  testWidgets('클라우드 상태는 수동 동기화가 아니라 자동 확인 시각으로 안내한다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'small_steps_cloud_sync_cloud-user': true,
      'small_steps_cloud_last_sync_cloud-user': DateTime.now()
          .toUtc()
          .toIso8601String(),
    });
    final account = _FakeCloudAccountService(
      const CloudUser(id: 'cloud-user', email: 'kevin@example.com'),
    );
    final cloud = _MemoryTodoStore([]);
    addTearDown(account.dispose);

    await tester.pumpWidget(
      SmallStepsApp(accountService: account, cloudTodoStore: cloud),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-account-dialog')));
    await tester.pumpAndSettle();

    expect(find.text('최근 자동 확인: 방금 전'), findsOneWidget);
  });

  test('Google refresh token의 invalid_grant만 연결 해제로 분류한다', () {
    expect(
      isDefinitiveGoogleRefreshTokenFailure({'error': 'invalid_grant'}),
      isTrue,
    );
    expect(
      isDefinitiveGoogleRefreshTokenFailure('{"error":"invalid_grant"}'),
      isTrue,
    );
    expect(
      isDefinitiveGoogleRefreshTokenFailure({
        'error': 'temporarily_unavailable',
      }),
      isFalse,
    );
    expect(isDefinitiveGoogleRefreshTokenFailure('gateway timeout'), isFalse);
  });

  testWidgets('캘린더 미연결 상태에서 당겨서 동기화하면 연결 안내를 표시한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _FakeCalendarSyncAccountService(
      const CloudUser(id: 'not-connected-user', email: 'kevin@example.com'),
      const [],
    );
    addTearDown(account.dispose);

    await tester.pumpWidget(SmallStepsApp(accountService: account));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('calendar-pull-to-sync')),
      const Offset(0, 300),
    );
    await tester.pumpAndSettle();

    expect(find.text('Google Calendar 연결이 필요합니다.'), findsOneWidget);
    expect(account.syncCount, 0);
  });

  testWidgets('연결된 캘린더의 통신 실패는 재연결을 요구하지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _FakeCalendarSyncAccountService(
      const CloudUser(id: 'offline-user', email: 'kevin@example.com'),
      const [],
      connected: true,
    )..syncError = Exception('Network unavailable');
    addTearDown(account.dispose);
    await tester.pumpWidget(SmallStepsApp(accountService: account));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('calendar-pull-to-sync')),
      const Offset(0, 300),
    );
    await tester.pumpAndSettle();
    expect(find.text('Google Calendar 연결이 필요합니다.'), findsNothing);
    expect(find.text('동기화를 완료하지 못했습니다. 다시 시도해 주세요.'), findsOneWidget);
    expect(account.connected, isTrue);
  });

  testWidgets('초기 로딩 중 인증 복원은 같은 할 일을 중복 반영하지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'small_steps_cloud_sync_race-user': true,
    });
    final item = TodoItem(
      id: 'race-todo',
      title: '중복 방지 확인',
      date: DateTime.now(),
    );
    final local = _DelayedTodoStore([item]);
    final cloud = _MemoryTodoStore([item]);
    const user = CloudUser(id: 'race-user', email: 'kevin@example.com');
    final account = _FakeCloudAccountService(user);
    addTearDown(account.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ko')],
        home: DiaryPage(
          todoStore: local,
          cloudTodoStore: cloud,
          accountService: account,
        ),
      ),
    );
    await tester.pump();
    account._controller.add(user);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    local.ready.complete();
    await tester.pumpAndSettle();
    expect(find.text('중복 방지 확인'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('계정 삭제는 재확인 후에만 실행한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final account = _FakeCloudAccountService(
      const CloudUser(id: 'delete-user', email: 'kevin@example.com'),
    );
    addTearDown(account.dispose);

    await tester.pumpWidget(SmallStepsApp(accountService: account));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-account-dialog')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-cloud-account')));
    await tester.pumpAndSettle();

    expect(find.text('계정을 삭제할까요?'), findsOneWidget);
    expect(account.deleteCount, 0);
    await tester.tap(find.widgetWithText(TextButton, '취소'));
    await tester.pumpAndSettle();
    expect(account.deleteCount, 0);

    await tester.tap(find.byKey(const Key('delete-cloud-account')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '삭제'));
    await tester.pumpAndSettle();
    expect(account.deleteCount, 1);
  });

  testWidgets('사용자가 선택하면 로컬 일정을 빈 클라우드 저장소로 이전한다', (tester) async {
    final now = DateTime.now();
    final local = _MemoryTodoStore([
      TodoItem(id: 'local-cloud-1', title: '클라우드 이전 확인', date: now),
    ]);
    final cloud = _MemoryTodoStore([]);
    final account = _FakeCloudAccountService(
      const CloudUser(id: 'cloud-user', email: 'kevin@example.com'),
    );
    addTearDown(account.dispose);
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ko')],
        home: DiaryPage(
          todoStore: local,
          cloudTodoStore: cloud,
          accountService: account,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-account-dialog')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('enable-cloud-sync')));
    await tester.pumpAndSettle();

    expect(cloud.items.single.id, 'local-cloud-1');
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('small_steps_cloud_sync_cloud-user'), isTrue);
    expect(find.text('클라우드 동기화를 시작했습니다.'), findsOneWidget);
  });

  testWidgets('선택한 앱 언어를 저장하고 화면에 적용한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.language));
    await tester.pumpAndSettle();
    final spanish = find.widgetWithText(CheckedPopupMenuItem<String>, '스페인어');
    await tester.ensureVisible(spanish);
    await tester.tap(spanish);
    await tester.pumpAndSettle();

    expect(find.text('Pequeños Pasos'), findsOneWidget);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('small_steps_locale'), 'es');

    final addButton = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('add-'),
    );
    await tester.tap(addButton.first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Añadir tarea'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
  });

  testWidgets('주 시작 요일을 월요일로 변경할 수 있다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.calendar_view_week_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckedPopupMenuItem<bool>, '월요일 시작'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('small_steps_week_starts_monday'), isTrue);
  });

  testWidgets('빈 할 일 입력창을 취소해도 오류가 발생하지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();
    expect(find.text('취소'), findsOneWidget);

    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.add), findsWidgets);
  });

  testWidgets('페이지 전환 중 연속 입력에도 달력이 겹치지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    final nextButton = find.byTooltip('다음 2주');
    await tester.tap(nextButton);
    await tester.tap(nextButton);
    await tester.pump(const Duration(milliseconds: 180));

    expect(find.byIcon(Icons.add), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
  });

  testWidgets('현재 2주 달성률을 볼 수 있다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    expect(find.text('2주 기록 없음'), findsOneWidget);
    expect(find.byKey(const Key('open-growth-page')), findsOneWidget);
  });

  testWidgets('성장 여행 화면에 지역과 컨디션을 표시한다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('ko'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: [Locale('ko')],
        home: GrowthPage(completedCount: 0, fortnightRate: null),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('나의 성장 여행'), findsOneWidget);
    expect(find.text('정글 입구'), findsOneWidget);
    expect(find.text('이번 2주 컨디션: 여행 준비 중'), findsOneWidget);
    expect(find.text('목적지까지 0% 이동'), findsOneWidget);
    expect(find.text('다음 성장까지 발자국 100개'), findsOneWidget);
    final position = tester.widget<AnimatedAlign>(
      find.byKey(const Key('journey-character-position')),
    );
    expect(position.alignment, const Alignment(-0.82, 0.72));
  });

  testWidgets('2주 달성률만큼 캐릭터가 목적지로 이동한다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('ko'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: [Locale('ko')],
        home: GrowthPage(
          completedCount: 8,
          fortnightRate: .5,
          journeyProgress: .5,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('목적지까지 50% 이동'), findsOneWidget);
    expect(find.text('발자국 80개'), findsOneWidget);
    expect(find.text('다음 성장까지 발자국 20개'), findsOneWidget);
    expect(find.byKey(const Key('growth-footprint-points')), findsOneWidget);
    final position = tester.widget<AnimatedAlign>(
      find.byKey(const Key('journey-character-position')),
    );
    expect(position.alignment, const Alignment(0, 0.72));
  });

  testWidgets('할 일을 완료하면 발자국을 얻고 취소하면 원복된다', (tester) async {
    final now = DateTime.now();
    final todo = TodoItem(
      id: 'footprint-test',
      title: '10분 걷기',
      date: DateTime(now.year, now.month, now.day),
    );
    SharedPreferences.setMockInitialValues({
      'small_steps_todos_v1': jsonEncode([todo.toJson()]),
    });

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    final toggle = find.byKey(const ValueKey('todo-toggle-footprint-test'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await tester.pump();
    expect(find.text('발자국 10개를 얻었어요!'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('landscape-footprint-points')))
          .data,
      '발자국 10개',
    );

    await tester.tap(toggle);
    await tester.pump();
    expect(find.text('완료 취소 · 발자국 -10개'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('landscape-footprint-points')))
          .data,
      '발자국 0개',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('교체 가능한 저장소에서 일정을 불러오고 변경 내용을 저장한다', (tester) async {
    final now = DateTime.now();
    final store = _MemoryTodoStore([
      TodoItem(
        id: 'store-test',
        title: '저장소 분리 확인',
        date: DateTime(now.year, now.month, now.day),
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ko')],
        home: DiaryPage(todoStore: store),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('저장소 분리 확인'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('todo-toggle-store-test')));
    await tester.pump();

    expect(store.saveCount, 1);
    expect(store.items.single.done, isTrue);
    expect(tester.takeException(), isNull);
  });

  test('최초 동기화는 비어 있는 대상에만 로컬 기록을 이전한다', () async {
    final now = DateTime.now();
    final local = _MemoryTodoStore([
      TodoItem(id: 'local-1', title: '기존 로컬 기록', date: now),
    ]);
    final emptyCloud = _MemoryTodoStore([]);
    const migrator = TodoStoreMigrator();

    final migrated = await migrator.migrateIfDestinationIsEmpty(
      source: local,
      destination: emptyCloud,
    );

    expect(migrated.status, TodoMigrationStatus.migrated);
    expect(migrated.itemCount, 1);
    expect(emptyCloud.items.single.id, 'local-1');
    expect(local.items.single.id, 'local-1');

    final existingCloud = _MemoryTodoStore([
      TodoItem(id: 'cloud-1', title: '기존 클라우드 기록', date: now),
    ]);
    final skipped = await migrator.migrateIfDestinationIsEmpty(
      source: local,
      destination: existingCloud,
    );

    expect(skipped.status, TodoMigrationStatus.destinationNotEmpty);
    expect(existingCloud.items.single.id, 'cloud-1');
  });

  test('tombstone은 병합에서 삭제한 원격 할 일을 되살리지 않는다', () async {
    final deleted = TodoItem(
      id: 'deleted-offline',
      title: '삭제한 할 일',
      date: DateTime(2026, 9, 5),
      updatedAt: DateTime.utc(2026, 9, 5, 9),
    );
    final retained = TodoItem(
      id: 'retained',
      title: '유지할 할 일',
      date: DateTime(2026, 9, 5),
    );
    final merged = mergeTodoItemsWithTombstones(
      remoteItems: [deleted, retained],
      localItems: [retained],
      tombstones: [
        TodoTombstone(id: deleted.id, deletedAt: DateTime.utc(2026, 9, 5, 10)),
      ],
    );

    expect(merged.map((item) => item.id), contains('retained'));
    expect(merged.map((item) => item.id), isNot(contains('deleted-offline')));
  });

  test('두 기기에서 같은 할 일을 수정하면 최신 일반 필드가 우선한다', () {
    final older = TodoItem(
      id: 'shared',
      title: '오래된 제목',
      date: DateTime(2026, 9, 5),
      updatedAt: DateTime.utc(2026, 9, 5, 10),
    );
    final newer = TodoItem(
      id: 'shared',
      title: '최신 제목',
      date: DateTime(2026, 9, 6),
      priority: Priority.urgent,
      updatedAt: DateTime.utc(2026, 9, 5, 11),
    );

    final merged = mergeTodoItemsWithTombstones(
      remoteItems: [newer],
      localItems: [older],
    ).single;

    expect(merged.title, '최신 제목');
    expect(merged.date, DateTime(2026, 9, 6));
    expect(merged.priority, Priority.urgent);
  });

  test('반복 할 일 완료일과 제외일은 두 기기의 변경을 합친다', () {
    final remote = TodoItem(
      id: 'recurring',
      title: '반복',
      date: DateTime(2026, 9, 1),
      completedDates: {'2026-09-01'},
      excludedDates: {'2026-09-02'},
      updatedAt: DateTime.utc(2026, 9, 5, 10),
    );
    final local = TodoItem(
      id: 'recurring',
      title: '반복',
      date: DateTime(2026, 9, 1),
      completedDates: {'2026-09-03'},
      excludedDates: {'2026-09-04'},
      updatedAt: DateTime.utc(2026, 9, 5, 11),
    );

    final merged = mergeTodoItemsWithTombstones(
      remoteItems: [remote],
      localItems: [local],
    ).single;

    expect(merged.completedDates, {'2026-09-01', '2026-09-03'});
    expect(merged.excludedDates, {'2026-09-02', '2026-09-04'});
  });

  test('삭제와 수정이 충돌하면 더 최신 시각의 작업이 우선한다', () {
    final item = TodoItem(
      id: 'conflict',
      title: '수정됨',
      date: DateTime(2026, 9, 5),
      updatedAt: DateTime.utc(2026, 9, 5, 11),
    );

    final editWins = mergeTodoItemsWithTombstones(
      remoteItems: [item],
      localItems: const [],
      tombstones: [
        TodoTombstone(id: item.id, deletedAt: DateTime.utc(2026, 9, 5, 10)),
      ],
    );
    final deleteWins = mergeTodoItemsWithTombstones(
      remoteItems: [item],
      localItems: const [],
      tombstones: [
        TodoTombstone(id: item.id, deletedAt: DateTime.utc(2026, 9, 5, 12)),
      ],
    );

    expect(editWins.single.title, '수정됨');
    expect(deleteWins, isEmpty);
  });

  test('같은 시각의 다른 UTC 표기도 완료 취소가 우선한다', () {
    final completed = TodoItem(
      id: 'tie',
      title: 'tie',
      date: DateTime(2026),
      completedDates: {'2026-09-06'},
      dateChanges: {
        'c:2026-09-06': {'at': '2026-09-06T10:00:00Z', 'value': true},
      },
    );
    final cancelled = TodoItem(
      id: 'tie',
      title: 'tie',
      date: DateTime(2026),
      dateChanges: {
        'c:2026-09-06': {'at': '2026-09-06T10:00:00+00:00', 'value': false},
      },
    );
    for (final pair in [
      [completed, cancelled],
      [cancelled, completed],
    ]) {
      expect(
        mergeTodoItemsWithTombstones(
          remoteItems: [pair[0]],
          localItems: [pair[1]],
        ).single.completedDates,
        isEmpty,
      );
    }
  });

  test('fingerprint는 dateChanges와 내부 키 삽입 순서에 독립적이다', () {
    final first = TodoItem(
      id: 'hash',
      title: 'same',
      date: DateTime(2026),
      dateChanges: {
        'c:2026-09-06': {'at': '2026-09-06T10:00:00Z', 'value': false},
        'e:2026-09-07': {'at': '2026-09-06T11:00:00Z', 'value': true},
      },
    );
    final second = TodoItem(
      id: 'hash',
      title: 'same',
      date: DateTime(2026),
      dateChanges: {
        'e:2026-09-07': {'value': true, 'at': '2026-09-06T11:00:00Z'},
        'c:2026-09-06': {'value': false, 'at': '2026-09-06T10:00:00Z'},
      },
    );
    expect(todoContentFingerprint(first), todoContentFingerprint(second));
    second.dateChanges['c:2026-09-06'] = {
      'at': '2026-09-06T10:00:00Z',
      'value': true,
    };
    expect(
      todoContentFingerprint(first),
      isNot(todoContentFingerprint(second)),
    );
  });

  test('다른 기기의 삭제 기록은 오래된 로컬 항목을 제거한다', () {
    final stale = TodoItem(
      id: 'remote-delete',
      title: 'old',
      date: DateTime(2026),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    expect(
      mergeTodoItemsWithTombstones(
        remoteItems: [],
        localItems: [stale],
        tombstones: [
          TodoTombstone(
            id: stale.id,
            deletedAt: DateTime.utc(2026, 1, 2),
            syncedToServer: true,
          ),
        ],
      ),
      isEmpty,
    );
  });

  test('반복 완료 취소는 오래된 완료 기록과 합쳐도 유지된다', () {
    final old = TodoItem(
      id: 'undo',
      title: 'repeat',
      date: DateTime(2026),
      completedDates: {'2026-09-06'},
      updatedAt: DateTime.utc(2026, 9, 6, 9),
    );
    final undone = TodoItem(
      id: 'undo',
      title: 'repeat',
      date: DateTime(2026),
      updatedAt: DateTime.utc(2026, 9, 6, 10),
      dateChanges: {
        'c:2026-09-06': {'at': '2026-09-06T10:00:00.000Z', 'value': false},
      },
    );
    for (final pair in [
      [old, undone],
      [undone, old],
    ]) {
      final result = mergeTodoItemsWithTombstones(
        remoteItems: [pair[0]],
        localItems: [pair[1]],
      ).single;
      expect(result.completedDates, isEmpty);
      expect(
        TodoItem.fromJson(result.toJson()).dateChanges,
        result.dateChanges,
      );
    }
    expect(old.completedDates, {'2026-09-06'});
  });

  testWidgets('자동 조회 중 완료 변경은 늦게 도착한 서버 응답에 지워지지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'small_steps_cloud_sync_edit-race': true,
    });
    final item = TodoItem(
      id: 'edit-race-item',
      title: '수정 유지',
      date: DateTime.now(),
    );
    final local = _MemoryTodoStore([item]);
    final cloud = _ControlledCloudStore([item]);
    const user = CloudUser(id: 'edit-race', email: 'test@example.com');
    final account = _FakeCloudAccountService(user);
    addTearDown(account.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ko')],
        home: DiaryPage(
          todoStore: local,
          cloudTodoStore: cloud,
          accountService: account,
        ),
      ),
    );
    await tester.pumpAndSettle();
    cloud.blockNext = true;
    account._controller.add(user);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(cloud.waiting, isTrue);
    await tester.tap(find.byKey(const ValueKey('todo-toggle-edit-race-item')));
    await tester.pump();
    cloud.ready.complete();
    await tester.pumpAndSettle();
    expect(local.items.single.done, isTrue);
    expect(cloud.items.single.done, isTrue);
  });

  testWidgets('서버에서 모두 삭제된 경우 시작할 때 로컬 사본을 다시 올리지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'small_steps_cloud_sync_empty-server': true,
    });
    final local = _MemoryTodoStore([
      TodoItem(id: 'gone', title: '삭제된 사본', date: DateTime.now()),
    ]);
    final cloud = _MemoryTodoStore([]);
    final account = _FakeCloudAccountService(
      const CloudUser(id: 'empty-server', email: 'test@example.com'),
    );
    addTearDown(account.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: DiaryPage(
          todoStore: local,
          cloudTodoStore: cloud,
          accountService: account,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(local.items, isEmpty);
    expect(cloud.saveCount, 0);
  });

  test('횟수 지정 일 반복은 간격과 종료 횟수를 정확히 적용한다', () {
    final template = TodoItem(
      id: 'daily-count',
      title: '격일 반복',
      date: DateTime.utc(2026, 9, 1),
      repeatRule: RepeatRule.daily,
      repeatInterval: 2,
      repeatEndType: RepeatEndType.count,
      repeatCount: 3,
      dynamicRecurrence: true,
    );

    expect(todoOccursOn(template, DateTime.utc(2026, 9, 1)), isTrue);
    expect(todoOccursOn(template, DateTime.utc(2026, 9, 2)), isFalse);
    expect(todoOccursOn(template, DateTime.utc(2026, 9, 5)), isTrue);
    expect(todoOccursOn(template, DateTime.utc(2026, 9, 7)), isFalse);
  });

  test('평일 반복 간격은 일 단위가 아니라 주 단위로 적용된다', () {
    final template = TodoItem(
      id: 'weekday-interval',
      title: '격주 평일',
      date: DateTime.utc(2026, 9, 7), // Monday
      repeatRule: RepeatRule.weekdays,
      repeatInterval: 2,
      repeatEndType: RepeatEndType.count,
      repeatCount: 6,
      dynamicRecurrence: true,
    );

    expect(todoOccursOn(template, DateTime.utc(2026, 9, 11)), isTrue);
    expect(todoOccursOn(template, DateTime.utc(2026, 9, 14)), isFalse);
    expect(todoOccursOn(template, DateTime.utc(2026, 9, 21)), isTrue);
    expect(todoOccursOn(template, DateTime.utc(2026, 9, 22)), isFalse);
  });

  test('월말 반복은 짧은 달의 마지막 날을 사용하고 횟수에서 종료된다', () {
    final template = TodoItem(
      id: 'month-end',
      title: '월말 반복',
      date: DateTime.utc(2024, 1, 31),
      repeatRule: RepeatRule.monthly,
      repeatEndType: RepeatEndType.count,
      repeatCount: 2,
      dynamicRecurrence: true,
    );

    expect(todoOccursOn(template, DateTime.utc(2024, 1, 31)), isTrue);
    expect(todoOccursOn(template, DateTime.utc(2024, 2, 29)), isTrue);
    expect(todoOccursOn(template, DateTime.utc(2024, 3, 31)), isFalse);
  });

  test('오래된 횟수 지정 반복 판정은 기간 길이에 비례해 느려지지 않는다', () {
    final templates = [
      for (var index = 0; index < 3; index++)
        TodoItem(
          id: 'performance-$index',
          title: '매일 반복 $index',
          date: DateTime.utc(2021, 1, 1),
          repeatRule: RepeatRule.daily,
          repeatEndType: RepeatEndType.count,
          repeatCount: 3000,
          dynamicRecurrence: true,
        ),
    ];
    final stopwatch = Stopwatch()..start();
    var matches = 0;
    for (var offset = 0; offset < 2100; offset++) {
      final date = DateTime.utc(2021, 1, 1 + offset);
      for (final template in templates) {
        if (todoOccursOn(template, date)) matches++;
      }
    }
    stopwatch.stop();

    expect(matches, 6300);
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  testWidgets('갤럭시 가로 화면에서 2주 달력 하단이 안전 영역 안에 표시된다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    final calendarBottom = tester
        .getBottomRight(find.byKey(const Key('calendar-content')))
        .dy;
    expect(calendarBottom, lessThanOrEqualTo(412 - 24 - 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('휴대전화 세로 화면에서 주간 목록과 할 일 추가 버튼이 표시된다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('portrait-calendar')), findsOneWidget);
    expect(find.byTooltip('이전 주'), findsOneWidget);
    expect(find.byTooltip('다음 주'), findsOneWidget);
    expect(find.byTooltip('할 일 추가'), findsOneWidget);
    expect(find.byKey(const Key('portrait-today-button')), findsOneWidget);
    expect(find.byKey(const Key('open-records-page')), findsOneWidget);
    expect(find.byKey(const Key('open-growth-page')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('세로 화면에서 하루 1주 한 달 보기를 전환할 수 있다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('portrait-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1주 보기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('portrait-week-view')), findsOneWidget);

    await tester.tap(find.byKey(const Key('portrait-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2주 보기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('portrait-two-week-view')), findsOneWidget);
    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getString('small_steps_portrait_view'),
      PortraitCalendarView.twoWeeks.name,
    );
    expect(
      find.byKey(const Key('portrait-view-menu-secondary')),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('다음').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('portrait-today-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('portrait-two-week-view')), findsOneWidget);

    await tester.tap(find.byKey(const Key('portrait-view-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('한 달 보기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('portrait-month-view')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('세로 화면에서 마지막으로 선택한 보기를 다시 불러온다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'small_steps_portrait_view': PortraitCalendarView.twoWeeks.name,
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('portrait-two-week-view')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('세로 화면에서 기록 페이지가 넘치지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-records-page')));
    await tester.pumpAndSettle();

    expect(find.text('나의 기록'), findsOneWidget);
    expect(find.byType(SegmentedButton<RecordRange>), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('세로 화면에서 성장 여행 정보가 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('ko'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: [Locale('ko')],
        home: GrowthPage(
          completedCount: 8,
          fortnightRate: .5,
          journeyProgress: .5,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('나의 성장 여행'), findsOneWidget);
    expect(find.text('목적지까지 50% 이동'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('갤럭시 가로 성장 화면에서 캐릭터 전체가 보인다', (tester) async {
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    await tester.pumpWidget(
      const MaterialApp(
        home: GrowthPage(
          completedCount: 8,
          fortnightRate: .5,
          journeyProgress: .5,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final sprite = find.byKey(const Key('journey-character-sprite'));
    final spriteRect = tester.getRect(sprite);
    expect(spriteRect.top, greaterThanOrEqualTo(0));
    expect(spriteRect.bottom, lessThanOrEqualTo(412 - 24));
    expect(tester.takeException(), isNull);
  });

  testWidgets('키보드가 표시되어도 추가 팝업 버튼이 나란히 보인다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 190);
    await tester.pumpAndSettle();

    final cancelRect = tester.getRect(find.text('취소'));
    final addRect = tester.getRect(find.text('추가'));
    final titleRect = tester.getRect(
      find.textContaining('할 일', findRichText: true).first,
    );
    final field = find.byKey(const Key('todo-title-field'));
    final fieldRect = tester.getRect(field);
    final contentRect = tester.getRect(
      find.byKey(const Key('todo-editor-content-area')),
    );
    final titleField = tester.widget<TextField>(field);
    expect((cancelRect.center.dy - addRect.center.dy).abs(), lessThan(2));
    expect(titleRect.top, greaterThanOrEqualTo(0));
    expect(titleRect.bottom, lessThan(fieldRect.top));
    expect(fieldRect.height, greaterThan(40));
    expect(contentRect.height, greaterThanOrEqualTo(0));
    expect(cancelRect.bottom, lessThanOrEqualTo(fieldRect.top));
    expect(find.byType(DropdownButtonFormField<Priority>), findsOneWidget);
    expect(titleField.focusNode?.hasFocus, isTrue);
    await tester.enterText(field, '실기기 입력 확인');
    expect(find.text('실기기 입력 확인'), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('todo-editor-scroll-area')),
      const Offset(0, -35),
    );
    await tester.pump();
    expect(titleField.focusNode?.hasFocus, isFalse);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('todo-editor-dialog')), findsOneWidget);
    expect(titleField.focusNode?.hasFocus, isFalse);
    expect(find.byType(DropdownButtonFormField<Priority>), findsOneWidget);
    expect(find.byKey(const Key('todo-editor-scroll-area')), findsOneWidget);
    expect(addRect.bottom, lessThanOrEqualTo(412 - 190));
    expect(tester.takeException(), isNull);
  });

  testWidgets('막연한 할 일에 구체적인 작은 행동을 제안한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('할 일 추가'));
    await tester.pumpAndSettle();

    final field = find.byKey(const Key('todo-title-field'));
    await tester.enterText(field, '운동하기');
    await tester.pump();

    expect(find.byKey(const Key('todo-refinement-helper')), findsOneWidget);
    expect(find.text('20분 걷기'), findsOneWidget);
    await tester.ensureVisible(find.text('20분 걷기'));
    await tester.tap(find.text('20분 걷기'));
    await tester.pump();

    final titleField = tester.widget<TextField>(field);
    expect(titleField.controller?.text, '20분 걷기');
    expect(find.byKey(const Key('todo-refinement-helper')), findsNothing);

    await tester.enterText(field, '코딩하기');
    await tester.pump();
    expect(find.text('20분 코딩하기'), findsOneWidget);
    expect(find.text('작은 오류 1개 수정하기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('종료 날짜까지 평일 반복 일정이 다음 4주에도 표시된다', (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final template = TodoItem(
      id: 'weekday-until-date',
      title: '운동',
      date: today,
      repeatRule: RepeatRule.weekdays,
      seriesId: 'weekday-until-date',
      repeatEndType: RepeatEndType.date,
      repeatEndDate: today.add(const Duration(days: 70)),
      dynamicRecurrence: true,
    );
    SharedPreferences.setMockInitialValues({
      'small_steps_todos_v1': jsonEncode([template.toJson()]),
      'small_steps_view_weeks': 4,
    });

    await tester.pumpWidget(const SmallStepsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('다음 4주'));
    await tester.pumpAndSettle();

    expect(find.text('운동'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

class _MemoryTodoStore implements TodoStore {
  _MemoryTodoStore(List<TodoItem> initialItems)
    : items = initialItems
          .map((item) => TodoItem.fromJson(item.toJson()))
          .toList();

  List<TodoItem> items;
  int saveCount = 0;

  @override
  Future<List<TodoItem>> load() async =>
      items.map((item) => TodoItem.fromJson(item.toJson())).toList();

  @override
  Future<void> save(List<TodoItem> newItems) async {
    saveCount++;
    items = newItems.map((item) => TodoItem.fromJson(item.toJson())).toList();
  }
}

class _ControlledCloudStore extends _MemoryTodoStore {
  _ControlledCloudStore(super.items);
  bool blockNext = false;
  bool waiting = false;
  final ready = Completer<void>();
  @override
  Future<List<TodoItem>> load() async {
    final snapshot = await super.load();
    if (blockNext) {
      blockNext = false;
      waiting = true;
      await ready.future;
    }
    return snapshot;
  }
}

class _DelayedTodoStore extends _MemoryTodoStore {
  _DelayedTodoStore(super.items);
  final ready = Completer<void>();

  @override
  Future<List<TodoItem>> load() async {
    await ready.future;
    return super.load();
  }
}

class _FakeCloudAccountService implements CloudAccountService {
  _FakeCloudAccountService([this._user]);

  final StreamController<CloudUser?> _controller =
      StreamController<CloudUser?>.broadcast();
  final CloudUser? _user;
  int signInCount = 0;
  int deleteCount = 0;

  @override
  CloudUser? get currentUser => _user;

  @override
  Stream<CloudUser?> get userChanges => _controller.stream;

  @override
  Future<void> signInWithGoogle() async {
    signInCount++;
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<void> deleteAccount() async {
    deleteCount++;
  }

  void dispose() => _controller.close();
}

class _FakeCalendarAccountService extends _FakeCloudAccountService
    implements GoogleCalendarAuthorizationService {
  _FakeCalendarAccountService(super.user, {this.connected = false});

  int calendarAuthorizationCount = 0;
  final bool connected;

  @override
  bool get isGoogleCalendarConnected => connected;

  @override
  Stream<bool> get googleCalendarConnectionChanges => const Stream.empty();

  @override
  Future<void> authorizeGoogleCalendar() async {
    calendarAuthorizationCount++;
  }
}

class _FakeCalendarSyncAccountService extends _FakeCalendarAccountService
    implements CalendarEventService {
  _FakeCalendarSyncAccountService(super.user, this.events, {super.connected});

  final List<CalendarEvent> events;
  int syncCount = 0;
  Object? syncError;

  @override
  Future<CalendarSyncResult> sync({
    required DateTime timeMin,
    required DateTime timeMax,
    bool verifyLatest = false,
  }) async {
    syncCount++;
    if (syncError != null) throw syncError!;
    return CalendarSyncResult(events: events, calendarCount: 1);
  }
}
