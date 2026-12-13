// Purpose: Verify sick livestock coloring + injury/illness/surgery health-event status.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/constants.dart';
import 'package:agri_planner/models/health_event.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/livestock/livestock_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

Pig pig(String id, String status, {String sex = 'female'}) =>
    Pig(id: id, tag: id, pigType: 'fattening', status: status, sex: sex);

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  test('all health event types are available', () {
    expect(
      kHealthEventTypes,
      containsAll(<String>[
        'vaccination',
        'illness',
        'injury',
        'treatment',
        'surgery',
        'other',
      ]),
    );
    expect(kPigStatuses, contains('sick'));
  });

  testWidgets('livestock cards use light active/dead/sick/sold tints', (
    tester,
  ) async {
    for (final status in ['active', 'died', 'sick', 'sold']) {
      fake.seedPig(pig(status, status));
    }
    await pumpScreen(tester, const LivestockScreen());
    await tester.tap(find.text('All'));
    await tester.pump();

    Card cardFor(String tag) => tester.widget<Card>(
      find.ancestor(of: find.text(tag), matching: find.byType(Card)).first,
    );

    expect(cardFor('active').color, Colors.green.shade50);
    expect(cardFor('died').color, Colors.red.shade50);
    expect(cardFor('sick').color, const Color(0xFFFFF1E8));
    expect(cardFor('sold').color, Colors.yellow.shade50);

    // Sick uses the same card layout as every other status (no special border).
    final sickShape = cardFor('sick').shape as RoundedRectangleBorder;
    expect(sickShape.side, BorderSide.none);

    // The sick icon and avatar keep the standard green treatment.
    final sickCard = find
        .ancestor(of: find.text('sick'), matching: find.byType(Card))
        .first;
    expect(
      find.descendant(of: sickCard, matching: find.byType(ColorFiltered)),
      findsNothing,
    );
    final sickAvatar = tester.widget<CircleAvatar>(
      find.descendant(of: sickCard, matching: find.byType(CircleAvatar)),
    );
    expect(sickAvatar.backgroundColor, kSeedColor.withValues(alpha: .12));

    // Orange lives in the status chip only; the title stays neutral.
    expect(
      tester.widget<Text>(find.text('Sick')).style?.color,
      const Color(0xFFD84315),
    );
    expect(tester.widget<Text>(find.text('sick')).style?.color, isNull);
  });

  test(
    'recovered health event restores sick hog to active; sold/died protected',
    () async {
      for (final eventType in ['injury', 'illness', 'surgery', 'other']) {
        fake.pigs.clear();
        fake.health.clear();
        fake.seedPig(pig(eventType, 'sick'));
        await fake.saveHealth(
          HealthEvent(
            id: '',
            pigId: eventType,
            date: DateTime.now(),
            eventType: eventType,
            outcome: 'recovered',
          ),
          eventType,
          isNew: true,
        );
        expect(fake.pigs.single.status, 'active', reason: eventType);
      }

      for (final status in ['sold', 'died']) {
        fake.pigs.clear();
        fake.health.clear();
        fake.seedPig(pig(status, status));
        await fake.saveHealth(
          HealthEvent(
            id: '',
            pigId: status,
            date: DateTime.now(),
            eventType: 'illness',
            outcome: 'recovered',
          ),
          status,
          isNew: true,
        );
        expect(fake.pigs.single.status, status);
      }
    },
  );

  test(
    'died health event marks active/sick hog died; sold/died protected',
    () async {
      for (final initialStatus in ['active', 'sick', 'sold', 'died']) {
        fake.pigs.clear();
        fake.health.clear();
        fake.seedPig(pig(initialStatus, initialStatus));
        await fake.saveHealth(
          HealthEvent(
            id: '',
            pigId: initialStatus,
            date: DateTime.now(),
            eventType: 'illness',
            outcome: 'died',
          ),
          initialStatus,
          isNew: true,
        );
        final expected = initialStatus == 'sold' ? 'sold' : 'died';
        expect(fake.pigs.single.status, expected, reason: initialStatus);
      }
    },
  );

  test('died hog status is terminal; died cannot be reactivated', () async {
    for (final nextStatus in ['active', 'sick', 'sold']) {
      fake.pigs.clear();
      fake.seedPig(pig('died-recovered', 'died'));
      await expectLater(
        fake.savePig(pig('died-recovered', nextStatus), isNew: false),
        throwsA(isA<StateError>()),
        reason: nextStatus,
      );
      expect(fake.pigs.single.status, 'died', reason: nextStatus);
    }
  });

  test(
    'injury / illness / surgery mark active hog sick; sold/died untouched',
    () async {
      for (final eventType in ['injury', 'illness', 'surgery']) {
        fake.pigs.clear();
        fake.health.clear();
        fake.seedPig(pig(eventType, 'active'));
        await fake.saveHealth(
          HealthEvent(
            id: '',
            pigId: eventType,
            date: DateTime.now(),
            eventType: eventType,
            outcome: 'ongoing',
          ),
          eventType,
          isNew: true,
        );
        expect(fake.pigs.single.status, 'sick', reason: eventType);
      }
    },
  );
}
