// Purpose: Regression tests for Ivermectin Ivercare derivation + corrected formula + source verified + matching printed.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/health_event.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/livestock/pig_detail_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

Future<void> pumpTreatment(
  WidgetTester tester,
  FakeApi fake,
  String medication, {
  double weightKg = 50,
}) async {
  final pig = Pig(
    id: 'derivation-${medication.replaceAll(' ', '-')}',
    tag: 'DERIVE-1',
    status: 'active',
    pigType: 'fattening',
    initialWeight: weightKg,
    targetWeight: 100,
  );
  fake.seedPig(pig);
  fake.health.add(
    HealthEvent(
      id: 'h-${pig.id}',
      pigId: pig.id,
      date: DateTime.now(),
      eventType: 'treatment',
      medication: medication,
      outcome: 'ongoing',
    ),
  );
  await pumpScreen(tester, PigDetailScreen(pig: pig));
}

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets(
    'Ivermectin Ivercare derivation + corrected formula + source verified + matching printed',
    (tester) async {
      await pumpTreatment(tester, fake, 'Ivermectin', weightKg: 50);
      expect(
        find.textContaining('₱6.02 per pig per treatment'),
        findsOneWidget,
      );
      expect(find.textContaining('Package price'), findsOneWidget);
      expect(find.textContaining('Regular price'), findsOneWidget);
      expect(find.textContaining('Sale price'), findsNothing);
      expect(find.textContaining('Sold out'), findsNothing);
      expect(
        find.textContaining('Viddavet Trading — Ivercare 100mL'),
        findsWidgets,
      );
      expect(
        find.textContaining(
          'Matching printed product + printed-label check recorded',
        ),
        findsNothing,
      );
      expect(find.textContaining('Matching printed label'), findsNothing);
    },
  );

  testWidgets('Oxytetracycline Vidoxyl LA derivation + corrected formula', (
    tester,
  ) async {
    await pumpTreatment(tester, fake, 'Oxytetracycline', weightKg: 50);
    expect(find.textContaining('₱17.35 per pig per treatment'), findsOneWidget);
    expect(find.textContaining('₱347.00 100mL listed'), findsOneWidget);
    expect(
      find.textContaining('Vidoxyl LA 100mL; Oxytetracycline20%; 200mg/mL'),
      findsNothing,
    );
    expect(find.textContaining('Matching'), findsNothing);
  });

  testWidgets(
    'Terramycin matching printed derivation only when matching source + package + printed + formula verified',
    (tester) async {
      await pumpTreatment(tester, fake, 'Terramycin LA 100mL', weightKg: 50);
      expect(
        find.textContaining('₱54.85 per pig per treatment'),
        findsOneWidget,
      );
      expect(find.textContaining('₱1,097.00 100mL listed'), findsOneWidget);
      expect(
        find.textContaining(
          'Oxytetracycline200mg/mL; matching; printed check; 1mL/10kg',
        ),
        findsNothing,
      );
      expect(find.textContaining('Matching printed label'), findsNothing);
      expect(find.textContaining('Sold out'), findsNothing);
      expect(
        find.textContaining('not claim currently purchasable'),
        findsNothing,
      );
    },
  );
}
