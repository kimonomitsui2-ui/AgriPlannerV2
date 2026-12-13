// Purpose: Verify verified market/medicine/feed/vet category + local/national filters + sorting + no invented rows.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/models/market_price.dart';
import 'package:agri_planner/models/news_item.dart';
import 'package:agri_planner/screens/news/news_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
    AppSession.instance.farm = RecordModel.fromJson({
      'id': 'farm1',
      'region': 'National Capital Region',
      'province': 'Metro Manila',
      'city': 'Quezon City',
    });
  });

  testWidgets('category + local/national + sort filters only recorded rows', (
    tester,
  ) async {
    final now = DateTime.now();
    fake.prices.addAll([
      MarketPrice(id: 'h1', date: now, pricePerKg: 250),
      MarketPrice(
        id: 'm1',
        date: now,
        pricePerKg: 100,
        category: 'medicine_price',
        source: 'Local medicine record',
      ),
      MarketPrice(
        id: 'm2',
        date: now,
        pricePerKg: 200,
        category: 'medicine_price',
        scope: 'national',
        source: 'National medicine record',
      ),
      MarketPrice(
        id: 'm3',
        date: now,
        pricePerKg: 300,
        category: 'medicine_price',
        scope: 'national',
        source: 'National medicine high',
      ),
      MarketPrice(
        id: 'f1',
        date: now,
        pricePerKg: 40,
        category: 'feed_price',
        source: 'Feed record',
      ),
      MarketPrice(
        id: 'v1',
        date: now,
        pricePerKg: 500,
        category: 'vet_pig_technician_service',
        source: 'Vet record',
      ),
    ]);

    await pumpScreen(tester, const NewsScreen());
    await tester.tap(find.widgetWithText(ChoiceChip, 'Medicine price').first);
    await tester.pump();

    expect(find.textContaining('Local medicine record'), findsOneWidget);
    expect(find.textContaining('National medicine record'), findsOneWidget);
    expect(find.textContaining('Feed record'), findsNothing);
    expect(find.textContaining('Vet record'), findsNothing);

    await selectDropdown(tester, 'Local / National', 'National');
    expect(find.textContaining('Local medicine record'), findsNothing);
    expect(find.textContaining('National medicine record'), findsOneWidget);
    expect(find.textContaining('National medicine high'), findsOneWidget);

    await selectDropdown(tester, 'Sort', 'Price high-low');
    expect(find.textContaining('National medicine record'), findsOneWidget);
    final highY = tester
        .getTopLeft(find.textContaining('National medicine high'))
        .dy;
    final lowY = tester
        .getTopLeft(find.textContaining('National medicine record'))
        .dy;
    expect(highY, lessThan(lowY));
  });

  testWidgets('services + market share scope/sort; service local/national', (
    tester,
  ) async {
    final now = DateTime.now();
    fake.news.addAll([
      NewsItem(
        id: 's-local',
        title: 'Local pig veterinarian service',
        source: 'Verified local source',
        category: 'service',
        scope: 'local',
        publishedDate: now.subtract(const Duration(days: 2)),
      ),
      NewsItem(
        id: 's-national',
        title: 'National pig technician service',
        source: 'Verified national source',
        category: 'service',
        scope: 'national',
        publishedDate: now.subtract(const Duration(days: 1)),
      ),
      NewsItem(
        id: 'm-national',
        title: 'National pork market price',
        source: 'Market source',
        category: 'market_price',
        scope: 'national',
        publishedDate: now,
      ),
    ]);

    await pumpScreen(tester, const NewsScreen());
    final servicesChip = find.widgetWithText(ChoiceChip, 'Services');
    await tester.ensureVisible(servicesChip);
    await tester.tap(servicesChip);
    await tester.pump();

    expect(find.text('Local pig veterinarian service'), findsOneWidget);
    expect(find.text('National pig technician service'), findsOneWidget);
    expect(find.text('National pork market price'), findsNothing);
    expect(find.text('Local'), findsWidgets);
    expect(find.text('National'), findsWidgets);

    final scopeField = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> &&
          w.decoration.labelText == 'Local / National',
    );
    await tester.ensureVisible(scopeField);
    tester
        .widget<DropdownButtonFormField<String>>(scopeField)
        .onChanged
        ?.call('national');
    await tester.pump();
    expect(find.text('Local pig veterinarian service'), findsNothing);
    expect(find.text('National pig technician service'), findsOneWidget);

    await selectDropdown(tester, 'Sort', 'Oldest');
    expect(find.text('National pig technician service'), findsOneWidget);
    await selectDropdown(tester, 'Local / National', 'All locations');
    final localY = tester.getTopLeft(
      find.text('Local pig veterinarian service'),
    );
    final nationalY = tester.getTopLeft(
      find.text('National pig technician service'),
    );
    expect(localY.dy, lessThan(nationalY.dy));
  });

  testWidgets('unsupported category shows no verified data, not PHP0', (
    tester,
  ) async {
    await pumpScreen(tester, const NewsScreen());
    await tester.tap(
      find.widgetWithText(ChoiceChip, 'Vet/Pig Technician service').first,
    );
    await tester.pump();
    expect(find.textContaining('No verified price'), findsOneWidget);
    expect(find.textContaining('PHP0'), findsNothing);
  });
}
