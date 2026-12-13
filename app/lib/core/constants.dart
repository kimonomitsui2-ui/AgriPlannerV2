import 'package:flutter/material.dart';
import 'package:pocketbase/pocketbase.dart';

import 'format.dart';

const Color kSeedColor = Color(0xFF2E7D32);

const String kAppName = 'Agri Planner';

/// Public APK download page shown from Settings → Update.
const String kUpdateUrl =
    'https://github.com/kimonomitsui2-ui/AgriPlannerV2/releases/latest';

const List<String> kPigStatuses = ['active', 'sick', 'sold', 'died'];
const List<String> kPigTypes = ['fattening', 'breeder', 'piglet'];
const List<String> kPigSexes = ['male', 'female'];
const List<String> kPigBreeds = [
  'Landrace',
  'Large White',
  'Duroc',
  'Pietrain',
  'Hampshire',
  'Native/Crossbred',
  'Other',
];

const List<String> kFeedUnits = ['kg', 'sack', 'bag'];
const List<String> kMovementTypes = ['in', 'out'];

const List<String> kExpenseCategories = [
  'feed',
  'veterinary',
  'labor',
  'utilities',
  'transport',
  'housing',
  'breeding',
  'other',
];

const List<String> kBreedingEventTypes = [
  'mating',
  'farrowing',
  'weaning',
  'heat',
];
const List<String> kBreedingOutcomes = [
  'planned',
  'successful',
  'failed',
  'completed',
];

const List<String> kHealthEventTypes = [
  'vaccination',
  'illness',
  'injury',
  'treatment',
  'surgery',
  'other',
];
const List<String> kHealthOutcomes = ['ongoing', 'recovered', 'died'];

/// Medication catalog — mirrors the existing health catalog pattern
/// (kHealthEventTypes / kHealthOutcomes) so the farmer picks from a fixed list
/// instead of free-text. Dosage is mg per kg of body weight; cost is per
/// treatment in pesos.
class Medication {
  final String name;
  final String indication; // e.g. 'respiratory', 'deworming', 'vitamins'
  final double dosageMgPerKg;
  final double costPerTreatment;

  /// Price provenance. Built-in entries are planning templates until a verified
  /// shared price replaces them; hardcoded numeric fallbacks are never shown
  /// as verified internet prices.
  final bool priceVerified;
  final String priceSource;
  final String priceSourceUrl;
  final DateTime? priceObservedAt;
  final bool isManual;
  final String productMatchKey;
  final bool prescriptionRequired;
  final String withdrawalPeriod;

  /// Internet-listed package + price tiers. These are separate from verified
  /// per-pig per-treatment `costPerTreatment`; package price alone never opens
  /// `hasMedicationPrice`. `Sold out` does not erase listed price but isn't
  /// claimed currently purchasable; conflicting source fields stay conflicts.
  final double? packagePrice;
  final double? regularPrice;
  final double? salePrice;
  final double? srp;
  final bool packagePriceVerified;
  final bool soldOut;
  final bool sourceConflict;
  final String priceType;
  final String availability;
  final String packageSize;
  final String matching;
  final bool matchingPrintedLabel;
  final bool productMatch;

  /// Verified matching printed-label derivation inputs. Used only when every
  /// input + matching product + package + source are verified; no schedule or
  /// prescription is inferred from printed concentration + dose.
  final double? packageVolumeMl;
  final double? doseMlPerKg;
  final double? concentrationMgPerMl;
  final String costPerTreatmentFormula;

  /// Optional verified schedule. Defaults preserve the original one-time
  /// per-pig medication projection. `frequencyPerMonth` is required for
  /// recurring `weekly`, `monthly`, or `prescribed_frequency` schedules;
  /// no frequency is inferred.
  final String schedule; // one_time_to_target|monthly|weekly|prescribed_frequency|actual_log|unknown
  final double? frequencyPerMonth;

  const Medication({
    required this.name,
    required this.indication,
    required this.dosageMgPerKg,
    required this.costPerTreatment,
    this.priceVerified = true,
    this.priceSource = '',
    this.priceSourceUrl = '',
    this.priceObservedAt,
    this.isManual = false,
    this.productMatchKey = '',
    this.prescriptionRequired = true,
    this.withdrawalPeriod = '',
    this.packagePrice,
    this.regularPrice,
    this.salePrice,
    this.srp,
    this.packagePriceVerified = false,
    this.soldOut = false,
    this.sourceConflict = false,
    this.priceType = 'unknown',
    this.availability = 'unknown',
    this.packageSize = '',
    this.matching = '',
    this.matchingPrintedLabel = false,
    this.productMatch = false,
    this.packageVolumeMl,
    this.doseMlPerKg,
    this.concentrationMgPerMl,
    this.costPerTreatmentFormula = '',
    this.schedule = 'one_time_to_target',
    this.frequencyPerMonth,
  });

