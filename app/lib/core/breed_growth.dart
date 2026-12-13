/// Verified / sourced breed growth references used only when an individual
/// hog has no positive measured ADG. Per-hog measured history always wins.
class BreedGrowthProfile {
  final String breed;
  final String sex; // male | female | combined
  final String pigType; // piglet | fattening | breeder | any
  final String condition; // backyard | commercial | controlled | any
  final String targetDefinition; // market-ready | native-market | ...
  final double? targetWeightKg;
  final int? expectedDaysToTargetMin;
  final int? expectedDaysToTargetMax;
  final double? adgPublishedMinKgPerDay;
  final double? adgPublishedMaxKgPerDay;
  final double? adgRealisticMinKgPerDay;
  final double? adgRealisticMaxKgPerDay;
  final double? matureWeightMinKg;
  final double? matureWeightMaxKg;
  final String sourceName;
  final String sourceUrl;
  final String sourceDate;
  final String verified; // verified | partially_verified | source_conflict
  final String notes;

  const BreedGrowthProfile({
    required this.breed,
    this.sex = 'combined',
    this.pigType = 'any',
    this.condition = 'any',
    this.targetDefinition = 'market-ready',
    this.targetWeightKg,
    this.expectedDaysToTargetMin,
    this.expectedDaysToTargetMax,
    this.adgPublishedMinKgPerDay,
    this.adgPublishedMaxKgPerDay,
    this.adgRealisticMinKgPerDay,
    this.adgRealisticMaxKgPerDay,
    this.matureWeightMinKg,
    this.matureWeightMaxKg,
    required this.sourceName,
    required this.sourceUrl,
    this.sourceDate = '2026-11-21',
    this.verified = 'verified',
    this.notes = '',
  });

  bool get hasRealisticAdg =>
      adgRealisticMinKgPerDay != null || adgRealisticMaxKgPerDay != null;
  bool get hasPublishedAdg =>
      adgPublishedMinKgPerDay != null || adgPublishedMaxKgPerDay != null;

  double? _mid(double? a, double? b) {
    if (a == null && b == null) return null;
    if (a == null) return b;
    if (b == null) return a;
    return (a + b) / 2;
  }

  double? get realisticAdgKgPerDay =>
      _mid(adgRealisticMinKgPerDay, adgRealisticMaxKgPerDay);
  double? get publishedAdgKgPerDay =>
      _mid(adgPublishedMinKgPerDay, adgPublishedMaxKgPerDay);

  /// Prefer verified realistic backyard data; otherwise verified published
  /// reference. Null means no breed-specific ADG was verified.
  double? get fallbackAdgKgPerDay =>
      realisticAdgKgPerDay ?? publishedAdgKgPerDay;

  String get adgBasis => hasRealisticAdg
      ? 'realistic'
      : hasPublishedAdg
      ? 'published'
      : 'none';

  int? get expectedDaysToTarget {
    if (expectedDaysToTargetMin == null && expectedDaysToTargetMax == null) {
      return null;
    }
    final min = expectedDaysToTargetMin ?? expectedDaysToTargetMax!;
    final max = expectedDaysToTargetMax ?? expectedDaysToTargetMin!;
    return ((min + max) / 2).round();
  }

  String get typicalDaysLabel {
    if (expectedDaysToTargetMin == null && expectedDaysToTargetMax == null) {
      return 'not verified';
    }
    if (expectedDaysToTargetMin == expectedDaysToTargetMax) {
      return '$expectedDaysToTargetMin days';
    }
    return '${expectedDaysToTargetMin ?? expectedDaysToTargetMax}–'
        '${expectedDaysToTargetMax ?? expectedDaysToTargetMin} days';
  }

  String get typicalDaysToTarget => typicalDaysLabel;
}

String normalizeBreed(String value) => value.trim().toLowerCase();

BreedGrowthProfile? findBreedGrowthProfile({
  required String breed,
  String sex = 'female',
  String pigType = 'fattening',
  String condition = 'backyard',
  bool requireSexMatch = false,
}) {
  final b = normalizeBreed(breed);
  if (b.isEmpty) return null;
  final s = sex == 'male' ? 'male' : 'female';

  const aliases = <String, String>{
    'yorkshire': 'large white',
    'large white (yorkshire)': 'large white',
    'native': 'native/crossbred',
    'native pig': 'native/crossbred',
    'native pigs': 'native/crossbred',
    'crossbred': 'native/crossbred',
    'native cross': 'native/crossbred',
    'native-crossbred': 'native/crossbred',
    'native/cross': 'native/crossbred',
  };
  final matchBreed = aliases[b] ?? b;

  BreedGrowthProfile? firstFor(String sexKey) {
    for (final p in kBreedGrowthProfiles) {
      if (normalizeBreed(p.breed) != matchBreed) continue;
      if (p.sex != sexKey) continue;
      if (p.pigType != 'any' && p.pigType != pigType) continue;
      if (p.condition != 'any' && p.condition != condition) continue;
      return p;
    }
    return null;
  }

  final sexMatch = firstFor(s);
  if (sexMatch != null) return sexMatch;
  if (requireSexMatch) return null;
  return firstFor('combined');
}

