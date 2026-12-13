// Purpose: Regression tests for returns 0 with fewer than two records.
import 'package:flutter_test/flutter_test.dart';

import 'package:agri_planner/core/breed_growth.dart';

import 'package:agri_planner/core/constants.dart';
import 'package:agri_planner/models/budget.dart';
import 'package:agri_planner/models/breeding_event.dart';
import 'package:agri_planner/models/expense.dart';
import 'package:agri_planner/models/feed_type.dart';
import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/services/forecast.dart';

void main() {
  group('computeAdg', () {
    test('returns 0 with fewer than two records', () {
      final g = [
        GrowthRecord(
          id: '1',
          pigId: 'p',
          date: DateTime(2026, 1, 1),
          weight: 20,
        ),
      ];
      expect(computeAdg(g), 0);
    });

    test('computes kg/day from first to last weight', () {
      final g = [
        GrowthRecord(
          id: '1',
          pigId: 'p',
          date: DateTime(2026, 1, 1),
          weight: 20,
        ),
        GrowthRecord(
          id: '2',
          pigId: 'p',
          date: DateTime(2026, 2, 1),
          weight: 50,
        ),
      ];
      // 31 days, 30 kg gain
      expect(computeAdg(g), closeTo(30 / 31, 0.001));
    });

    test('returns 0 when dates are identical', () {
      final g = [
        GrowthRecord(
          id: '1',
          pigId: 'p',
          date: DateTime(2026, 1, 1),
          weight: 20,
        ),
        GrowthRecord(
          id: '2',
          pigId: 'p',
          date: DateTime(2026, 1, 1),
          weight: 50,
        ),
      ];
      expect(computeAdg(g), 0);
    });
  });

  group('forecastMarketDate', () {
    test('uses default ADG when no weights', () {
      final f = forecastMarketDate(
        targetWeight: 100,
        growth: const [],
        defaultAdg: 0.5,
      );
      expect(f.adg, 0.5);
      expect(f.fromGrowth, isFalse);
      expect(f.lastWeight, 0);
      expect(f.daysToTarget, 200);
    });

    test('reports NO projected date when the hog has never been weighed', () {
      // Regression: this used to project from a 0 kg starting weight and
      // publish a confident market date for an unmeasured animal.
      final f = forecastMarketDate(
        targetWeight: 100,
        growth: const [],
        defaultAdg: 0.65,
      );
      expect(f.projectedDate, isNull);
    });

    test('target reached means zero days', () {
      final f = forecastMarketDate(
        targetWeight: 80,
        growth: [
          GrowthRecord(
            id: '1',
            pigId: 'p',
            date: DateTime(2026, 1, 1),
            weight: 90,
          ),
        ],
        defaultAdg: 0.65,
      );
      expect(f.daysToTarget, 0);
      expect(f.lastWeight, 90);
    });

    test('anchors the projection on the LAST WEIGH-IN, not on today', () {
      // Regression: the projection was once anchored on DateTime.now(), so a
      // hog last weighed 60 days ago had its market date pushed 60 days out.
      final lastWeighIn = DateTime(2026, 8, 17);
      final f = forecastMarketDate(
        targetWeight: 100,
        growth: [
          GrowthRecord(
            id: '1',
            pigId: 'p',
            date: DateTime(2026, 7, 1),
            weight: 40,
          ),
          GrowthRecord(id: '2', pigId: 'p', date: lastWeighIn, weight: 60),
        ],
      );
      expect(f.fromGrowth, isTrue);
      // 20 kg over 47 days = 0.4255 kg/day; 40 kg remaining -> 94 days.
      expect(f.daysToTarget, 94);
      // Exact equality pins the anchor. If this regressed to DateTime.now()
      // the assertion fails on any day after the last weigh-in.
      expect(f.projectedDate, lastWeighIn.add(const Duration(days: 94)));
    });

    test('a stale weigh-in does not inflate the market date', () {
      final old = forecastMarketDate(
        targetWeight: 100,
        growth: [
          GrowthRecord(
            id: '1',
            pigId: 'p',
            date: DateTime(2020, 1, 1),
            weight: 40,
          ),
          GrowthRecord(
            id: '2',
            pigId: 'p',
            date: DateTime(2020, 2, 17),
            weight: 60,
          ),
        ],
      );
      final recent = forecastMarketDate(
        targetWeight: 100,
        growth: [
          GrowthRecord(
            id: '1',
            pigId: 'p',
            date: DateTime(2026, 7, 1),
            weight: 40,
          ),
          GrowthRecord(
            id: '2',
            pigId: 'p',
            date: DateTime(2026, 8, 17),
            weight: 60,
          ),
        ],
      );
      // Identical growth pattern -> identical days-to-target, and the
      // projected date tracks the weigh-in, not the wall clock.
      expect(old.daysToTarget, recent.daysToTarget);
      expect(old.projectedDate!.isBefore(recent.projectedDate!), isTrue);
    });

    test('does not claim a measured ADG from a single weigh-in', () {
      final f = forecastMarketDate(
        targetWeight: 100,
        growth: [
          GrowthRecord(
            id: '1',
            pigId: 'p',
            date: DateTime(2026, 1, 1),
            weight: 50,
          ),
        ],
      );
      expect(f.fromGrowth, isFalse);
      expect(f.lastWeight, 50);
    });
  });

  group('forecastFeed', () {
    test('falls back to estimate when no consumption recorded', () {
      final feeds = [
        FeedType(id: 'f1', name: 'Grower', unit: 'kg', unitCost: 25),
      ];
      final pigs = [
        Pig(id: 'p1', tag: 'A', status: 'active', initialWeight: 20),
        Pig(id: 'p2', tag: 'B', status: 'active', initialWeight: 80),
      ];
      final f = forecastFeed(
        feeds: feeds,
        fatteningPigs: pigs,
        estimateKgPerPigPerDay: 2.0,
      );
      expect(f.usingEstimate, isTrue);
      expect(f.activePigs, 2);
      expect(f.dailyFeedKg, 4.0);
      expect(f.hasFeedCost, isTrue);
    });

    test('reports hasFeedCost false when NO feed has a price', () {
      // Regression: costPerKg returns `unitCost ?? 0`, so feeds with a blank
      // cost produced a mean of 0.0 rather than null. The Dashboard then
      // rendered a confident "Monthly feed est. ₱0.00" on a farm that had
      // never entered a price. Now the UI says "no price yet".
      final pigs = [
        Pig(
          id: 'p1',
          tag: 'A',
          status: 'active',
          initialWeight: 20,
          targetWeight: 100,
        ),
      ];
      final f = forecastFeed(
        feeds: [
          FeedType(id: 'f1', name: 'Grower', unit: 'kg'), // no unitCost
        ],
        fatteningPigs: pigs,
        estimateKgPerPigPerDay: 2.0,
      );
      expect(f.hasFeedCost, isFalse);
      expect(f.monthlyCost, 0);
    });

    test('averages only over feeds that have a price', () {
      // A free/uncosted feed must not drag a priced feed's average to zero.
      final pigs = [
        Pig(
          id: 'p1',
          tag: 'A',
          status: 'active',
          initialWeight: 20,
          targetWeight: 100,
        ),
      ];
      final f = forecastFeed(
        feeds: [
          FeedType(id: 'f1', name: 'Priced', unit: 'kg', unitCost: 50),
          FeedType(id: 'f2', name: 'Uncosted', unit: 'kg'), // cost 0
        ],
        fatteningPigs: pigs,
        estimateKgPerPigPerDay: 2.0,
      );
      expect(f.hasFeedCost, isTrue);
      // dailyFeedKg = 2.0 for one pig -> monthly 60 kg -> 60 * 50 = 3000.
      // Averaging over both feeds would have given 25 -> 1500.
      expect(f.monthlyCost, closeTo(3000, 0.01));
    });

    test('measures remaining days from the LATEST weigh-in, not arrival', () {
      // Regression: remaining days were computed from initialWeight, so a hog
      // that arrived at 20 kg and reached 95 kg was still treated as having
      // 80 kg to gain - a ~10x overstatement of the feed still required.
      final pigs = [
        Pig(
          id: 'p1',
          tag: 'A',
          status: 'active',
          initialWeight: 20,
          targetWeight: 100,
        ),
      ];
      final growth = {
        'p1': [
          GrowthRecord(
            id: 'g1',
            pigId: 'p1',
            date: DateTime(2026, 1, 1),
            weight: 20,
          ),
          GrowthRecord(
            id: 'g2',
            pigId: 'p1',
            date: DateTime(2026, 8, 1),
            weight: 95,
          ),
        ],
      };
      final f = forecastFeed(
        feeds: [FeedType(id: 'f1', name: 'Grower', unit: 'kg', unitCost: 25)],
        fatteningPigs: pigs,
        growthByPig: growth,
        estimateKgPerPigPerDay: 2.0,
      );
      // Latest weigh-in is 95 kg against a 100 kg target, so only 5 kg
      // remain. Measured gain is 75 kg over 212 days = 0.3538 kg/day,
      // so ~14 days - not the ~123 days the arrival weight produced.
      expect(f.avgRemainingDays, closeTo(5 / (75 / 212), 0.1));
      expect(f.avgRemainingDays, lessThan(20));
    });

    test('falls back to initial weight when a hog has no weigh-ins', () {
      final pigs = [
        Pig(
          id: 'p1',
          tag: 'A',
          status: 'active',
          initialWeight: 20,
          targetWeight: 100,
        ),
      ];
      final f = forecastFeed(
        feeds: [FeedType(id: 'f1', name: 'Grower', unit: 'kg', unitCost: 25)],
        fatteningPigs: pigs,
        estimateKgPerPigPerDay: 2.0,
      );
      // 80 kg remaining / 0.65 kg per day.
      expect(f.avgRemainingDays, closeTo(80 / 0.65, 0.01));
    });

    test('prefers a measured gain rate over the farm default', () {
      // A slow hog (0.1 kg/day measured) should take far longer to finish than
      // the 0.65 kg/day default would suggest.
      final pigs = [
        Pig(
          id: 'p1',
          tag: 'A',
          status: 'active',
          initialWeight: 50,
          targetWeight: 100,
        ),
      ];
      final growth = {
        'p1': [
          GrowthRecord(
            id: 'g1',
            pigId: 'p1',
            date: DateTime(2026, 1, 1),
            weight: 50,
          ),
          GrowthRecord(
            id: 'g2',
            pigId: 'p1',
            date: DateTime(2026, 11, 1),
            weight: 80,
          ),
        ],
      };
      final f = forecastFeed(
        feeds: [FeedType(id: 'f1', name: 'Grower', unit: 'kg', unitCost: 25)],
        fatteningPigs: pigs,
        growthByPig: growth,
        estimateKgPerPigPerDay: 2.0,
      );
      // 20 kg still to gain (80 -> 100) at a measured 30 kg / 304 days
      // = 0.0987 kg/day, so ~203 days. The 0.65 default would have
      // claimed ~31 days.
      expect(f.avgRemainingDays, closeTo(20 / (30 / 304), 0.5));
      expect(f.avgRemainingDays, greaterThan(150));
    });
  });

  group('planPigFeed / pickBestCheapFeed', () {
    test('picks cheapest priced feed', () {
      final feeds = [
        FeedType(id: 'a', name: 'Starter', unit: 'kg', unitCost: 40),
        FeedType(id: 'b', name: 'Grower', unit: 'kg', unitCost: 28),
        FeedType(id: 'c', name: 'Finisher', unit: 'kg', unitCost: 35),
      ];
      final best = pickBestCheapFeed(feeds);
      expect(best, isNotNull);
      expect(best!.name, 'Grower');
      expect(best.costPerKg, 28);
    });

    test('returns null when no feed has price', () {
      final feeds = [FeedType(id: 'a', name: 'Starter', unit: 'kg')];
      expect(pickBestCheapFeed(feeds), isNull);
    });

    test(
      'wider verified cheap-feed list scans all brands; B-MEG not preferred',
      () {
        final feeds = [
          FeedType(
            id: 'meg',
            name: 'B-MEG FEEDS - Premium Finisher',
            unitCost: 38,
          ),
          FeedType(id: 'pro', name: 'PRO-MIX FEEDS - Gestating', unitCost: 35),
          FeedType(
            id: 'pigrolac',
            name: 'PIGROLAC - Hog Finisher Pellet',
            unitCost: 40,
          ),
          FeedType(id: 'ultra', name: 'ULTRA PACK - Finisher', unitCost: 43),
          FeedType(id: 'farm', name: 'Farm Grower', unitCost: 32),
          FeedType(id: 'unknown', name: 'Unknown cheap label'),
        ];
        final picked = pickBestCheapFeeds(feeds, limit: 4);
        expect(picked.first.name, 'Farm Grower');
        expect(
          picked.map((f) => f.name),
          contains('B-MEG FEEDS - Premium Finisher'),
        );
        expect(
          picked.map((f) => f.name),
          contains('PRO-MIX FEEDS - Gestating'),
        );
        expect(
          picked.map((f) => f.name),
          contains('PIGROLAC - Hog Finisher Pellet'),
        );
        expect(
          picked.map((f) => f.name),
          isNot(contains('Unknown cheap label')),
        );
        expect(picked.first.name, isNot(contains('B-MEG')));
      },
    );

    test('plan uses selected feed cost and reports no-price when missing', () {
      final plan = planPigFeed(
        currentWeight: 50,
        targetWeight: 100,
        adg: 0.5,
        dailyFeedKgPerPig: 2.0,
        feed: FeedType(id: 'f1', name: 'Grower', unit: 'kg', unitCost: 30),
        medication: kMedications.first,
        overheadPerPig: 15,
      );
      // remaining 50kg at 0.5kg/day = 100 days, 200kg feed, 6000 peso feed
      expect(plan.daysToTarget, 100);
      expect(plan.feedNeededKg, 200);
      expect(plan.feedCost, 6000);
      expect(plan.feedName, 'Grower');
      expect(plan.hasFeedPrice, isTrue);
      // monthly projection: 2kg/day * 30 = 60kg/month, 60*30 = 1800/month feed
      expect(plan.dailyFeedKg, 2.0);
      expect(plan.monthlyFeedKg, 60);
      expect(plan.monthlyFeedCost, 1800);
      expect(plan.monthlyBudget, greaterThan(plan.monthlyFeedCost));
      expect(plan.monthsToTarget, closeTo(100 / 30, 0.001));

      final noPrice = planPigFeed(
        currentWeight: 50,
        targetWeight: 100,
        adg: 0.5,
        dailyFeedKgPerPig: 2.0,
        feed: FeedType(id: 'f2', name: 'Unpriced', unit: 'kg'),
        medication: kMedications.first,
        overheadPerPig: 15,
      );
      expect(noPrice.hasFeedPrice, isFalse);
      expect(noPrice.feedCost, 0);
      expect(noPrice.monthlyFeedCost, 0);
    });

    test('tracks medication price verification separately from feed price', () {
      FeedType feed() =>
          FeedType(id: 'f', name: 'Shared Grower', unit: 'kg', unitCost: 30);

      final unverifiedMedication = Medication(
        name: 'Verified name, unknown price',
        indication: 'deworming',
        dosageMgPerKg: 0.3,
        costPerTreatment: 35,
        priceVerified: false,
      );
      final unknownMedicationPrice = planPigFeed(
        currentWeight: 50,
        targetWeight: 100,
        adg: 0.5,
        dailyFeedKgPerPig: 2,
        feed: feed(),
        medication: unverifiedMedication,
        overheadPerPig: 15,
      );
      expect(unknownMedicationPrice.hasFeedPrice, isTrue);
      expect(unknownMedicationPrice.hasMedicationPrice, isFalse);

      final verifiedMedication = Medication(
        name: 'Verified shared medication',
        indication: 'deworming',
        dosageMgPerKg: 0.3,
        costPerTreatment: 30,
        priceVerified: true,
        priceSource: 'Verified veterinary price source',
      );
      final verified = planPigFeed(
        currentWeight: 50,
        targetWeight: 100,
        adg: 0.5,
        dailyFeedKgPerPig: 2,
        feed: feed(),
        medication: verifiedMedication,
        overheadPerPig: 15,
      );
      expect(verified.hasMedicationPrice, isTrue);
      expect(verified.medicationCost, 30);
      expect(verified.totalBudget, verified.feedCost + 30 + 15);
    });

    test('shared internet feeds compete with farm feeds by costPerKg', () {
      final picked = pickBestCheapFeed([
        FeedType(id: 'farm', name: 'Farm', unitCost: 45, unit: 'kg'),
        FeedType(
          id: 'shared',
          name: 'Shared internet',
          unitCost: 32,
          unit: 'kg',
          source: 'Bayawan City Price Watch',
          shared: true,
          verified: true,
        ),
      ]);
      expect(picked!.id, 'shared');
      expect(picked.source, 'Bayawan City Price Watch');
    });
  });

  group('remaining-days + verified breed/sex profiles', () {
    test('Days left = projectedDate - today, not totalDaysFromLastWeighIn', () {
      final lastWeighIn = DateTime(2026, 1, 1);
      final today = DateTime(2026, 1, 31);
      final projected = DateTime(2026, 4, 11);
      final f = MarketForecast(
        daysToTarget: 100,
        projectedDate: projected,
        adg: .5,
        fromGrowth: true,
        lastWeight: 50,
        targetWeight: 100,
        lastWeighInDate: lastWeighIn,
        adgSource: 'measured',
      );

      expect(f.daysToTarget, 100); // from last weigh-in
      expect(f.daysLeftFrom(today), 70); // from today
      expect(calendarDaysBetween(today, projected), f.daysLeftFrom(today));
      expect(f.daysLeftFrom(DateTime(2026, 4, 12)), 0); // past → ready
      expect(f.daysLeftFrom(DateTime(2026, 4, 11)), 0);
    });

    test('calendar day arithmetic is local-date + DST safe', () {
      expect(
        calendarDaysBetween(DateTime(2026, 1, 1), DateTime(2026, 1, 31)),
        30,
      );
      expect(
        calendarDaysBetween(DateTime(2026, 1, 1), DateTime(2026, 1, 1)),
        0,
      );
      expect(addCalendarDays(DateTime(2026, 3, 7, 12), 1).day, 8);
    });

    test('breed + sex lookup prefers verified sex profile then combined', () {
      final combined = findBreedGrowthProfile(breed: 'Duroc', sex: 'male');
      expect(combined, isNotNull);
      expect(combined!.sex, 'combined');
      expect(combined.breed, 'Duroc');
      expect(combined.fallbackAdgKgPerDay, isNotNull);
      expect(combined.sourceUrl, contains('baboyph.com'));
      expect(combined.sourceDate, isNotEmpty);

      // No invented separate male/female ADG for commercial breeds.
      final otherSex = findBreedGrowthProfile(breed: 'Duroc', sex: 'female');
      expect(otherSex!.sex, combined.sex);
      expect(otherSex.fallbackAdgKgPerDay, combined.fallbackAdgKgPerDay);
      expect(
        findBreedGrowthProfile(
          breed: 'Duroc',
          sex: 'male',
          requireSexMatch: true,
        ),
        isNull,
      );
    });

    test(
      'verified breed fallback uses measured individual ADG when positive',
      () {
        final single = GrowthRecord(
          id: '1',
          pigId: 'p',
          date: DateTime(2026, 1, 1),
          weight: 50,
        );
        final breedForecast = forecastMarketDate(
          targetWeight: 100,
          growth: [single],
          breed: 'Large White',
          sex: 'male',
        );
        expect(breedForecast.fromGrowth, isFalse);
        expect(breedForecast.adgSource, 'breed');
        expect(breedForecast.adg, .425);
        expect(breedForecast.projectionSourceName, contains('Large White'));
        expect(breedForecast.projectionSex, 'male');
        expect(breedForecast.projectionBreed, 'Large White');
        expect(breedForecast.breedProfile, isNotNull);

        final measured = forecastMarketDate(
          targetWeight: 100,
          growth: [
            GrowthRecord(
              id: '1',
              pigId: 'p',
              date: DateTime(2026, 1, 1),
              weight: 50,
            ),
            GrowthRecord(
              id: '2',
              pigId: 'p',
              date: DateTime(2026, 1, 2),
              weight: 51,
            ),
          ],
          breed: 'Duroc',
          sex: 'male',
        );
        expect(measured.adgSource, 'measured');
        expect(measured.adg, 1); // individual measured, not breed fallback
        expect(measured.fromGrowth, isTrue);
      },
    );

    test(
      'male/female does not invent difference when no verified sex data',
      () {
        List<GrowthRecord> one() => [
          GrowthRecord(
            id: '1',
            pigId: 'p',
            date: DateTime(2026, 1, 1),
            weight: 50,
          ),
        ];
        final male = forecastMarketDate(
          targetWeight: 100,
          growth: one(),
          breed: 'Duroc',
          sex: 'male',
        );
        final female = forecastMarketDate(
          targetWeight: 100,
          growth: one(),
          breed: 'Duroc',
          sex: 'female',
        );
        expect(male.adg, female.adg);
        expect(male.daysToTarget, female.daysToTarget);
        expect(male.adgSource, 'breed');
        expect(female.adgSource, 'breed');
      },
    );

    test(
      'Pietrain source conflict + Native/Crossbred + Other stay unknown',
      () {
        final pietrain = findBreedGrowthProfile(breed: 'Pietrain');
        expect(pietrain, isNotNull);
        expect(pietrain!.verified, 'source_conflict');

        List<GrowthRecord> one() => [
          GrowthRecord(
            id: '1',
            pigId: 'p',
            date: DateTime(2026, 1, 1),
            weight: 50,
          ),
        ];

        final conflicted = forecastMarketDate(
          targetWeight: 100,
          growth: one(),
          breed: 'Pietrain',
          sex: 'male',
        );
        expect(conflicted.adgSource, 'estimated');
        expect(conflicted.adg, kDefaultDailyGainKg);
        expect(conflicted.breedProfile, isNull);

        final native = forecastMarketDate(
          targetWeight: 100,
          growth: one(),
          breed: 'Native/Crossbred',
          sex: 'female',
        );
        expect(native.adgSource, 'estimated');
        expect(native.adg, kDefaultDailyGainKg);
        expect(native.breedProfile, isNull);

        final other = forecastMarketDate(
          targetWeight: 100,
          growth: one(),
          breed: 'Other',
        );
        expect(other.adgSource, 'estimated');
        expect(other.adg, kDefaultDailyGainKg);
        expect(other.breedProfile, isNull);
      },
    );
  });

  group('forecastExpenses', () {
    test('projects monthly spend from last 30 days', () {
      final expenses = [
        Expense(
          id: 'e1',
          date: DateTime(2026, 9, 1),
          category: 'feed',
          amount: 900,
          description: '',
        ),
      ];
      final f = forecastExpenses(
        expenses: expenses,
        now: DateTime(2026, 9, 30),
      );
      expect(f.dailyExpense, closeTo(900 / 30, 0.001));
      expect(f.monthlyProjection, closeTo(900, 0.001));
    });
  });

  group('forecastBudget', () {
    test('over budget when spent exceeds amount', () {
      final b = Budget(
        id: 'b1',
        name: 'Feed',
        startDate: DateTime(2026, 9, 1),
        endDate: DateTime(2026, 9, 30),
        amount: 1000,
      );
      final expenses = [
        Expense(
          id: 'e1',
          date: DateTime(2026, 9, 5),
          category: 'feed',
          amount: 1500,
          description: '',
        ),
      ];
      final f = forecastBudget(
        budget: b,
        expenses: expenses,
        now: DateTime(2026, 9, 10),
      );
      expect(f.spent, 1500);
      expect(f.over, isTrue);
      expect(f.utilization, greaterThan(1));
    });

    test('on track when under budget', () {
      final b = Budget(
        id: 'b1',
        name: 'Feed',
        startDate: DateTime(2026, 9, 1),
        endDate: DateTime(2026, 9, 30),
        amount: 1000,
      );
      final expenses = [
        Expense(
          id: 'e1',
          date: DateTime(2026, 9, 5),
          category: 'feed',
          amount: 100,
          description: '',
        ),
      ];
      final f = forecastBudget(
        budget: b,
        expenses: expenses,
        now: DateTime(2026, 9, 10),
      );
      expect(f.over, isFalse);
      expect(f.projectedTotal, lessThan(1000));
    });
  });

  group('upcomingBreeding', () {
    test('schedules farrowing 114 days after mating', () {
      final mating = BreedingEvent(
        id: 'ev1',
        sowPigId: 'sow1',
        eventType: 'mating',
        date: DateTime(2026, 9, 1),
      );
      final due = upcomingBreeding(
        events: [mating],
        now: DateTime(2026, 9, 16),
      );
      expect(due, hasLength(1));
      expect(due.first.kind, 'farrowing');
      expect(
        due.first.date,
        DateTime(2026, 9, 1).add(const Duration(days: 114)),
      );
      // daysUntil is relative to the injected 'now', keeping the unit test
      // deterministic regardless of the actual calendar day.
      final dueYmd = DateTime(2026, 12, 24);
      expect(
        due.first.daysUntil,
        dueYmd.difference(DateTime(2026, 9, 16)).inDays,
      );
    });

    test('schedules weaning 21 days after farrowing', () {
      final farrowing = BreedingEvent(
        id: 'ev1',
        sowPigId: 'sow1',
        eventType: 'farrowing',
        date: DateTime(2026, 10, 1),
      );
      final due = upcomingBreeding(
        events: [farrowing],
        now: DateTime(2026, 9, 16),
      );
      expect(due, hasLength(1));
      expect(due.first.kind, 'weaning');
    });

    test('KEEPS overdue events so the farmer is told the sow is past due', () {
      // Regression: these were silently dropped, so a sow whose expected
      // farrowing had already passed vanished from the Dashboard
      // "Upcoming breeding dates" card and from the Breeding screen, and the
      // farmer was never told. daysUntil clamps to 0 and the UI shows "Now".
      final mating = BreedingEvent(
        id: 'ev1',
        sowPigId: 'sow1',
        eventType: 'mating',
        date: DateTime(2026, 1, 1),
      );
      final due = upcomingBreeding(
        events: [mating],
        now: DateTime(2026, 9, 16),
      );
      expect(due, hasLength(1));
      expect(due.first.kind, 'farrowing');
      expect(
        due.first.daysUntil,
        0,
        reason: 'an overdue milestone reports 0 days, not a negative count',
      );
    });

    test('sorts overdue milestones ahead of future ones', () {
      final old = BreedingEvent(
        id: 'old',
        sowPigId: 'sow1',
        eventType: 'mating',
        date: DateTime(2026, 1, 1), // farrowing ~Apr 2026: overdue
      );
      final fresh = BreedingEvent(
        id: 'fresh',
        sowPigId: 'sow2',
        eventType: 'mating',
        date: DateTime(2026, 9, 1), // farrowing ~Dec 2026: upcoming
      );
      final due = upcomingBreeding(
        events: [fresh, old],
        now: DateTime(2026, 9, 16),
      );
      expect(due, hasLength(2));
      expect(
        due.first.date.isBefore(due.last.date),
        isTrue,
        reason: 'earliest/overdue milestone must come first',
      );
    });
  });
}
