// Purpose: Regression tests for active hogs share pig-related icon across pig type; no pink/green alternation.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/constants.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/livestock/livestock_screen.dart';
import 'package:agri_planner/widgets/hog_icon.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fake;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets(
    'hogs use type-appropriate pig icons; no pink/green alternation',
    (tester) async {
      fake.seedPig(
        Pig(
          id: 'fattening1',
          tag: 'FATTEN-1',
          pigType: 'fattening',
          status: 'active',
        ),
      );
      fake.seedPig(
        Pig(
          id: 'piglet1',
          tag: 'PIGLET-1',
          pigType: 'piglet',
          status: 'active',
        ),
      );
      fake.seedPig(
        Pig(
          id: 'breeder1',
          tag: 'BREEDER-1',
          pigType: 'breeder',
          status: 'active',
        ),
      );

      await pumpScreen(tester, const LivestockScreen());

      Finder listTileFor(String tag) =>
          find.ancestor(of: find.text(tag), matching: find.byType(ListTile));

      for (final tag in ['FATTEN-1', 'PIGLET-1', 'BREEDER-1']) {
        final tile = listTileFor(tag);
        expect(tile, findsOneWidget, reason: tag);
        final avatarFinder = find.descendant(
          of: tile,
          matching: find.byType(CircleAvatar),
        );
        expect(avatarFinder, findsOneWidget, reason: tag);
        expect(
          find.descendant(
            of: avatarFinder,
            matching: find.byWidgetPredicate(
              (w) => w is HogIcon || w is PigletIcon,
            ),
          ),
          findsOneWidget,
          reason: tag,
        );

        final avatar = tester.widget<CircleAvatar>(avatarFinder);
        expect(
          avatar.backgroundColor,
          kSeedColor.withValues(alpha: .12),
          reason: tag,
        );
      }

      expect(
        find.descendant(
          of: listTileFor('PIGLET-1'),
          matching: find.byType(PigletIcon),
        ),
        findsOneWidget,
      );

      // Rebuilds + refreshes don't rotate icon/color based on hog type.
      await tester.pump();
      expect(
        find.descendant(
          of: listTileFor('BREEDER-1'),
          matching: find.byWidgetPredicate(
            (w) => w is HogIcon || w is PigletIcon,
          ),
        ),
        findsOneWidget,
      );
    },
  );
}
