// Purpose: Regression tests for pig detail: section headings stay on one line at handset width.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/livestock/pig_detail_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

/// Regression tests for two layout defects reported from a real handset.
///
/// Both only appeared at handset width, which is why no existing test caught
/// them: `flutter test` renders at a 800 px landscape-ish surface by default,
/// where the offending maths happens to fit.
void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  /// ~360 dp, the narrow end of a modern phone in portrait.
  Future<void> pumpNarrow(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(720, 1440);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpScreen(tester, screen);
  }

  testWidgets('pig detail: section headings stay on one line at handset width', (
    tester,
  ) async {
    final pig = Pig(
      id: 'a',
      tag: 'PK-001',
      name: 'Pikoy',
      pigType: 'fattening',
      status: 'active',
      targetWeight: 80,
    );
    fake.seedPig(pig);
    // Enough weigh-ins that the growth chart renders too.
    final base = DateTime(2026, 7, 1);
    for (var i = 0; i < 12; i++) {
      fake.seedGrowth(
        GrowthRecord(
          id: 'g$i',
          pigId: 'a',
          date: base.add(Duration(days: i * 9)),
          weight: 5.0 + i,
        ),
      );
    }

    await pumpNarrow(tester, PigDetailScreen(pig: pig));

    // The defect: `Expanded` sat beside a non-flexible FilledButton. The button
    // claimed its intrinsic width first, squeezing Expanded to ~0 px, so the
    // heading wrapped to ONE CHARACTER PER LINE.
    for (final heading in ['Growth records', 'Health log']) {
      final text = find.text(heading);
      expect(text, findsOneWidget, reason: '$heading must be present');

      final size = tester.getSize(text);
      final lineHeight = tester.widget<Text>(text).style?.fontSize ?? 14;
      expect(
        size.height,
        lessThan(lineHeight * 2.0),
        reason:
            '"$heading" wrapped onto ${(size.height / lineHeight).round()} '
            'lines - it must fit on one line at 360 dp',
      );

      // It must also not have been squeezed to a sliver.
      expect(
        size.width,
        greaterThan(80),
        reason: '"$heading" was squeezed to ${size.width} px wide',
      );
    }

    // The Add-weight button is still on screen (the Row version overflowed it).
    expect(find.text('Add weight'), findsOneWidget);
    expect(find.text('Add record'), findsOneWidget);
  });

  testWidgets('pig detail: growth chart x-axis labels do not collide', (
    tester,
  ) async {
    final pig = Pig(
      id: 'a',
      tag: 'PK-001',
      name: 'Pikoy',
      pigType: 'fattening',
      status: 'active',
      targetWeight: 80,
    );
    fake.seedPig(pig);
    // 30 weigh-ins across ~300 days: this is the range that produced
    // unreadable D0D1D2D3...D28 mush on the handset.
    final base = DateTime(2026, 1, 1);
    for (var i = 0; i < 30; i++) {
      fake.seedGrowth(
        GrowthRecord(
          id: 'g$i',
          pigId: 'a',
          date: base.add(Duration(days: i * 10)),
          weight: 5.0 + i * 0.3,
        ),
      );
    }

    await pumpNarrow(tester, PigDetailScreen(pig: pig));
    await scrollToText(tester, 'Growth records');
    await settle(tester, 800);

    final labels = find.byType(Text);
    // Collect the rendered x-axis labels and assert they are spaced apart
    // rather than piled on top of each other.
    final axisLabels = <String>[];
    for (final w in tester.widgetList<Text>(labels)) {
      final d = w.data;
      if (d != null && RegExp(r'^D\d+$').hasMatch(d)) axisLabels.add(d);
    }

    expect(
      axisLabels.length,
      greaterThan(0),
      reason: 'expected x-axis day labels to render',
    );

    // Each label needs its own slot. With 30 records the old hardcoded
    // divisor drew every single label; the width-aware interval must thin
    // them out.
    expect(
      axisLabels.length,
      lessThan(30),
      reason: 'x-axis drew a label for every record: $axisLabels',
    );

    // And consecutive labels must be strictly increasing in value (interval
    // > 0), never a dense run.
    final values = axisLabels.map((s) => int.parse(s.substring(1))).toList()
      ..sort();
    if (values.length > 2) {
      final gaps = <int>[];
      for (var i = 1; i < values.length; i++) {
        gaps.add(values[i] - values[i - 1]);
      }
      expect(
        gaps.reduce((a, b) => a < b ? a : b),
        greaterThan(1),
        reason: 'consecutive x labels are only 1 day apart: $values',
      );
    }
  });
}
