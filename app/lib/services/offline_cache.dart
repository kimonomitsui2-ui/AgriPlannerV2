import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/market_price.dart';
import '../models/news_item.dart';

/// Small SharedPreferences-backed read cache for News & Trends content, so
/// the last downloaded articles and hog prices remain viewable offline.
class OfflineCache {
  OfflineCache._();
  static final OfflineCache instance = OfflineCache._();

  static const _pricesKey = 'cache_prices';
  static const _newsKey = 'cache_news';

  Future<void> saveNews(List<MarketPrice> prices, List<NewsItem> news) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _pricesKey,
      jsonEncode(prices.map((p) => p.toRow()).toList()),
    );
    await prefs.setString(
      _newsKey,
      jsonEncode(news.map((n) => n.toRow()).toList()),
    );
  }

  Future<(List<MarketPrice>, List<NewsItem>)?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final pricesRaw = prefs.getString(_pricesKey);
    final newsRaw = prefs.getString(_newsKey);
    if (pricesRaw == null || newsRaw == null) return null;
    try {
      final prices = (jsonDecode(pricesRaw) as List)
          .map((e) => MarketPrice.fromRow(e as Map<String, dynamic>))
          .toList();
      final news = (jsonDecode(newsRaw) as List)
          .map((e) => NewsItem.fromRow(e as Map<String, dynamic>))
          .toList();
      return (prices, news);
    } catch (_) {
      return null;
    }
  }
}
