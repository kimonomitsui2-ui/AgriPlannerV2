import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/dashboard/dashboard_screen.dart';
import 'package:agri_planner/screens/livestock/livestock_screen.dart';
import 'package:agri_planner/screens/livestock/pig_detail_screen.dart';
import 'package:agri_planner/screens/settings/settings_screen.dart';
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

  Finder filterLabel(String label) => find.descendant(
    of: find.byType(SegmentedButton<String>),
    matching: find.text(label),
  );

  testWidgets(
    'livestock adds Fattening/Breeder/Piglet filters and type icons',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      fake.seedPig(
        Pig(
          id: 'f1',
          tag: 'F1',
          pigType: 'fattening',
          status: 'active',
          breed: 'Duroc',
          pen: 'Pen A',
        ),
      );
      fake.seedPig(
        Pig(id: 'b1', tag: 'B1', pigType: 'breeder', status: 'active'),
      );
      fake.seedPig(
        Pig(id: 'p1', tag: 'P1', pigType: 'piglet', status: 'active'),
      );

      await pumpScreen(tester, const LivestockScreen());

      expect(filterLabel('Fattening'), findsOneWidget);
      expect(filterLabel('Breeder'), findsOneWidget);
      expect(filterLabel('Piglet'), findsOneWidget);
      expect(find.byType(PigletIcon), findsWidgets);

      await tester.tap(filterLabel('Piglet'));
      await tester.pump();
      expect(find.text('P1'), findsOneWidget);
      expect(find.text('F1'), findsNothing);
      expect(find.text('B1'), findsNothing);

      await tester.tap(filterLabel('Fattening'));
      await tester.pump();
      expect(find.text('F1'), findsOneWidget);
      expect(find.text('P1'), findsNothing);

      final f1Tile = find.ancestor(
        of: find.text('F1'),
        matching: find.byType(ListTile),
      );
      final activeStatus = tester.widget<Text>(
        find.descendant(of: f1Tile, matching: find.text('Active')),
      );
      expect(activeStatus.style?.fontWeight, FontWeight.bold);
      expect(find.text('No matching hogs'), findsNothing);
    },
  );

  testWidgets('search combines type + active/all + tag/name/breed/pen', (
    tester,
  ) async {
    fake.seedPig(
      Pig(
        id: 'f1',
        tag: 'FAT-1',
        name: 'Big Rosa',
        pigType: 'fattening',
        breed: 'Duroc',
        pen: 'North Pen',
        status: 'active',
      ),
    );
    await pumpScreen(tester, const LivestockScreen());
    await tester.tap(filterLabel('Fattening'));
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'North');
    await tester.pump();
    expect(find.text('Big Rosa (FAT-1)'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'no-such-hog');
    await tester.pump();
    expect(find.text('No matching hogs'), findsOneWidget);
  });

  testWidgets('dashboard type cards open matching Livestock filters', (
    tester,
  ) async {
    for (final type in ['fattening', 'breeder', 'piglet']) {
      fake.seedPig(Pig(id: type, tag: type.toUpperCase(), pigType: type));
    }

    for (final entry in {
      'Fattening': 'fattening',
      'Breeder': 'breeder',
      'Piglet': 'piglet',
    }.entries) {
      await pumpScreen(tester, const DashboardScreen());
      await scrollToText(tester, entry.key);
      final typeCardLabel = find.text(entry.key).first;
      await tester.ensureVisible(typeCardLabel);
      await tester.pump();
      await tester.tap(typeCardLabel);
      await tester.pumpAndSettle();

      expect(find.byType(LivestockScreen), findsOneWidget);
      final segmented = tester.widget<SegmentedButton<String>>(
        find.descendant(
          of: find.byType(LivestockScreen),
          matching: find.byType(SegmentedButton<String>),
        ),
      );
      expect(segmented.selected.single, entry.value);
    }
  });

  testWidgets('per-hog Insights uses green accents', (tester) async {
    final pig = Pig(
      id: 'insights1',
      tag: 'INSIGHT-1',
      pigType: 'fattening',
      initialWeight: 45,
      targetWeight: 90,
    );
    fake.seedPig(pig);
    await pumpScreen(tester, PigDetailScreen(pig: pig));

    await scrollToText(tester, 'Insights');
    final title = tester.widget<Text>(find.text('Insights'));
    expect(title.style?.color, Colors.green.shade800);
    final materials = find
        .ancestor(of: find.text('Insights'), matching: find.byType(Material))
        .evaluate()
        .map((e) => e.widget as Material);
    expect(materials.any((m) => m.color == Colors.green.shade50), isTrue);
  });

  testWidgets('settings removes Security risk and adds GitHub update', (
    tester,
  ) async {
    await pumpScreen(tester, const SettingsScreen());

    expect(find.text('Security risk'), findsNothing);
    await scrollToText(tester, 'Update');
    final howTo = find.widgetWithText(TextButton, 'How to update');
    await tester.ensureVisible(howTo);
    await tester.tap(howTo);
    await tester.pumpAndSettle();

    expect(find.text('Update from GitHub'), findsOneWidget);
    expect(find.textContaining('GitHub releases'), findsWidgets);
    expect(find.textContaining('APK'), findsWidgets);
    expect(find.textContaining('backend or database'), findsWidgets);
    expect(find.textContaining('Dockhold'), findsNothing);
    expect(find.textContaining('project folder'), findsNothing);
  });
}
