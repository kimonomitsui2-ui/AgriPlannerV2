// Purpose: test session setup + pump + tap + form + scrolling + dropdown helpers.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketbase/pocketbase.dart';

import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/services/api.dart';

import 'fake_api.dart';

/// Sets up the session/farm/user and swaps in the in-memory fake Api.
void setUpApp(FakeApi fake) {
  final s = AppSession.instance;
  s.farm = RecordModel.fromJson({'id': 'farm1', 'name': 'Test Farm'});
  s.user = RecordModel.fromJson({'id': 'u1', 'email': 't@test.local'});
  s.loaded = true;
  s.pb = PocketBase('http://127.0.0.1:8090');
  Api.instance = fake;
  addTearDown(() => AppSession.instance.debugStopPresenceTimers());
}

Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(home: screen));
  await settle(tester);
}

/// Bounded pump loop (avoids pumpAndSettle spinning forever on progress
/// indicators).
Future<void> settle(WidgetTester tester, [int ms = 2000]) async {
  final steps = ms ~/ 50;
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tapText(WidgetTester tester, String text) async {
  Finder finder = find.widgetWithText(FilledButton, text);
  if (finder.evaluate().isEmpty) {
    finder = find.widgetWithText(OutlinedButton, text);
  }
  if (finder.evaluate().isEmpty) {
    finder = find.widgetWithText(TextButton, text);
  }
  if (finder.evaluate().isEmpty) {
    finder = find.text(text);
  }
  expect(finder, findsWidgets, reason: 'tapText "$text"');
  await tester.ensureVisible(finder.first);
  await tester.tap(finder.first, warnIfMissed: false);
  await settle(tester);
}

Future<void> enter(WidgetTester tester, String label, String value) async {
  final f = find.byWidgetPredicate(
    (w) =>
        w is TextField &&
        (((w.decoration?.labelText) ?? '').toLowerCase().contains(
              label.toLowerCase(),
            ) ||
            ((w.decoration?.hintText) ?? '').toLowerCase().contains(
              label.toLowerCase(),
            )),
  );
  expect(f, findsWidgets, reason: 'field with label/hint containing "$label"');
  await tester.enterText(f.first, value);
  await settle(tester, 200);
}

Future<void> enterByHint(WidgetTester tester, String hint, String value) async {
  final f = find.byWidgetPredicate(
    (w) => w is TextField && (w.decoration?.hintText ?? '') == hint,
  );
  expect(f, findsOneWidget, reason: 'field with exact hint "$hint"');
  await tester.enterText(f.first, value);
  await settle(tester, 200);
}

Future<void> enterByPrefix(
  WidgetTester tester,
  String prefix,
  String value,
) async {
  final f = find.byWidgetPredicate(
    (w) =>
        w is TextField &&
        ((w.decoration?.prefixText ?? '').contains(prefix) ||
            (w.decoration?.suffixText ?? '').contains(prefix)),
  );
  expect(
    f,
    findsWidgets,
    reason: 'field with prefix/suffix containing "$prefix"',
  );
  await tester.enterText(f.first, value);
  await settle(tester, 200);
}

Future<void> selectDropdown(
  WidgetTester tester,
  String widgetText,
  String optionText,
) async {
  final f = find.byWidgetPredicate(
    (w) =>
        w is DropdownButtonFormField &&
        (((w.decoration.hintText) ?? '') == widgetText ||
            ((w.decoration.labelText) ?? '').toLowerCase() ==
                widgetText.toLowerCase()),
  );
  expect(f, findsOneWidget, reason: 'dropdown with hint/label "$widgetText"');
  await tester.ensureVisible(f);
  await tester.tap(f, warnIfMissed: false);
  await settle(tester, 300);

  // Dropdown menus build their items lazily inside their own Scrollable, so
  // an option below the fold may not exist in the tree yet. Drag the menu's
  // scrollable (the last Scrollable in the tree) until the option appears.
  final option = find.textContaining(optionText);
  for (var i = 0; i < 15 && option.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -250));
    await settle(tester, 150);
  }
  expect(
    option,
    findsWidgets,
    reason: 'dropdown option "$optionText" after scrolling the menu',
  );
  await tester.ensureVisible(option.last);
  await tester.tap(option.last);
  await settle(tester, 300);
}

Future<void> pageBack(WidgetTester tester) async {
  await tester.pageBack();
  await settle(tester);
}

/// Drags the first [ListView] down until [text] appears in the tree
/// (ListView only builds visible children).
Future<void> scrollToText(WidgetTester tester, String text) async {
  final finder = find.textContaining(text);
  for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await settle(tester, 200);
  }
  expect(finder, findsWidgets, reason: 'scrollToText "$text"');
}

/// Scrolls the first [ListView] back to the top so top-of-page widgets are
/// built again (ListView lazily builds only visible children).
Future<void> scrollToTop(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.drag(find.byType(ListView).first, const Offset(0, 400));
    await settle(tester, 200);
  }
}
