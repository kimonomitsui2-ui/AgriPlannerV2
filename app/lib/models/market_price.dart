import 'package:pocketbase/pocketbase.dart';

import '../core/format.dart';
import 'record_utils.dart';

class MarketPrice {
  final String id;
  final DateTime date;
  final double pricePerKg;
  final String source;
  final String sourceUrl;
  final bool isManual;
  final String notes;
  final String locationLabel;
  final String category; // market_hog_price|medicine_price|feed_price|vet_pig_technician_service
  final String scope; // local|national

  MarketPrice({
    required this.id,
    required this.date,
    required this.pricePerKg,
    this.source = '',
    this.sourceUrl = '',
    this.isManual = false,
    this.notes = '',
    this.locationLabel = '',
    this.category = 'market_hog_price',
    this.scope = 'local',
  });

  factory MarketPrice.fromRecord(RecordModel r) => MarketPrice(
    id: r.id,
    date: parsePbDate(r.getStringValue('date')) ?? DateTime.now(),
    pricePerKg: recNum0(r, 'pricePerKg'),
    source: r.getStringValue('source'),
    sourceUrl: r.getStringValue('sourceUrl'),
    isManual: recBool(r, 'isManual') ?? false,
    notes: r.getStringValue('notes'),
    locationLabel: r.getStringValue('locationLabel'),
    category: r.getStringValue('category').isEmpty
        ? 'market_hog_price'
        : r.getStringValue('category'),
    scope: r.getStringValue('scope').isEmpty
        ? 'local'
        : r.getStringValue('scope'),
  );

  Map<String, dynamic> toBody({
    required String locationKey,
    required String region,
    required String province,
    required String city,
  }) => {
    'locationKey': locationKey,
    'region': region,
    'province': province,
    'city': city,
    'date': toPbDate(date),
    'pricePerKg': pricePerKg,
    'commodity': 'hog/pork',
    'source': source.isEmpty ? 'Manual' : source,
    'sourceUrl': sourceUrl,
    'isManual': true,
    'notes': notes,
    'category': category.isEmpty ? 'market_hog_price' : category,
    'scope': scope.isEmpty ? 'local' : scope,
  };

  Map<String, dynamic> toRow() => {
    'id': id,
    'date': toPbDate(date),
    'pricePerKg': pricePerKg,
    'source': source,
    'sourceUrl': sourceUrl,
    'isManual': isManual,
    'notes': notes,
    'category': category.isEmpty ? 'market_hog_price' : category,
    'scope': scope.isEmpty ? 'local' : scope,
    'locationLabel': locationLabel,
  };

  factory MarketPrice.fromRow(Map<String, dynamic> row) => MarketPrice(
    id: row['id'] as String,
    date: parsePbDate(row['date'] as String) ?? DateTime.now(),
    pricePerKg: (row['pricePerKg'] as num).toDouble(),
    source: row['source'] as String,
    sourceUrl: row['sourceUrl'] as String,
    isManual: row['isManual'] == true,
    notes: row['notes'] as String,
    locationLabel: row['locationLabel'] as String,
    category: (row['category'] as String?)?.isNotEmpty == true
        ? row['category'] as String
        : 'market_hog_price',
    scope: (row['scope'] as String?)?.isNotEmpty == true
        ? row['scope'] as String
        : 'local',
  );
}
