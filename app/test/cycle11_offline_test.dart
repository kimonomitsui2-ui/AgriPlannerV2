// Purpose: Regression tests for Cycle 11: offline cache — round trips prices + news.
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/models/market_price.dart';
import 'package:agri_planner/models/news_item.dart';
import 'package:agri_planner/screens/news/news_screen.dart';
import 'package:agri_planner/services/offline_cache.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets('Cycle 11: offline cache — round trips prices + news', (
    tester,
  ) async {
    final price = MarketPrice(
      id: 'mp1',
      date: DateTime(2026, 9, 27),
      pricePerKg: 250.5,
      source: 'Manual',
      isManual: true,
      notes: 'local',
    );
    final news = NewsItem(
      id: 'n1',
      title: 'ASF alert in Batangas',
      summary: 'Zone 1 confirmed',
      category: 'disease',
      publishedDate: DateTime(2026, 9, 26),
    );

    await OfflineCache.instance.saveNews([price], [news]);
    final restored = await OfflineCache.instance.read();

    expect(restored, isNotNull);
    expect(restored!.$1.single.id, 'mp1');
    expect(restored.$1.single.pricePerKg, 250.5);
    expect(restored.$2.single.title, 'ASF alert in Batangas');
    expect(restored.$2.single.category, 'disease');
    expect(restored.$2.single.publishedDate, DateTime(2026, 9, 26));
  });

  testWidgets('Cycle 11: news screen shows offline banner + cached data', (
    tester,
  ) async {
    final now = DateTime.now();
    await OfflineCache.instance.saveNews(
      [
        MarketPrice(
          id: 'mp1',
          date: now,
          pricePerKg: 240,
          source: 'Manual',
          isManual: true,
        ),
      ],
      [
        NewsItem(
          id: 'n1',
          title: 'Cached ASF article',
          category: 'disease',
          publishedDate: now,
        ),
      ],
    );

    AppSession.instance.farm = RecordModel.fromJson({
      'id': 'farm1',
      'name': 'Test Farm',
      'region': 'Western Visayas',
      'province': 'Negros Occidental',
      'city': 'Escalante',
    });

    fake.failNewsLoad = true;

    await pumpScreen(tester, const NewsScreen());

    expect(
      find.text(
        'Offline — showing last downloaded data. Reconnect to refresh.',
      ),
      findsOneWidget,
    );
    await scrollToText(tester, 'Cached ASF article');
    expect(find.text('Cached ASF article'), findsOneWidget);
    expect(find.textContaining('240'), findsWidgets);
  });

  testWidgets('Cycle 11: news screen errors when nothing cached', (
    tester,
  ) async {
    AppSession.instance.farm = RecordModel.fromJson({
      'id': 'farm1',
      'name': 'Test Farm',
      'region': 'Western Visayas',
      'province': 'Negros Occidental',
      'city': 'Escalante',
    });
    fake.failNewsLoad = true;

    await pumpScreen(tester, const NewsScreen());

    // Error copy is farmer-actionable; it no longer interpolates the raw
    // ClientException ("Failed to load news & trends: ApiError: 404, url: ...").
    expect(find.textContaining("Couldn't load news & trends"), findsOneWidget);
  });
}
