import 'package:pocketbase/pocketbase.dart';

import '../core/format.dart';

class NewsItem {
  final String id;
  final String title;
  final String url;
  final String source;
  final String summary;
  final String category; // market_price | disease | general | service
  final String scope; // local | national
  final String locationLabel;
  final String region;
  final String province;
  final String city;
  final DateTime? publishedDate;
  final String imageUrl;

  NewsItem({
    required this.id,
    required this.title,
    this.url = '',
    this.source = '',
    this.summary = '',
    this.category = 'general',
    this.scope = 'local',
    this.locationLabel = '',
    this.region = '',
    this.province = '',
    this.city = '',
    this.publishedDate,
    this.imageUrl = '',
  });

  factory NewsItem.fromRecord(RecordModel r) => NewsItem(
    id: r.id,
    title: r.getStringValue('title'),
    url: r.getStringValue('url'),
    source: r.getStringValue('source'),
    summary: r.getStringValue('summary'),
    category: r.getStringValue('category'),
    scope: r.getStringValue('scope').isEmpty
        ? 'local'
        : r.getStringValue('scope'),
    locationLabel: r.getStringValue('locationLabel'),
    region: r.getStringValue('region'),
    province: r.getStringValue('province'),
    city: r.getStringValue('city'),
    publishedDate: parsePbDate(r.getStringValue('publishedDate')),
    imageUrl: r.getStringValue('imageUrl'),
  );

  bool get isDisease => category == 'disease';
  bool get isMarket => category == 'market_price';
  bool get isService => category == 'service';

  Map<String, dynamic> toRow() => {
    'id': id,
    'title': title,
    'url': url,
    'source': source,
    'summary': summary,
    'category': category,
    'scope': scope,
    'locationLabel': locationLabel,
    'region': region,
    'province': province,
    'city': city,
    'publishedDate': publishedDate == null ? '' : toPbDate(publishedDate!),
    'imageUrl': imageUrl,
  };

  factory NewsItem.fromRow(Map<String, dynamic> row) => NewsItem(
    id: row['id'] as String,
    title: row['title'] as String,
    url: row['url'] as String,
    source: row['source'] as String,
    summary: row['summary'] as String,
    category: row['category'] as String,
    scope: (row['scope'] as String?)?.isNotEmpty == true
        ? row['scope'] as String
        : 'local',
    locationLabel: row['locationLabel'] as String,
    region: row['region'] as String,
    province: row['province'] as String,
    city: row['city'] as String,
    publishedDate: row['publishedDate'] == null
        ? null
        : parsePbDate(row['publishedDate'] as String),
    imageUrl: row['imageUrl'] as String,
  );
}
