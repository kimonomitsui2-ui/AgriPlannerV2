// Purpose: Verify active hog type + sex breakdown + dashboard order.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/dashboard/dashboard_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

Pig _pig(String id, String type, String sex, {String status = 'active'}) =>
    Pig(id: id, tag: id, pigType: type, sex: sex, status: status);

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets(
    'active hogs shows type + female/male counts; sick still on farm',
    (tester) async {
      fake.seedPig(_pig('f1', 'fattening', 'female'));
      fake.seedPig(_pig('m1', 'fattening', 'male'));
      fake.seedPig(_pig('m2', 'breeder', 'male', status: 'sick'));
      fake.seedPig(_pig('p1', 'piglet', 'female'));
      fake.seedPig(_pig('s1', 'piglet', 'male', status: 'sold'));
      fake.seedPig(_pig('d1', 'piglet', 'female', status: 'died'));

      await pumpScreen(tester, const DashboardScreen());
      await scrollToText(tester, 'Active hogs');

      expect(find.text('4'), findsWidgets); // active total; may also match KPIs

      Finder typeCard(String label) => find.widgetWithText(Card, label).last;
      void expectTypeCount(String label, String count) {
        expect(typeCard(label), findsOneWidget, reason: label);
        expect(
          find.descendant(of: typeCard(label), matching: find.text(count)),
          findsWidgets,
          reason: '$label count',
        );
      }

      expectTypeCount('Fattening', '2');
      expectTypeCount('Breeder', '1');
      expectTypeCount('Piglet', '1');
      expect(find.widgetWithText(Card, 'Piglet').evaluate(), isNotEmpty);
      expect(find.text('2 female, 2 male'), findsOneWidget);
    },
  );
}
