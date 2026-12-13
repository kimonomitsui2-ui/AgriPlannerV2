// Purpose: Regression tests for Cycle 12: l10n — starter translations for fil + ceb.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/l10n.dart';
import 'package:agri_planner/screens/settings/settings_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets('Cycle 12: l10n — starter translations for fil + ceb', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: L10n.fil,
        supportedLocales: L10n.supported,
        localizationsDelegates: L10n.delegates,
        home: Builder(
          builder: (context) {
            return Text(L10n.tr(context, 'navHome'));
          },
        ),
      ),
    );
    expect(find.text('Tahanan'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        locale: L10n.ceb,
        supportedLocales: L10n.supported,
        localizationsDelegates: L10n.delegates,
        home: Builder(
          builder: (context) {
            return Column(
              children: [
                Text(L10n.tr(context, 'navHome')),
                Text(L10n.tr(context, 'save')),
                Text(L10n.tr(context, 'notARealKey')),
              ],
            );
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Panimalay'), findsOneWidget);
    expect(find.text('I-save'), findsOneWidget);
    expect(find.text('notARealKey'), findsOneWidget);
  });

  test('Cycle 12: l10n — LocaleService persists choice', () async {
    expect(LocaleService.instance.locale, L10n.en);
    await LocaleService.instance.set(L10n.ceb);
    expect(LocaleService.instance.locale, L10n.ceb);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_locale'), 'ceb');

    await LocaleService.instance.set(L10n.en);
    expect(LocaleService.instance.locale, L10n.en);
  });

  test('Cycle 12: l10n — labelFor returns friendly names', () {
    expect(L10n.labelFor(L10n.en), 'English');
    expect(L10n.labelFor(L10n.fil), 'Filipino');
    expect(L10n.labelFor(L10n.ceb), 'Cebuano');
  });

  testWidgets('Cycle 12: settings — language dropdown present, default en', (
    tester,
  ) async {
    await pumpScreen(tester, const SettingsScreen());
    await scrollToText(tester, 'Language');
    expect(find.text('Language'), findsWidgets);
    expect(find.byKey(const ValueKey('languageDropdown')), findsOneWidget);
    expect(find.text('English'), findsWidgets);
  });
}