/// Conservative source snapshot. Only fields actually verified in source are
/// populated. In particular, no separate male/female rates are invented for
/// Landrace, Large White, Duroc, Pietrain, Hampshire, or Native/Crossbred.
const List<BreedGrowthProfile> kBreedGrowthProfiles = [
  BreedGrowthProfile(
    breed: 'Landrace',
    targetWeightKg: 90,
    expectedDaysToTargetMin: 155,
    expectedDaysToTargetMax: 175,
    adgPublishedMinKgPerDay: .650,
    adgPublishedMaxKgPerDay: .780,
    matureWeightMinKg: 140,
    matureWeightMaxKg: 190, // boar 170–190, sow 140–170; not per-sex split
    sourceName: 'BaboyPH verified Landrace + FAO/DAD-IS references',
    sourceUrl: 'https://baboyph.com/pigs/breeds/landrace',
    notes:
        'Market-ready 90 kg source; days-to-100 and mature weights are not interchangeable. '
        'No verified separate male/female ADG-to-market rate.',
  ),
  BreedGrowthProfile(
    breed: 'Large White',
    targetWeightKg: 90,
    expectedDaysToTargetMin: 150,
    expectedDaysToTargetMax: 170,
    adgPublishedMinKgPerDay: .650,
    adgPublishedMaxKgPerDay: .800,
    adgRealisticMinKgPerDay: .350,
    adgRealisticMaxKgPerDay: .500,
    matureWeightMinKg: 150,
    matureWeightMaxKg: 200, // boar/sow ranges differ; not per-sex split
    sourceName: 'BaboyPH Philippine conditions + Large White verified sources',
    sourceUrl: 'https://baboyph.com/pigs/breeds/large-white',
    notes:
        'Days-to-100 from 8–10 kg weaner is separate. Per-hog target wins. '
        'Gilt breeding-ready data are not market-ready slaughter data.',
  ),
  BreedGrowthProfile(
    breed: 'Duroc',
    targetWeightKg: 95,
    expectedDaysToTargetMin: 150,
    expectedDaysToTargetMax: 165,
    adgPublishedMinKgPerDay: .720,
    adgPublishedMaxKgPerDay: .900,
    adgRealisticMinKgPerDay: .400,
    adgRealisticMaxKgPerDay: .550,
    matureWeightMinKg: 130,
    matureWeightMaxKg: 180, // boar/sow ranges differ; not per-sex split
    sourceName: 'BaboyPH Duroc + verified Duroc-boar/barrow/gilt references',
    sourceUrl: 'https://baboyph.com/pigs/breeds/duroc',
    notes:
        'Days-to-100 separate from days-to-90. Boar / castrated barrow / gilt '
        'study has qualitative rates only; app has male/female, not reproductiveStatus. '
        'Source conflicts are retained; per-hog measurement wins.',
    verified: 'partially_verified',
  ),
  BreedGrowthProfile(
    breed: 'Pietrain',
    targetWeightKg: 95,
    expectedDaysToTargetMin: 160,
    expectedDaysToTargetMax: 180,
    adgPublishedMinKgPerDay: .552,
    adgPublishedMaxKgPerDay: .901,
    matureWeightMinKg: 280,
    matureWeightMaxKg: 300, // boar/sow approx; not per-sex split
    sourceName:
        'BaboyPH Pietrain + DA/PH + PIC + verified studies; conflicts retained',
    sourceUrl: 'https://baboyph.com/pigs/breeds/pietrain',
    notes:
        'No single verified Philippine rate. Published company/controlled '
        'numbers are not realistic backyard data. NN status + matching cross + '
        'sire line + conditions required. Pietrain NN × (Landrace×Large White) '
        'sex study is not pure Pietrain.',
    verified: 'source_conflict',
  ),
  BreedGrowthProfile(
    breed: 'Hampshire',
    targetWeightKg: 95,
    expectedDaysToTargetMin: 150,
    expectedDaysToTargetMax: 170,
    adgPublishedMinKgPerDay: .700,
    adgPublishedMaxKgPerDay: .850,
    matureWeightMinKg: 130,
    matureWeightMaxKg: 170, // boar/sow ranges differ; not per-sex split
    sourceName: 'BaboyPH Hampshire verified source',
    sourceUrl: 'https://baboyph.com/pigs/breeds/hampshire',
    notes:
        'No separate verified realistic-backyard ADG or male/female market '
        'rate. RN- meat-quality status + protein + market + conditions matter.',
    verified: 'partially_verified',
  ),
  BreedGrowthProfile(
    breed: 'Native/Crossbred',
    targetDefinition: 'native-market',
    targetWeightKg: 80,
    expectedDaysToTargetMin: 240,
    expectedDaysToTargetMax: 365,
    adgPublishedMinKgPerDay: .150,
    adgPublishedMaxKgPerDay: .250,
    adgRealisticMinKgPerDay: .080,
    adgRealisticMaxKgPerDay: .150,
    sourceName: 'BaboyPH Native + verified Native-Pig sources',
    sourceUrl: 'https://baboyph.com/pigs/breeds/native',
    notes:
        'PROFILE SOURCE FOUND but NOT auto-applied to Native/Crossbred unless '
        'pure Native vs. cross + matching target + conditions are confirmed. '
        'Verified separate Philippine Native male/female table to 8 months '
        '(not market-ready) + Native×Duroc/F1 profiles must not be conflated.',
    verified: 'partially_verified',
  ),
];
