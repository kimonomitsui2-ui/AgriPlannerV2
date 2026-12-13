// Purpose: Regression tests for Cycle 6: news — no location shows prompt, no add-price FAB.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/models/market_price.dart';
import 'package:agri_planner/models/news_item.dart';
import 'package:agri_planner/screens/dashboard/dashboard_screen.dart';
import 'package:agri_planner/screens/news/news_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  void setLocation() {
    AppSession.instance.farm = RecordModel.fromJson({
      'id': 'farm1',
      'name': 'Test Farm',
      'region': 'National Capital Region',
      'province': 'Metro Manila',
      'city': 'Quezon City',
    });
  }

  NewsItem news(String id, String title, String category, int hoursAgo) =>
      NewsItem(
        id: id,
        title: title,
        category: category,
        source: 'DA',
        summary: 'Summary of $title',
        publishedDate: DateTime.now().subtract(Duration(hours: hoursAgo)),
      );

  testWidgets('Cycle 6: news — no location shows prompt, no add-price FAB', (
    tester,
  ) async {
    await pumpScreen(tester, const NewsScreen());

    expect(find.text('Set your farm location'), findsOneWidget);
    expect(find.textContaining('Choose a region/province'), findsOneWidget);
    expect(find.byIcon(Icons.place_outlined), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byIcon(Icons.refresh), findsNothing);
  });

  testWidgets('Cycle 6: news — seeded prices + news render with location', (
    tester,
  ) async {
    setLocation();
    final now = DateTime.now();
    fake.prices.addAll([
      MarketPrice(
        id: 'mp1',
        date: now.subtract(const Duration(days: 6)),
        pricePerKg: 240,
      ),
      MarketPrice(id: 'mp2', date: now, pricePerKg: 250),
    ]);
    fake.news.addAll([
      news('n1', 'ASF update in QC', 'disease', 3),
      news('n2', 'Hog price up on high demand', 'market_price', 2),
      news('n3', 'Govt hog farm loan program opens', 'general', 1),
    ]);

    await pumpScreen(tester, const NewsScreen());

    expect(find.text('Watching: Quezon City'), findsOneWidget);
    expect(find.text('Market prices & services'), findsOneWidget);
    expect(find.textContaining('₱250.00'), findsWidgets);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Add price'), findsNothing);

    await scrollToText(tester, 'ASF update in QC');
    await scrollToText(tester, 'Hog price up on high demand');
    await scrollToText(tester, 'Govt hog farm loan program opens');
  });

  testWidgets('Cycle 6: news — category chips filter the list', (tester) async {
    setLocation();
    fake.news.addAll([
      news('n1', 'ASF update in QC', 'disease', 3),
      news('n2', 'Hog price up on high demand', 'market_price', 2),
      news('n3', 'Govt hog farm loan program opens', 'general', 1),
    ]);

    await pumpScreen(tester, const NewsScreen());
    await scrollToText(tester, 'Disease alerts');

    await tester.tap(find.text('Disease alerts'));
    await settle(tester, 300);
    expect(find.text('ASF update in QC'), findsOneWidget);
    expect(find.text('Hog price up on high demand'), findsNothing);

    await scrollToText(tester, 'Market');
    await tester.tap(find.text('Market'));
    await settle(tester, 300);
    expect(find.text('Hog price up on high demand'), findsOneWidget);
    expect(find.text('ASF update in QC'), findsNothing);
  });

  testWidgets('Cycle 6: news — refresh shows the cached snack', (tester) async {
    setLocation();
    await pumpScreen(tester, const NewsScreen());

    await tester.tap(find.byIcon(Icons.refresh));
    await settle(tester, 500);
    expect(find.textContaining('Already up to date'), findsOneWidget);
  });

  testWidgets('Cycle 6: news - manual add price is removed', (tester) async {
    setLocation();
    await pumpScreen(tester, const NewsScreen());
    expect(find.textContaining('No verified price data yet.'), findsOneWidget);
    expect(find.text('Add price'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('Cycle 6: dashboard — news & trends card without location', (
    tester,
  ) async {
    await pumpScreen(tester, const DashboardScreen());
    await scrollToText(tester, 'News & Trends');
    expect(
      find.textContaining('Set your farm location to get local market'),
      findsOneWidget,
    );
    expect(find.text('Set location'), findsOneWidget);
  });

  testWidgets('Cycle 6: dashboard — news & trends card shows local data', (
    tester,
  ) async {
    setLocation();
    fake.prices.add(
      MarketPrice(id: 'mp1', date: DateTime.now(), pricePerKg: 250),
    );
    fake.news.add(news('n1', 'ASF update in QC', 'disease', 3));

    await pumpScreen(tester, const DashboardScreen());
    await scrollToText(tester, 'Hog price ₱250.00/kg');
    await scrollToText(tester, 'ASF update in QC');
  });

  testWidgets('Cycle 6: dashboard — View all opens the news screen', (
    tester,
  ) async {
    setLocation();
    fake.news.add(news('n1', 'ASF update in QC', 'disease', 3));

    await pumpScreen(tester, const DashboardScreen());
    await scrollToText(tester, 'View all');
    await tester.ensureVisible(find.text('View all'));
    await tester.pump();
    await tester.tap(find.text('View all'));
    await settle(tester, 400);

    expect(find.byType(NewsScreen), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'News & Trends'), findsOneWidget);
  });
}
