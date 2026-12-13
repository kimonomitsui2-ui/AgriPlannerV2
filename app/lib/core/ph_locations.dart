import 'dart:convert';

import 'package:flutter/services.dart';

/// A selected Philippine location. Stored on the farm record so the backend
/// can localize market prices and disease alerts.
class PhLocation {
  final String region;
  final String province;
  final String city;

  const PhLocation({this.region = '', this.province = '', this.city = ''});

  bool get isEmpty => region.isEmpty && province.isEmpty && city.isEmpty;

  /// The most specific available label (city > province > region).
  String get label {
    if (city.isNotEmpty) return city;
    if (province.isNotEmpty) return province;
    return region;
  }

  /// Must match the backend key: "region|province|city" lower-cased.
  String get key => '$region|$province|$city'.toLowerCase();

  PhLocation copyWith({String? region, String? province, String? city}) =>
      PhLocation(
        region: region ?? this.region,
        province: province ?? this.province,
        city: city ?? this.city,
      );

  @override
  String toString() => label;
}

class PhProvince {
  final String name;
  final List<String> cities;
  const PhProvince(this.name, this.cities);
}

class PhRegion {
  final String name;
  final List<PhProvince> provinces;
  const PhRegion(this.name, this.provinces);
}

class PhLocations {
  static List<PhRegion>? _cache;

  static Future<List<PhRegion>> load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString('assets/ph_locations.json');
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final regions = (map['regions'] as List).map((r) {
      final rm = r as Map<String, dynamic>;
      final provinces = (rm['provinces'] as List).map((p) {
        final pm = p as Map<String, dynamic>;
        return PhProvince(
          pm['name'] as String,
          (pm['cities'] as List).cast<String>(),
        );
      }).toList();
      return PhRegion(rm['name'] as String, provinces);
    }).toList();
    _cache = regions;
    return regions;
  }
}