  bool get hasPackagePrice =>
      packagePriceVerified &&
      packagePrice != null &&
      packagePrice!.isFinite &&
      packagePrice! >= 0;

  bool get hasRegularPrice =>
      packagePriceVerified &&
      regularPrice != null &&
      regularPrice!.isFinite &&
      regularPrice! >= 0;

  bool get hasSalePrice =>
      packagePriceVerified &&
      salePrice != null &&
      salePrice!.isFinite &&
      salePrice! >= 0;

  bool get hasSrpPrice =>
      packagePriceVerified && srp != null && srp!.isFinite && srp! >= 0;

  bool get hasCostPerTreatment => priceVerified && costPerTreatment >= 0;
  bool get hasSchedule => schedule.isNotEmpty && schedule != 'unknown';

  Medication copyWith({
    bool? priceVerified,
    double? costPerTreatment,
    String? priceSource,
    String? priceSourceUrl,
    DateTime? priceObservedAt,
  }) => Medication(
    name: name,
    indication: indication,
    dosageMgPerKg: dosageMgPerKg,
    costPerTreatment: costPerTreatment ?? this.costPerTreatment,
    priceVerified: priceVerified ?? this.priceVerified,
    priceSource: priceSource ?? this.priceSource,
    priceSourceUrl: priceSourceUrl ?? this.priceSourceUrl,
    priceObservedAt: priceObservedAt ?? this.priceObservedAt,
    isManual: isManual,
    productMatchKey: productMatchKey,
    prescriptionRequired: prescriptionRequired,
    withdrawalPeriod: withdrawalPeriod,
    packagePrice: packagePrice,
    regularPrice: regularPrice,
    salePrice: salePrice,
    srp: srp,
    packagePriceVerified: packagePriceVerified,
    soldOut: soldOut,
    sourceConflict: sourceConflict,
    priceType: priceType,
    availability: availability,
    packageSize: packageSize,
    matching: matching,
    matchingPrintedLabel: matchingPrintedLabel,
    productMatch: productMatch,
    packageVolumeMl: packageVolumeMl,
    doseMlPerKg: doseMlPerKg,
    concentrationMgPerMl: concentrationMgPerMl,
    costPerTreatmentFormula: costPerTreatmentFormula,
    schedule: schedule,
    frequencyPerMonth: frequencyPerMonth,
  );

  /// Total dose (mg) for a pig of [weightKg].
  double doseMg(double weightKg) => dosageMgPerKg * weightKg;

  factory Medication.fromRecord(RecordModel r) => Medication(
    name: r.getStringValue('name'),
    indication: r.getStringValue('indication').isEmpty
        ? 'general'
        : r.getStringValue('indication'),
    dosageMgPerKg: _recNum(r, 'dosageMgPerKg') ?? 0,
    costPerTreatment: _recNum(r, 'costPerTreatment') ?? 0,
    priceVerified: r.data['priceVerified'] == true,
    priceSource: r.getStringValue('priceSource'),
    priceSourceUrl: r.getStringValue('priceSourceUrl'),
    priceObservedAt: parsePbDate(r.getStringValue('priceObservedAt')),
    isManual: r.data['isManual'] == true,
    productMatchKey: r.getStringValue('productMatchKey'),
    prescriptionRequired: r.data['prescriptionRequired'] != false,
    withdrawalPeriod: r.getStringValue('withdrawalPeriod'),
    packagePrice: _recNum(r, 'packagePrice'),
    regularPrice: _recNum(r, 'regularPrice'),
    salePrice: _recNum(r, 'salePrice'),
    srp: _recNum(r, 'srp'),
    packagePriceVerified: r.data['packagePriceVerified'] == true,
    soldOut: r.data['soldOut'] == true,
    sourceConflict: r.data['sourceConflict'] == true,
    priceType: r.getStringValue('priceType').isEmpty
        ? 'unknown'
        : r.getStringValue('priceType'),
    availability: r.getStringValue('availability').isEmpty
        ? 'unknown'
        : r.getStringValue('availability'),
    packageSize: r.getStringValue('packageSize'),
    matching: r.getStringValue('matching'),
    matchingPrintedLabel: r.data['matchingPrintedLabel'] == true,
    productMatch: r.data['productMatch'] == true,
    packageVolumeMl: _recNum(r, 'packageVolumeMl'),
    doseMlPerKg: _recNum(r, 'doseMlPerKg'),
    concentrationMgPerMl: _recNum(r, 'concentrationMgPerMl'),
    costPerTreatmentFormula: r.getStringValue('costPerTreatmentFormula'),
    schedule: r.getStringValue('schedule').isEmpty
        ? 'unknown'
        : r.getStringValue('schedule'),
    frequencyPerMonth: _recNum(r, 'frequencyPerMonth'),
  );

