import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:small_steps/cloud_account.dart';
import 'package:small_steps/main.dart';

class _Account implements CloudAccountService {
  @override
  CloudUser get currentUser => const CloudUser(id: 'test', email: 'test@example.invalid');
  @override
  Stream<CloudUser?> get userChanges => const Stream.empty();
  @override
  Future<void> signInWithGoogle() async {}
  @override
  Future<void> signOut() async {}
  @override
  Future<void> deleteAccount() async {}
}

Future<void> openCalendar(WidgetTester tester, List<String> ids) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final day = DateUtils.dateOnly(DateTime.now());
  SharedPreferences.setMockInitialValues({
    'small_steps_calendar_events_test': jsonEncode([
      for (final id in ids)
        CalendarEvent(
          id: id,
          title: 'Walk',
          startsAt: day.add(const Duration(hours: 10)),
          endsAt: day.add(const Duration(hours: 11)),
          allDay: false,
        ).toJson(),
    ]),
  });
  await tester.pumpWidget(SmallStepsApp(accountService: _Account()));
  await tester.pumpAndSettle();
}

Future<List<dynamic>> savedLinks() async {
  final prefs = await SharedPreferences.getInstance();
  final rows = jsonDecode(prefs.getString('small_steps_todos_v1') ?? '[]') as List;
  return rows.map((row) => row['calendarEventId']).toList();
}

void main() {
  final first = find.byKey(const Key('add-mission-first'));
  testWidgets('Calendar preview alone creates no mission', (tester) async {
    await openCalendar(tester, ['first']);
    expect(first, findsOneWidget);
    expect(await savedLinks(), isEmpty);
    expect(find.byType(Checkbox), findsNothing);
  });

  testWidgets('Two taps before redraw persist only one mission', (tester) async {
    await openCalendar(tester, ['first']);
    await tester.tap(first);
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(await savedLinks(), ['first']);
    expect(first, findsNothing);
    expect(find.byType(Checkbox), findsOneWidget);
  });

  testWidgets('Equal titles with distinct event IDs stay independent', (tester) async {
    await openCalendar(tester, ['first', 'second']);
    await tester.tap(first);
    await tester.pumpAndSettle();
    final second = find.byKey(const Key('add-mission-second'));
    await tester.ensureVisible(second);
    await tester.pumpAndSettle();
    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(await savedLinks(), unorderedEquals(['first', 'second']));
  });
}

