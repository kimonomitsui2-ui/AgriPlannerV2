// Purpose: Regression tests for Forecast + known weight + no feed/medication means no-budget, not no-plan.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/livestock/pig_detail_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

Pig _pig({double? initialWeight = 20}) => Pig(
  id: 'forecast-hog',
  tag: 'FORECAST-1',
  status: 'active',
  pigType: 'fattening',
  initialWeight: initialWeight,
  targetWeight: 100,
);

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets(
    'Forecast + known weight + no feed/medication means no-budget, not no-plan',
    (tester) async {
      fake.seedPig(_pig());
      await pumpScreen(tester, PigDetailScreen(pig: _pig()));

      expect(find.text('Market forecast'), findsOneWidget);
      expect(find.text('Feed plan to target'), findsOneWidget);
      expect(find.text('Feed needed'), findsOneWidget);
      expect(find.text('Monthly feed'), findsOneWidget);
      expect(find.textContaining('total unknown'), findsWidgets);
      expect(find.textContaining('monthly total unknown'), findsOneWidget);
      expect(find.textContaining('Package price'), findsOneWidget);
      expect(find.text('Medication price source'), findsOneWidget);
      expect(find.textContaining('monthly total unknown'), findsOneWidget);
      expect(find.textContaining('No plan yet'), findsNothing);
      expect(find.textContaining('Plan calculation failed'), findsNothing);
    },
  );

  testWidgets('no weight shows no-plan instructions, not verified PHP0', (
    tester,
  ) async {
    final pig = _pig(initialWeight: null);
    fake.seedPig(pig);
    await pumpScreen(tester, PigDetailScreen(pig: pig));

    expect(find.text('Market forecast'), findsOneWidget);
    expect(find.text('Feed plan to target'), findsOneWidget);
    expect(find.textContaining('No plan yet'), findsOneWidget);
    expect(find.textContaining('add an initial hog weight'), findsOneWidget);
    expect(find.text('Add weight'), findsOneWidget);
    expect(find.textContaining('₱0.00'), findsNothing);
  });

  testWidgets(
    'growth-load failure is shown instead of false no-weight; Retry offered',
    (tester) async {
      final pig = _pig();
      fake = FailingGrowthApi();
      setUpApp(fake);
      fake.seedPig(pig);

      await pumpScreen(tester, PigDetailScreen(pig: pig));
      tester.takeException(); // FutureBuilder also receives rethrown listGrowth error.

      expect(
        find.textContaining('Could not load growth records'),
        findsOneWidget,
      );
      expect(find.textContaining('No plan yet'), findsNothing);
      expect(find.textContaining('Retry plan'), findsWidgets);
    },
  );

  testWidgets(
    'invalid recorded initial weight is not treated as known weight',
    (tester) async {
      final pig = _pig(initialWeight: 0);
      fake.seedPig(pig);
      await pumpScreen(tester, PigDetailScreen(pig: pig));

      expect(find.textContaining('Recorded weight is invalid'), findsOneWidget);
      expect(find.textContaining('No plan yet'), findsNothing);
      expect(find.textContaining('Feed plan to target'), findsOneWidget);
    },
  );
}

class FailingGrowthApi extends FakeApi {
  @override
  Future<List<GrowthRecord>> listGrowth(String pigId) async {
    throw StateError('growth unavailable');
  }
}