  static double? _recNum(RecordModel r, String key) {
    final v = r.data[key];
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }
}

final List<Medication> kMedications = [
  Medication(
    name: 'Oxytetracycline LA',
    indication: 'respiratory',
    dosageMgPerKg: 20,
    costPerTreatment: 45,
    priceVerified: false,
    productMatchKey: 'oxytetracycline-la',
    schedule: 'unknown',
    packagePrice: 347,
    regularPrice: 500,
    salePrice: 347,
    packagePriceVerified: true,
    soldOut: true,
    sourceConflict: true,
    priceType: 'sale',
    availability: 'Sold out; source also shows in stock + Add to cart',
    packageSize: '100mL',
    priceSource: 'Viddavet Trading — Vidoxyl LA 100mL',
    priceSourceUrl: 'https://viddavet.com.ph/products/vidoxyl-la-100ml',
    priceObservedAt: DateTime.utc(2026, 12, 8),
    matching: 'Vidoxyl LA 100mL; Oxytetracycline20%; 200mg/mL; matching; 1mL/10kg; matching printed check',
    matchingPrintedLabel: true,
    productMatch: true,
    packageVolumeMl: 100,
    doseMlPerKg: .1,
    concentrationMgPerMl: 200,
    costPerTreatmentFormula:
        'packagePrice * currentPigWeightKg * doseMlPerKg / packageVolumeMl',
  ),
  Medication(
    name: 'Ivermectin',
    indication: 'deworming',
    // Verified 1% injectable label: 300 mcg/kg = 0.3 mg/kg.
    dosageMgPerKg: 0.3,
    costPerTreatment: 35,
    priceVerified: false,
    productMatchKey: 'ivermectin-1-percent',
    schedule: 'unknown',
    packagePrice: 397,
    regularPrice: 500,
    salePrice: 397,
    packagePriceVerified: true,
    soldOut: true,
    sourceConflict: true,
    priceType: 'sale',
    availability: 'Sold out; source also shows in stock + Add to cart',
    packageSize: '100mL',
    priceSource: 'Viddavet Trading — Ivercare 100mL',
    priceSourceUrl: 'https://viddavet.com.ph/products/ivercare-100ml',
    priceObservedAt: DateTime.utc(2026, 12, 8),
    matching: 'Ivercare 100mL; Ivermectin1%; 10mg/mL; SC; 1mL/33kg; matching; matching printed check',
    matchingPrintedLabel: true,
    productMatch: true,
    packageVolumeMl: 100,
    doseMlPerKg: 1 / 33,
    concentrationMgPerMl: 10,
    costPerTreatmentFormula:
        'packagePrice * currentPigWeightKg * doseMlPerKg / packageVolumeMl',
    withdrawalPeriod: 'Source-listed meat 35d / milk 28d; verify matching printed + hog withdrawal',
  ),
  Medication(
    name: 'Multivitamin B-complex',
    indication: 'vitamins',
    dosageMgPerKg: 10,
    costPerTreatment: 25,
    priceVerified: false,
    productMatchKey: 'multivitamin-b-complex',
    schedule: 'unknown',
    packagePrice: 327,
    regularPrice: 600,
    salePrice: 327,
    packagePriceVerified: true,
    soldOut: true,
    sourceConflict: true,
    priceType: 'sale',
    availability: 'Sold out; source also shows in stock + Add to cart',
    packageSize: '100mL',
    priceSource: 'Viddavet Trading — Vitamin B-Complex with Liver Extract',
    priceSourceUrl:
        'https://viddavet.com.ph/products/vitamin-b-complex-injection-germany',
    priceObservedAt: DateTime.utc(2026, 12, 8),
    matching: 'Vitamin B-Complex with Liver Extract; matching; printed check; B-complex vitamins',
    matchingPrintedLabel: true,
    productMatch: true,
  ),
];

/// Default feed consumption per pig per day (kg) when no measured data exists.
const double kDefaultFeedKgPerPigPerDay = 2.2;

/// Fixed per-pig overhead added to the forecast budget (medication admin,
/// labour share, etc.) in pesos.
const double kPerPigOverhead = 15.0;

/// Account roles. `user` is a hog farmer with its own farm; `admin` is a
/// console-only account that manages other admins and has no farm.
const List<String> kUserRoles = ['user', 'admin'];
const String kRoleUser = 'user';
const String kRoleAdmin = 'admin';

const int kGestationDays = 114;
const int kWeaningDays = 21;
const double kDefaultDailyGainKg = 0.65;
const double kDefaultMarketWeightKg = 100.0;

String titleCase(String value) {
  if (value.isEmpty) return value;
  return value
      .split(' ')
      .map((w) {
        if (w.isEmpty) return w;
        return w[0].toUpperCase() + w.substring(1);
      })
      .join(' ');
}
