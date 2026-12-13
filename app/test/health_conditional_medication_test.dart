// Purpose: Regression tests for monthly schedule requires explicit frequency; known PHP0 remains known.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/constants.dart';
import 'package:agri_planner/models/feed_type.dart';
import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/health_event.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/livestock/pig_detail_screen.dart';
import 'package:agri_planner/services/forecast.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  group('conditional medication schedule math', () {
    test(
      'monthly schedule requires explicit frequency; known PHP0 remains known',
      () {
        Medication medication(String schedule, {double? frequencyPerMonth}) =>
            Medication(
              name: 'Verified medication',
              indication: 'prescribed',
              dosageMgPerKg: 0,
              costPerTreatment: 10,
              priceVerified: true,
              schedule: schedule,
              frequencyPerMonth: frequencyPerMonth,
            );

        PigFeedPlan plan(Medication m) => planPigFeed(
          currentWeight: 50,
          targetWeight: 100,
          adg: .5,
          dailyFeedKgPerPig: 2,
          feed: FeedType(id: 'f', name: 'Feed', unitCost: 30),
          medication: m,
          overheadPerPig: 15,
        );

        expect(plan(medication('monthly')).hasMonthlySchedule, isFalse);
        expect(
          plan(medication('monthly', frequencyPerMonth: 1)).hasMonthlySchedule,
          isTrue,
        );

        final knownZero = plan(medication('monthly', frequencyPerMonth: 1));
        // Replace per-pig `costPerTreatment=10` with explicitly recorded PHP0.
        final zero = planPigFeed(
          currentWeight: 50,
          targetWeight: 100,
          adg: .5,
          dailyFeedKgPerPig: 2,
          feed: FeedType(id: 'f', name: 'Feed', unitCost: 30),
          medication: Medication(
            name: 'Free verified medication',
            indication: 'prescribed',
            dosageMgPerKg: 0,
            costPerTreatment: 0,
            priceVerified: true,
            schedule: 'monthly',
            frequencyPerMonth: 1,
          ),
          overheadPerPig: 15,
        );
        expect(knownZero.hasMedicationPrice, isTrue);
        expect(zero.hasMedicationPrice, isTrue);
        expect(zero.monthlyMedicationCost, 0);
        expect(zero.hasMonthlySchedule, isTrue);
        expect(zero.hasSchedule, isTrue);
      },
    );

    test('one-time, monthly + recurring schedules + unknown are distinct', () {
      Medication medication(String schedule, {double? frequencyPerMonth}) =>
          Medication(
            name: 'Verified medication',
            indication: 'prescribed',
            dosageMgPerKg: 0,
            costPerTreatment: 10,
            priceVerified: true,
            schedule: schedule,
            frequencyPerMonth: frequencyPerMonth,
          );

      PigFeedPlan plan(Medication m) => planPigFeed(
        currentWeight: 50,
        targetWeight: 100,
        adg: .5,
        dailyFeedKgPerPig: 2,
        feed: FeedType(id: 'f', name: 'Feed', unitCost: 30),
        medication: m,
        overheadPerPig: 15,
      );

      final oneTime = plan(medication('one_time_to_target'));
      expect(oneTime.hasMonthlySchedule, isTrue);
      expect(oneTime.monthlyMedicationCost, 3); // 10 / (100 days /30)

      final monthly = plan(medication('monthly', frequencyPerMonth: 2));
      expect(monthly.monthlyMedicationCost, 20);
      expect(
        monthly.monthlyBudget,
        monthly.monthlyFeedCost + 20 + monthly.monthlyOverhead,
      );

      final weeklyUnknown = plan(medication('weekly'));
      expect(weeklyUnknown.hasMonthlySchedule, isFalse);
      expect(weeklyUnknown.monthlyMedicationCost, 0);

      final weeklyKnown = plan(medication('weekly', frequencyPerMonth: 4));
      expect(weeklyKnown.hasMonthlySchedule, isTrue);
      expect(weeklyKnown.monthlyMedicationCost, 40);

      final unknown = plan(medication('unknown'));
      expect(unknown.hasMonthlySchedule, isFalse);
      expect(unknown.monthlyMedicationCost, 0);
    });

    test('Option 2 priceOnly projection uses verified price + prorated one-time-to-target', () {
      final scheduleUnknown = planPigFeed(
        currentWeight: 50,
        targetWeight: 100,
        adg: .5,
        dailyFeedKgPerPig: 2,
        feed: FeedType(id: 'f', name: 'Feed', unitCost: 30),
        medication: Medication(
          name: 'Verified medication',
          indication: 'prescribed',
          dosageMgPerKg: 0,
          costPerTreatment: 10,
          priceVerified: true,
          schedule: 'unknown',
        ),
        overheadPerPig: 15,
      );
      expect(scheduleUnknown.hasFeedPrice, isTrue);
      expect(scheduleUnknown.hasMedicationPrice, isTrue);
      expect(scheduleUnknown.canProjectMonthly, isFalse);
      expect(scheduleUnknown.daysToTarget, 100);
      expect(scheduleUnknown.priceOnlyMonthlyMedicationCost, 3);
      expect(scheduleUnknown.priceOnlyMonthlyMedicationCost, 10 / (100 / 30));
      expect(
        scheduleUnknown.priceOnlyMonthlyBudget,
        scheduleUnknown.monthlyFeedCost +
            scheduleUnknown.priceOnlyMonthlyMedicationCost +
            scheduleUnknown.monthlyOverhead,
      );

      final atTarget = planPigFeed(
        currentWeight: 50,
        targetWeight: 50,
        adg: .5,
        dailyFeedKgPerPig: 2,
        feed: FeedType(id: 'f', name: 'Feed', unitCost: 30),
        medication: Medication(
          name: 'Verified medication',
          indication: 'prescribed',
          dosageMgPerKg: 0,
          costPerTreatment: 10,
          priceVerified: true,
          schedule: 'unknown',
        ),
        overheadPerPig: 15,
      );
      expect(atTarget.daysToTarget, 0);
      expect(atTarget.priceOnlyMonthlyMedicationCost, 0);
      expect(atTarget.priceOnlyMonthlyBudget, atTarget.monthlyFeedCost);
      expect(atTarget.monthlyOverhead, 0);
    });
  });

  group('health-conditional hog recommendation', () {
    late FakeApi fake;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      fake = FakeApi();
      setUpApp(fake);
    });

    Pig seededPig() {
      final pig = Pig(
        id: 'conditional',
        tag: 'COND-1',
        pigType: 'fattening',
        status: 'active',
        targetWeight: 100,
      );
      fake.seedPig(pig);
      final now = DateTime.now();
      fake.seedGrowth(
        GrowthRecord(
          id: 'g1',
          pigId: pig.id,
          date: now.subtract(const Duration(days: 1)),
          weight: 50,
        ),
      );
      fake.seedGrowth(
        GrowthRecord(id: 'g2', pigId: pig.id, date: now, weight: 50.5),
      );
      return pig;
    }

    testWidgets(
      'active injury + no logged medication withholds routine; pending Pig Technician',
      (tester) async {
        final pig = seededPig();
        fake.health.add(
          HealthEvent(
            id: 'injury1',
            pigId: pig.id,
            date: DateTime.now(),
            eventType: 'injury',
            symptom: 'leg wound',
            outcome: 'ongoing',
          ),
        );

        await pumpScreen(tester, PigDetailScreen(pig: pig));

        expect(find.textContaining('Pig Technician assessment'), findsWidgets);
        expect(find.textContaining('injury'), findsWidgets);
        expect(find.textContaining('No diagnosis inferred'), findsOneWidget);
        expect(
          find.textContaining('Routine recommendation withheld'),
          findsOneWidget,
        );
        expect(find.text('Package price'), findsNothing);
        expect(find.textContaining('Matching printed label'), findsNothing);
        expect(find.textContaining('Matching printed'), findsNothing);
        expect(find.textContaining('Medication schedule'), findsNothing);
        expect(find.textContaining('Vet / Pig Technician check'), findsNothing);
        expect(find.textContaining('Matching printed label'), findsNothing);
        expect(
          find.textContaining('Prescription + contraindications'),
          findsNothing,
        );
        expect(find.textContaining('Diagnosis + condition'), findsNothing);
        expect(find.textContaining('Withdrawal'), findsNothing);
        expect(find.textContaining('Monthly medication'), findsNothing);
        expect(
          find.textContaining('Actual recorded medication this month'),
          findsNothing,
        );
        expect(find.textContaining('Ivermectin'), findsNothing);
      },
    );

    testWidgets(
      'recorded matching/custom medication + actual per-pig cost + schedule recalc monthly + projected',
      (tester) async {
        final pig = seededPig();
        fake.feeds.add(FeedType(id: 'f', name: 'Grower', unitCost: 30));
        fake.health.add(
          HealthEvent(
            id: 'treat1',
            pigId: pig.id,
            date: DateTime.now(),
            eventType: 'injury',
            symptom: 'leg wound',
            medication: 'Oxytetracycline',
            cost: 40,
            costKnown: true,
            costScope: 'per_pig_treatment',
            schedule: 'monthly',
            frequencyPerMonth: 1,
            outcome: 'ongoing',
          ),
        );

        await pumpScreen(tester, PigDetailScreen(pig: pig));

        expect(find.textContaining('Oxytetracycline'), findsWidgets);
        expect(find.textContaining('actual_logged_condition'), findsOneWidget);
        expect(find.textContaining('health_log_actual'), findsOneWidget);
        expect(find.textContaining('Health log recorded'), findsWidgets);
        expect(
          find.textContaining('40'),
          findsWidgets,
        ); // actual + per-pig + monthly rendering
        expect(find.textContaining('Monthly medication'), findsNothing);
        expect(find.textContaining('monthly total unknown'), findsNothing);
        expect(find.textContaining('Est. budget'), findsWidgets);
        expect(find.textContaining('Monthly projection'), findsWidgets);
        expect(
          find.textContaining('Monthly projection (schedule verified)'),
          findsWidgets,
        );
        expect(
          find.textContaining('Actual recorded medication this month'),
          findsNothing,
        );
        expect(find.textContaining('Actual recorded by scope'), findsNothing);
      },
    );

    testWidgets(
      'actual recorded custom medication + explicitly known price; no invented matching',
      (tester) async {
        final pig = seededPig();
        fake.feeds.add(FeedType(id: 'f', name: 'Grower', unitCost: 30));
        fake.health.add(
          HealthEvent(
            id: 'custom1',
            pigId: pig.id,
            date: DateTime.now(),
            eventType: 'treatment',
            medication: 'Vet-specific paste X',
            cost: 12.5,
            costKnown: true,
            costScope: 'per_pig_treatment',
            schedule: 'actual_log',
            outcome: 'ongoing',
          ),
        );

        await pumpScreen(tester, PigDetailScreen(pig: pig));
        expect(find.textContaining('Vet-specific paste X'), findsWidgets);
        expect(find.textContaining('12.50'), findsWidgets);
        expect(find.textContaining('monthly medication unknown'), findsNothing);
        expect(find.textContaining('Monthly medication'), findsNothing);
        expect(
          find.textContaining(
            'Monthly projection (price-only; schedule not verified)',
          ),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'recovered condition returns routine; unknown cost stays unknown',
      (tester) async {
        final pig = seededPig();
        fake.health.add(
          HealthEvent(
            id: 'recovered1',
            pigId: pig.id,
            date: DateTime.now(),
            eventType: 'injury',
            symptom: 'healed',
            medication: 'Ivermectin',
            outcome: 'recovered',
          ),
        );

        await pumpScreen(tester, PigDetailScreen(pig: pig));
        expect(find.textContaining('Condition'), findsWidgets);
        expect(find.textContaining('actual_logged_condition'), findsNothing);
        expect(find.textContaining('conditional_pending_vet'), findsNothing);
        expect(
          find.textContaining('no explicitly recorded medication cost'),
          findsNothing,
        );
        expect(
          find.textContaining(
            'no verified internet per-pig per-treatment price',
          ),
          findsNothing,
        );
        expect(find.textContaining('Package price'), findsOneWidget);
        expect(
          find.textContaining(
            'No active conditional health event changes routine',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'conditional event died disables recommendation + budget; does not infer recovery',
      (tester) async {
        final pig = seededPig();
        fake.health.add(
          HealthEvent(
            id: 'died1',
            pigId: pig.id,
            date: DateTime.now(),
            eventType: 'injury',
            medication: 'Ivermectin',
            outcome: 'died',
          ),
        );

        await pumpScreen(tester, PigDetailScreen(pig: pig));
        expect(find.text('not_applicable'), findsOneWidget);
        expect(
          find.textContaining('No recommendation; not applicable'),
          findsWidgets,
        );
        expect(
          find.textContaining('Conditional health event died'),
          findsOneWidget,
        );
        expect(find.textContaining('actual_logged'), findsNothing);
        expect(find.textContaining('conditional_pending_vet'), findsNothing);
      },
    );

    testWidgets('inactive hog disables conditional + routine medication', (
      tester,
    ) async {
      final seeded = seededPig();
      final pig = Pig(
        id: seeded.id,
        tag: seeded.tag,
        pigType: seeded.pigType,
        status: 'died',
        targetWeight: seeded.targetWeight,
      );
      fake.health.add(
        HealthEvent(
          id: 'ongoing1',
          pigId: pig.id,
          date: DateTime.now(),
          eventType: 'illness',
          outcome: 'ongoing',
        ),
      );

      await pumpScreen(tester, PigDetailScreen(pig: pig));
      expect(find.text('not_applicable'), findsOneWidget);
      expect(find.textContaining('Hog inactive'), findsOneWidget);
      expect(
        find.textContaining('No recommendation; not applicable'),
        findsWidgets,
      );
      expect(find.textContaining('Pig Technician assessment'), findsNothing);
    });

    testWidgets(
      'package + course + event-total costs stay separate from per-pig projected budget',
      (tester) async {
        final pig = seededPig();
        fake.health.add(
          HealthEvent(
            id: 'package1',
            pigId: pig.id,
            date: DateTime.now(),
            eventType: 'treatment',
            medication: 'Vet package X',
            cost: 327,
            costKnown: true,
            costScope: 'package',
            schedule: 'monthly',
            frequencyPerMonth: 1,
            outcome: 'ongoing',
          ),
        );

        await pumpScreen(tester, PigDetailScreen(pig: pig));
        expect(
          find.textContaining('Actual recorded medication this month'),
          findsNothing,
        );
        expect(find.textContaining('Actual recorded by scope'), findsNothing);
        expect(find.textContaining('package'), findsWidgets);
        expect(
          find.textContaining(
            'no verified internet per-pig per-treatment price',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('monthly total unknown'), findsOneWidget);
        expect(
          find.textContaining(
            'recorded per-pig per-treatment; projected separately',
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'actual PHP0 per-pig per-treatment is known; unknown numeric 0 is not',
      (tester) async {
        final pig = seededPig();
        fake.feeds.add(FeedType(id: 'f', name: 'Grower', unitCost: 30));
        fake.health.add(
          HealthEvent(
            id: 'zero1',
            pigId: pig.id,
            date: DateTime.now(),
            eventType: 'treatment',
            medication: 'Recorded free medication',
            cost: 0,
            costKnown: true,
            costScope: 'per_pig_treatment',
            schedule: 'monthly',
            frequencyPerMonth: 1,
            outcome: 'ongoing',
          ),
        );

        await pumpScreen(tester, PigDetailScreen(pig: pig));
        expect(
          find.textContaining('₱0.00 per pig per treatment'),
          findsOneWidget,
        );
        expect(find.textContaining('₱0.00 recorded'), findsNothing);
        expect(
          find.textContaining(
            'no verified internet per-pig per-treatment price',
          ),
          findsNothing,
        );
        expect(find.textContaining('monthly total unknown'), findsNothing);
      },
    );
  });
}
