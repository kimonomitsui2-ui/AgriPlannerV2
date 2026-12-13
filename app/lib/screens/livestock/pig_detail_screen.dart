import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/breed_growth.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/medication_internet_prices.dart';
import '../../models/feed_type.dart';
import '../../models/growth_record.dart';
import '../../models/health_event.dart';
import '../../models/market_price.dart';
import '../../models/pig.dart';
import '../../services/api.dart';
import '../../services/forecast.dart';
import '../../widgets/common.dart';
import 'health_form_screen.dart';
import 'pig_form_screen.dart';

class PigDetailScreen extends StatefulWidget {
  final Pig pig;
  const PigDetailScreen({super.key, required this.pig});

  @override
  State<PigDetailScreen> createState() => _PigDetailScreenState();
}

class _PigDetailScreenState extends State<PigDetailScreen> {
  late Future<List<GrowthRecord>> _growthFuture;
  late Future<List<HealthEvent>> _healthFuture;

  /// Null until growth records load, and stays null when the hog has never
  /// been weighed. A forecast built from no measurements is worse than no
  /// forecast, so the card is hidden rather than showing a fabricated one.
  MarketForecast? _forecast;

  /// Per-pig feed plan: feed needed, medication, and budget to reach target.
  /// Computed once both the forecast and the feed catalog are loaded.
  PigFeedPlan? _plan;

  List<FeedType>? _feeds;
  List<Medication> _medications = [
    ...kMedications,
    ...kInternetPricedMedications,
  ];
  List<HealthEvent> _healthEvents = [];
  bool _healthLoadFailed = false;
  bool _addingHealth = false;
  int _healthVersion = 0;
  bool _growthLoading = true;
  bool _growthLoadFailed = false;
  int _growthVersion = 0;
  String? _planError;

  /// Why this medication was chosen + what verification remains.
  String _recommendationSource = 'routine';
  String _recommendationReason =
      'Routine recommendation; verify with a Pig Technician.';
  String _recommendationCondition = 'routine';
  HealthEvent? _healthTrigger;

  /// Whether loading the farm's feed catalogue failed. Feed planning can still
  /// show what is known, but must not silently treat the failure as "no feeds".
  bool _feedsLoadFailed = false;
  MarketPrice? _latestMarketPrice;

  @override
  void initState() {
    super.initState();
    _growthFuture = _loadGrowth();
    _healthFuture = _loadHealth();
    _loadFeeds();
    _loadMedications();
    Api.instance
        .listPrices(limit: 30)
        .then((prices) {
          if (!mounted || prices.isEmpty) return;
          final sorted = [...prices]..sort((a, b) => a.date.compareTo(b.date));
          setState(() => _latestMarketPrice = sorted.last);
        })
        .catchError((_) {});
  }

  /// Loads this farm's feed-cost catalogue. An empty or failed catalogue must
  /// not hide the rest of the hog plan; priced budget fields simply remain
  /// unknown. `_computePlan()` runs again once the load settles.
  Future<void> _loadFeeds() async {
    try {
      final feeds = await Api.instance.listFeeds();
      if (mounted) {
        setState(() {
          _feeds = feeds;
          _feedsLoadFailed = false;
        });
      } else {
        _feeds = feeds;
        _feedsLoadFailed = false;
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _feeds = <FeedType>[];
          _feedsLoadFailed = true;
        });
      } else {
        _feeds = <FeedType>[];
        _feedsLoadFailed = true;
      }
    }
    _computePlan();
  }

  Future<void> _loadMedications() async {
    try {
      final shared = await Api.instance.listMedications();
      if (shared.isEmpty) {
        _computePlan(); // no shared changes; retain routine + verified matching
        return;
      }

      // Shared verified internet records replace matching hardcoded templates;
      // unrelated built-in templates remain available but are not priced.
      final merged = <String, Medication>{
        for (final m in kMedications) m.name.toLowerCase(): m,
        for (final m in kInternetPricedMedications) m.name.toLowerCase(): m,
      };
      for (final m in shared) {
        final key = m.productMatchKey.isNotEmpty
            ? m.productMatchKey.toLowerCase()
            : m.name.toLowerCase();
        final existingKey = m.name.toLowerCase();
        final replacement = Medication(
          name: m.name,
          indication: m.indication.isEmpty ? 'general' : m.indication,
          dosageMgPerKg: m.dosageMgPerKg > 0
              ? m.dosageMgPerKg
              : kMedications
                    .where((x) => x.name.toLowerCase() == existingKey)
                    .map((x) => x.dosageMgPerKg)
                    .followedBy(const [0.0])
                    .first,
          costPerTreatment: m.costPerTreatment,
          priceVerified: m.priceVerified && m.costPerTreatment >= 0,
          priceSource: m.priceSource,
          priceSourceUrl: m.priceSourceUrl,
          priceObservedAt: m.priceObservedAt,
          isManual: m.isManual,
          productMatchKey: key,
          prescriptionRequired: m.prescriptionRequired,
          withdrawalPeriod: m.withdrawalPeriod,
          packagePrice: m.packagePrice,
          regularPrice: m.regularPrice,
          salePrice: m.salePrice,
          srp: m.srp,
          packagePriceVerified: m.packagePriceVerified,
          soldOut: m.soldOut,
          sourceConflict: m.sourceConflict,
          priceType: m.priceType.isEmpty ? 'unknown' : m.priceType,
          availability: m.availability.isEmpty ? 'unknown' : m.availability,
          packageSize: m.packageSize,
          matching: m.matching,
          matchingPrintedLabel: m.matchingPrintedLabel,
          productMatch: m.productMatch,
          packageVolumeMl: m.packageVolumeMl,
          doseMlPerKg: m.doseMlPerKg,
          concentrationMgPerMl: m.concentrationMgPerMl,
          costPerTreatmentFormula: m.costPerTreatmentFormula,
          schedule: m.schedule.isEmpty ? 'unknown' : m.schedule,
          frequencyPerMonth: m.frequencyPerMonth,
        );
        merged[existingKey] = replacement;
      }
      if (!mounted) return;
      setState(() => _medications = merged.values.toList());
      _computePlan();
    } catch (_) {
      // Built-in unpriced templates remain; no invented medication price.
    }
  }

  bool _isActiveHealthEvent(HealthEvent h) {
    final outcome = h.outcome.trim().toLowerCase();
    return outcome.isEmpty || outcome == 'ongoing';
  }

  bool _isConditionalEvent(HealthEvent h) {
    const conditionalTypes = {
      'injury',
      'illness',
      'treatment',
      'vaccination',
      'surgery',
      'other',
    };
    return conditionalTypes.contains(h.eventType.trim().toLowerCase());
  }

  String _normMedication(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll('_', ' ')
      .replaceAll('-', ' ')
      .replaceAll(RegExp(r'\s+'), ' ');

  bool _medicationNameMatches(String rawValue, Medication m) {
    final raw = _normMedication(rawValue);
    final name = _normMedication(m.name);
    final matchKey = _normMedication(m.productMatchKey);
    if (raw.isEmpty) return false;
    if (raw == name || raw == matchKey) return true;

    final aliases = <String, List<String>>{
      'oxytetracycline la': [
        'oxytetracycline',
        'oxytetracycline la',
        'oxytetracycline l a',
        'terramycin',
        'vidoxyl',
        'sustalin',
        'oxyprime',
      ],
      'ivermectin': ['ivercare', 'ivermectin', 'ivermec'],
      'multivitamin b complex': [
        'multivitamin',
        'multivitamin b complex',
        'vitamin b complex',
        'vitamin b complex with liver extract',
        'b complex',
        'bexan sp',
        'porcibex',
      ],
    };
    for (final entry in aliases.entries) {
      if (name != entry.key && matchKey != entry.key) continue;
      for (final alias in entry.value) {
        if (raw == _normMedication(alias)) return true;
      }
    }
    return raw.contains(name) || (name.isNotEmpty && name.contains(raw));
  }

  Medication? _matchMedication(List<Medication> pool, String raw) {
    for (final m in pool) {
      if (_medicationNameMatches(raw, m)) return m;
    }
    return null;
  }

  Medication _withDerivedPerPigCost(
    Medication medication,
    double currentWeight,
  ) {
    if (medication.hasCostPerTreatment) return medication;
    if (!currentWeight.isFinite || currentWeight <= 0) return medication;

    final packagePrice = medication.packagePrice;
    final packageVolumeMl = medication.packageVolumeMl;
    final doseMlPerKg = medication.doseMlPerKg;
    final concentrationMgPerMl = medication.concentrationMgPerMl;
    final verified =
        medication.packagePriceVerified &&
        packagePrice != null &&
        packagePrice.isFinite &&
        packagePrice >= 0 &&
        packageVolumeMl != null &&
        packageVolumeMl.isFinite &&
        packageVolumeMl > 0 &&
        doseMlPerKg != null &&
        doseMlPerKg.isFinite &&
        doseMlPerKg > 0 &&
        concentrationMgPerMl != null &&
        concentrationMgPerMl.isFinite &&
        concentrationMgPerMl > 0 &&
        medication.productMatch &&
        medication.matchingPrintedLabel &&
        medication.matching.trim().isNotEmpty &&
        medication.costPerTreatmentFormula.trim().isNotEmpty &&
        medication.priceSource.trim().isNotEmpty &&
        medication.priceSourceUrl.trim().isNotEmpty &&
        medication.priceObservedAt != null;
    if (!verified) return medication;

    final requiredMl = currentWeight * doseMlPerKg;
    final derivedCost = packagePrice * requiredMl / packageVolumeMl;
    if (!derivedCost.isFinite || derivedCost < 0) return medication;
    return medication.copyWith(
      priceVerified: true,
      costPerTreatment: derivedCost,
    );
  }

  Medication _routineMedication(List<Medication> pool, String pigType) {
    final wantedIndication = pigType == 'fattening' ? 'deworming' : 'vitamins';
    final matching = pool
        .where((m) => m.indication == wantedIndication)
        .toList();
    double verifiedCost(Medication m) =>
        _withDerivedPerPigCost(m, 1).costPerTreatment;
    final verifiedMatching =
        matching
            .where((m) => _withDerivedPerPigCost(m, 1).hasCostPerTreatment)
            .toList()
          ..sort((a, b) => verifiedCost(a).compareTo(verifiedCost(b)));
    return verifiedMatching.isNotEmpty
        ? verifiedMatching.first
        : matching.isNotEmpty
        ? matching.first
        : pool.first;
  }

  /// Builds the per-pig feed plan once both the growth forecast and the feed
  /// catalog check are available. Called from growth, feed, medication, health,
  /// condition, and recommendation changes. Accounts with no feed types still
  /// see feed + medication planning; unknown costs/schedules aren't rendered
  /// as confident zeros.
  void _computePlan() {
    if (_forecast == null || _feeds == null) {
      _planError = null;
      return;
    }
    _planError = null;
    try {
      _computePlanInner();
    } catch (e, st) {
      _planError = 'Plan calculation failed. Retry.';
      if (mounted) setState(() {});
      // Keep diagnostics visible to Flutter/log consumers without rendering
      // untrusted source data or inventing fallback values.
      debugPrint('Hog plan calculation failed: $e');
      debugPrintStack(stackTrace: st);
    }
  }

  String _recommendedFeedValue(PigFeedPlan plan) {
    if (!plan.hasFeedPrice) return '${plan.feedName} (no price set)';
    final picked = pickBestCheapFeeds(_feeds ?? const <FeedType>[], limit: 3);
    final base = '${plan.feedName} (${peso(plan.feedCostPerKg)}/kg, cheapest)';
    final alternatives = picked
        .skip(1)
        .take(2)
        .map((f) => '${f.name} (${peso(f.costPerKg)}/kg)')
        .toList();
    if (alternatives.isEmpty) return base;
    return '$base; other verified cheap: ${alternatives.join('; ')}';
  }

  void _retryPlan() {
    if (!mounted) return;
    setState(() {
      _planError = null;
      _growthLoadFailed = false;
      _feedsLoadFailed = false;
      _growthFuture = _loadGrowth();
    });
    _loadFeeds();
    _loadMedications();
    _computePlan();
  }

  void _computePlanInner() {
    if (_forecast == null || _feeds == null) return;
    final f = _forecast!;
    final p = widget.pig;

    FeedType feed;
    if (_feeds!.isEmpty) {
      // No catalogue entry exists. Do not invent a price or a recommendation;
      // `hasFeedPrice` will remain false while feed requirements are computed.
      feed = FeedType(id: '', name: 'No feed type', unit: 'kg');
    } else {
      // Pick the cheapest priced feed (best value) for the plan. If catalogue
      // entries exist but none have a recorded price, retain a real catalogue
      // name but leave its budget unknown.
      feed = pickBestCheapFeed(_feeds!) ?? _feeds!.first;
    }

    // Conditional recommendation. Actual recorded matching/custom medication
    // on an active health event wins. An active injury/illness/treatment/
    // vaccination/surgery/other event without logged medication does NOT fall
    // back to a routine prescription; Pig Technician assessment is pending.
    final activeEvents = _healthEvents.where(_isActiveHealthEvent).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    HealthEvent? activeCondition;
    for (final h in activeEvents) {
      if (_isConditionalEvent(h)) {
        activeCondition = h;
        break;
      }
    }

    HealthEvent? actualEvent;
    if (activeCondition != null &&
        activeCondition.medication.trim().isNotEmpty) {
      actualEvent = activeCondition;
    } else {
      for (final h in activeEvents) {
        if (h.medication.trim().isNotEmpty) {
          actualEvent = h;
          break;
        }
      }
    }

    final pool = _medications.isEmpty ? kMedications : _medications;
    final routine = _routineMedication(pool, p.pigType);
    Medication med;
    String recommendationCondition;
    String recommendationSource;
    String recommendationReason;
    HealthEvent? trigger;

    final normalizedPigStatus = p.status.trim().toLowerCase();
    final pigActive =
        normalizedPigStatus == 'active' || normalizedPigStatus == 'sick';
    final allConditionalEvents =
        _healthEvents.where(_isConditionalEvent).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final latestConditional = allConditionalEvents.isEmpty
        ? null
        : allConditionalEvents.first;
    final conditionalDied =
        activeCondition == null &&
        latestConditional?.outcome.trim().toLowerCase() == 'died';

    if (!pigActive || conditionalDied) {
      trigger = latestConditional;
      recommendationCondition = pigActive ? 'died' : 'inactive';
      recommendationSource = 'not_applicable';
      med = Medication(
        name: 'No recommendation; not applicable',
        indication: 'not_applicable',
        dosageMgPerKg: 0,
        costPerTreatment: 0,
        priceVerified: false,
        schedule: 'unknown',
        prescriptionRequired: false,
      );
      recommendationReason = !pigActive
          ? 'Hog inactive (${p.status.isEmpty ? 'unknown' : p.status}); conditional + routine medication disabled.'
          : 'Conditional health event died; conditional recommendation disabled. No diagnosis or replacement medication inferred.';
    } else if (actualEvent != null) {
      trigger = actualEvent;
      recommendationCondition = activeCondition == actualEvent
          ? 'actual_logged_condition'
          : 'actual_logged';
      recommendationSource = 'health_log_actual';
      final template = _matchMedication(pool, actualEvent.medication);
      final recordedCostKnown =
          actualEvent.costKnown &&
          actualEvent.cost.isFinite &&
          actualEvent.cost >= 0;
      final recordedPerPigCost =
          recordedCostKnown && actualEvent.costScope == 'per_pig_treatment';
      med = Medication(
        name: actualEvent.medication.trim(),
        indication: template?.indication ?? 'prescribed',
        dosageMgPerKg: template?.dosageMgPerKg ?? 0,
        costPerTreatment: recordedPerPigCost ? actualEvent.cost : 0,
        priceVerified: recordedPerPigCost,
        priceSource: recordedPerPigCost
            ? 'Health log recorded'
            : (template?.priceSource.isNotEmpty == true
                  ? template!.priceSource
                  : actualEvent.costKnown
                  ? 'Health log recorded; per-pig per-treatment not inferred'
                  : 'Internet + actual verification separate; no per-pig cost recorded'),
        priceSourceUrl: recordedPerPigCost
            ? ''
            : (template?.priceSourceUrl ?? ''),
        priceObservedAt: recordedPerPigCost
            ? actualEvent.date
            : (template?.priceObservedAt ?? actualEvent.date),
        isManual: true,
        productMatchKey:
            template?.productMatchKey ?? 'health-log-${actualEvent.id}',
        prescriptionRequired: template?.prescriptionRequired ?? true,
        withdrawalPeriod: template?.withdrawalPeriod ?? '',
        matching:
            template?.matching ??
            'Recorded name ${actualEvent.medication.trim()}; matching + printed check pending; matching not inferred from event type/symptom/notes.',
        matchingPrintedLabel: template?.matchingPrintedLabel ?? false,
        productMatch: template?.productMatch ?? false,
        packagePrice: template?.packagePrice,
        regularPrice: template?.regularPrice,
        salePrice: template?.salePrice,
        srp: template?.srp,
        packagePriceVerified: template?.packagePriceVerified ?? false,
        soldOut: template?.soldOut ?? false,
        sourceConflict: template?.sourceConflict ?? false,
        priceType: template?.priceType ?? 'unknown',
        availability: template?.availability ?? 'unknown',
        packageSize: template?.packageSize ?? '',
        packageVolumeMl: template?.packageVolumeMl,
        doseMlPerKg: template?.doseMlPerKg,
        concentrationMgPerMl: template?.concentrationMgPerMl,
        costPerTreatmentFormula: template?.costPerTreatmentFormula ?? '',
        schedule: actualEvent.schedule.isEmpty
            ? 'unknown'
            : actualEvent.schedule,
        frequencyPerMonth: actualEvent.frequencyPerMonth,
      );
      recommendationReason =
          'Recorded on ${titleCase(actualEvent.eventType)}'
          '${actualEvent.symptom.trim().isEmpty ? '' : ': ${actualEvent.symptom.trim()}'}; '
          'replaces routine recommendation for projection. Confirm matching medication + printed label, '
          'per-pig per-treatment + actual + schedule + matching printed + prescription + contraindications + withdrawal; '
          'internet listed + package + per-package + per-treatment + regular + sale + SRP source + observedAt separate.';
    } else if (activeCondition != null) {
      trigger = activeCondition;
      recommendationCondition = activeCondition.eventType;
      recommendationSource = 'conditional_pending_vet';
      med = Medication(
        name: 'Pig Technician assessment',
        indication: 'prescribed',
        dosageMgPerKg: 0,
        costPerTreatment: 0,
        priceVerified: false,
        schedule: 'unknown',
        prescriptionRequired: true,
      );
      recommendationReason =
          '${titleCase(activeCondition.eventType)} ongoing'
          '${activeCondition.symptom.trim().isEmpty ? '' : ': ${activeCondition.symptom.trim()}'}; '
          'no medication recorded. Routine recommendation withheld; verify injury/illness, '
          'prescribed medication + matching printed product + prescription + contraindications + withdrawal; '
          'internet listed + per-pig per-treatment + schedule + local + currently purchasable verification separate. No diagnosis inferred.';
    } else {
      med = routine;
      recommendationCondition = 'routine';
      recommendationSource = 'routine';
      recommendationReason =
          'No active conditional health event changes routine; '
          '${p.pigType == 'fattening' ? 'dewormer' : 'vitamins'} matching + '
          'internet verified listed + per-pig per-treatment + schedule checks required; '
          'Pig Technician verification separate.';
    }

    _recommendationCondition = recommendationCondition;
    _recommendationSource = recommendationSource;
    _recommendationReason = recommendationReason;
    _healthTrigger = trigger;

    // Last weight is a snapshot. If it is stale, estimate current weight from
    // measured ADG; match `Days left`, `Feed needed`, monthly feed + prorated
    // medication/overhead, all from TODAY rather than last weigh-in.
    var currentWeight = f.lastWeight.isFinite && f.lastWeight > 0
        ? f.lastWeight
        : 0.0;
    if (f.fromGrowth && f.lastWeighInDate != null) {
      final elapsedDays = math.max(
        0,
        calendarDaysBetween(f.lastWeighInDate!, DateTime.now()),
      );
      final targetUpper = f.targetWeight.isFinite && f.targetWeight > 0
          ? f.targetWeight
          : currentWeight;
      currentWeight = (f.lastWeight + f.adg * elapsedDays)
          .clamp(0.0, targetUpper)
          .toDouble();
    }

    final planMedication = _withDerivedPerPigCost(med, currentWeight);
    final plan = planPigFeed(
      currentWeight: currentWeight,
      targetWeight: f.targetWeight,
      adg: f.adg,
      dailyFeedKgPerPig: kDefaultFeedKgPerPigPerDay,
      feed: feed,
      medication: planMedication,
      overheadPerPig: kPerPigOverhead,
    );
    if (mounted) {
      setState(() {
        _plan = plan;
        _planError = null;
      });
    } else {
      _plan = plan;
      _planError = null;
    }
  }

  Future<List<HealthEvent>> _loadHealth() async {
    final requestVersion = ++_healthVersion;
    try {
      final events = await Api.instance.listHealth(pigId: widget.pig.id);
      if (requestVersion != _healthVersion) return events;
      _healthEvents = events;
      _healthLoadFailed = false;
      if (mounted) setState(() {});
      _computePlan();
      return events;
    } catch (_) {
      if (requestVersion != _healthVersion) rethrow;
      _healthEvents = [];
      _healthLoadFailed = true;
      if (mounted) setState(() {});
      _computePlan(); // no health records can be inferred after a load failure
      rethrow;
    }
  }

  Future<List<GrowthRecord>> _loadGrowth() async {
    final requestVersion = ++_growthVersion;
    _growthLoading = true;
    _growthLoadFailed = false;
    if (mounted) setState(() {});

    try {
      final g = await Api.instance.listGrowth(widget.pig.id);
      if (requestVersion != _growthVersion) return g;

      final rawTargetWeight = widget.pig.targetWeight;
      final targetWeight =
          rawTargetWeight != null &&
              rawTargetWeight.isFinite &&
              rawTargetWeight > 0
          ? rawTargetWeight
          : kDefaultMarketWeightKg;
      MarketForecast? forecast;
      if (g.isNotEmpty) {
        forecast = forecastMarketDate(
          targetWeight: targetWeight,
          growth: g,
          breed: widget.pig.breed,
          sex: widget.pig.sex,
          pigType: widget.pig.pigType,
        );
      } else {
        final initialWeight = widget.pig.initialWeight;
        final hasKnownInitialWeight =
            initialWeight != null &&
            initialWeight.isFinite &&
            initialWeight > 0;
        if (hasKnownInitialWeight) {
          // No measured ADG or projected market date is claimed. If the hog's
          // weight at acquisition is known, still offer an explicitly estimated
          // feed/budget plan using verified breed or explicitly generic ADG.
          final currentWeight = initialWeight;
          final remaining = targetWeight - currentWeight;
          final profile = findBreedGrowthProfile(
            breed: widget.pig.breed,
            sex: widget.pig.sex,
            pigType: widget.pig.pigType,
          );
          final profileAdg = profile?.fallbackAdgKgPerDay;
          final sourceConflict =
              profile?.verified == 'source_conflict' || profile == null;
          final nativeBlocked =
              widget.pig.breed.trim().toLowerCase() == 'native/crossbred' ||
              widget.pig.breed.trim().toLowerCase() == 'native';
          final adg = sourceConflict || nativeBlocked || profileAdg == null
              ? kDefaultDailyGainKg
              : profileAdg;
          final verifiedBreed =
              profile != null &&
              !sourceConflict &&
              !nativeBlocked &&
              profileAdg != null &&
              profileAdg > 0;
          forecast = MarketForecast(
            daysToTarget: remaining <= 0 ? 0 : (remaining / adg).ceil(),
            projectedDate: null,
            adg: adg,
            fromGrowth: false,
            lastWeight: currentWeight,
            targetWeight: targetWeight,
            adgSource: verifiedBreed ? 'breed' : 'estimated',
            projectionSourceName: verifiedBreed ? profile.sourceName : '',
            projectionSourceUrl: verifiedBreed ? profile.sourceUrl : '',
            projectionSex: widget.pig.sex,
            projectionBreed: widget.pig.breed,
            projectionCondition: 'backyard',
            breedProfile: verifiedBreed ? profile : null,
          );
        }
      }

      if (mounted) {
        setState(() => _forecast = forecast);
      } else {
        _forecast = forecast;
      }
      _computePlan();
      return g;
    } catch (_) {
      if (requestVersion == _growthVersion) {
        _growthLoadFailed = true;
        _planError = null;
        if (mounted) setState(() {});
        _computePlan(); // no unverified forecast can be inferred after failure
      }
      rethrow;
    } finally {
      if (requestVersion == _growthVersion) {
        _growthLoading = false;
        if (mounted) setState(() {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pig;
    return Scaffold(
      appBar: AppBar(
        title: Text(p.displayName),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: _editPig,
            tooltip: 'Edit hog',
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _confirmDelete,
            tooltip: 'Delete hog',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildInfoCard(p),
            if (_forecast != null) ...[
              _buildForecastCard(),
              const SizedBox(height: 12),
            ] else ...[
              _buildForecastUnavailableCard(p),
              const SizedBox(height: 12),
            ],
            _buildGrowthSection(),
            const SizedBox(height: 16),
            _buildHealthSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(Pig p) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            p.displayName,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          LabelValue('Type', titleCase(p.pigType)),
          LabelValue('Status', titleCase(p.status)),
          LabelValue('Sex', titleCase(p.sex)),
          if (p.breed.isNotEmpty) LabelValue('Breed', p.breed),
          if (p.pen.isNotEmpty) LabelValue('Pen', p.pen),
          if (p.initialWeight != null)
            LabelValue('Initial weight', kg(p.initialWeight!)),
          if (p.targetWeight != null)
            LabelValue('Target weight', kg(p.targetWeight!)),
          if (p.birthDate != null)
            LabelValue('Birth date', fmtDate(p.birthDate)),
          if (p.acquisitionDate != null)
            LabelValue('Acquired', fmtDate(p.acquisitionDate)),
          if (p.notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(),
            Text(p.notes, style: TextStyle(color: Colors.grey.shade700)),
          ],
        ],
      ),
    );
  }

  Widget _buildForecastUnavailableCard(Pig p) {
    final initialWeight = p.initialWeight;
    final hasKnownWeight =
        initialWeight != null && initialWeight.isFinite && initialWeight > 0;
    final invalidWeight =
        initialWeight != null &&
        (!initialWeight.isFinite || initialWeight <= 0);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Market forecast',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Feed plan to target',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          LabelValue('Target', kg(p.targetWeight ?? kDefaultMarketWeightKg)),
          const SizedBox(height: 8),
          if (_growthLoading)
            const PageLoader()
          else if (_growthLoadFailed) ...[
            const Text(
              'Could not load growth records. Check PocketBase + retry. '
              'No plan is invented from unavailable weight data.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _retryPlan,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry plan'),
              ),
            ),
          ] else if (invalidWeight) ...[
            const Text(
              'Recorded weight is invalid. Use Add weight below, or edit + enter a positive kilogram weight.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _retryPlan,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry plan'),
              ),
            ),
          ] else if (!hasKnownWeight)
            const Text(
              'No plan yet: add an initial hog weight when editing the hog, or '
              'use Add weight below. Measured growth requires weigh-ins on '
              'different dates. Shared priced feeds will be used automatically.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            )
          else ...[
            const Text(
              'Forecast has weight, but Feed plan hasn’t been built. Retry plan.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _retryPlan,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry plan'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildForecastCard() {
    final f = _forecast!;
    final plan = _plan;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Market forecast',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          LabelValue('Last weight', kg(f.lastWeight)),
          // Only a measured gain rate is shown; the fallback 0.65 kg/day is an
          // industry rule of thumb, not this animal's data.
          LabelValue(
            'ADG',
            f.fromGrowth ? '${numFmt(f.adg * 1000)} g/day' : 'not yet measured',
          ),
          LabelValue('Target', kg(f.targetWeight)),
          if (!f.fromGrowth)
            const LabelValue(
              'Plan status',
              'Estimated feed plan; default ADG until measured',
            ),
          if (f.fromGrowth) ...[
            Builder(
              builder: (context) {
                final daysLeft = f.daysLeftFrom(DateTime.now());
                return LabelValue(
                  daysLeft == 0 ? 'Ready' : 'Days left',
                  daysLeft == 0 ? 'At or above target' : '$daysLeft days',
                );
              },
            ),
            if (f.projectedDate != null)
              LabelValue('Projected market', fmtDate(f.projectedDate)),
          ],
          // Breed/source details are separate; nothing is silently promoted to
          // measured individual ADG.
          if (f.adgSource != 'measured')
            LabelValue(
              'Projection source',
              f.adgSource == 'estimated'
                  ? 'Generic estimated ADG (not verified breed data)'
                  : f.adgSource == 'breed_sex'
                  ? 'Verified breed + sex reference'
                  : 'Verified combined-breed reference',
            ),
          if (f.projectionSourceName.isNotEmpty)
            LabelValue('Source', f.projectionSourceName),
          if (f.projectionSex.isNotEmpty)
            LabelValue('Sex', titleCase(f.projectionSex)),
          if (f.projectionBreed.isNotEmpty)
            LabelValue('Breed', f.projectionBreed),
          if (f.breedProfile?.typicalDaysLabel.isNotEmpty == true &&
              f.breedProfile?.typicalDaysLabel != 'not verified')
            LabelValue(
              'Breed typical',
              '${f.breedProfile!.typicalDaysLabel}'
                  '${f.breedProfile!.targetWeightKg == null ? '' : ' · source target ${kg(f.breedProfile!.targetWeightKg!)}'}',
            ),
          if (f.breedProfile?.adgBasis == 'realistic')
            LabelValue('Growth basis', 'Verified realistic backyard range')
          else if (f.breedProfile?.adgBasis == 'published')
            LabelValue('Growth basis', 'Verified published range'),
          if (f.adgSource != 'measured')
            const LabelValue(
              'Conditions',
              'Estimate; actual individual growth + verified matching conditions override breed reference',
            ),
          if (plan != null) ...[
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 6),
            if (_planError != null) ...[
              LabelValue('Plan status', _planError!),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _retryPlan,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Retry plan'),
                ),
              ),
            ],
            const Text(
              'Feed plan to target',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            LabelValue(
              'Recommended feed',
              _feeds == null || _feeds!.isEmpty
                  ? (_feedsLoadFailed
                        ? 'Feed types could not load; verify feed cost'
                        : 'No feed type added; add a priced feed to calculate budget')
                  : _recommendedFeedValue(plan),
            ),
            LabelValue(
              'Feed needed',
              '${numFmt(plan.feedNeededKg)} kg (total)',
            ),
            LabelValue(
              'Monthly feed',
              '${numFmt(plan.monthlyFeedKg)} kg/month',
            ),
            if (_latestMarketPrice != null)
              LabelValue(
                'Market hog price (news)',
                '${peso(_latestMarketPrice!.pricePerKg)}/kg · ${fmtDate(_latestMarketPrice!.date)}',
              ),
            LabelValue(
              'Recommended medication',
              _recommendationSource == 'not_applicable'
                  ? 'No recommendation; not applicable'
                  : plan.medication.name,
            ),
            LabelValue(
              'Medication',
              _recommendationSource == 'not_applicable'
                  ? 'No conditional + routine medication while hog inactive / event died'
                  : '${plan.medication.name}'
                        '${plan.medication.dosageMgPerKg > 0 ? ' · ${plan.medication.dosageMgPerKg} mg/kg' : ' · dosage check with Pig Technician'}',
            ),
            LabelValue('Recommendation source', _recommendationSource),
            if (_healthLoadFailed)
              const LabelValue(
                'Health history',
                'Could not load; no injury/illness or recorded medication inferred',
              ),
            LabelValue('Recommendation reason', _recommendationReason),
            LabelValue('Condition', _recommendationCondition),
            if (_healthTrigger != null) ...[
              LabelValue(
                'Health trigger',
                '${titleCase(_healthTrigger!.eventType)} · ${fmtDate(_healthTrigger!.date)}'
                    '${_healthTrigger!.symptom.trim().isEmpty ? '' : ' · ${_healthTrigger!.symptom.trim()}'}',
              ),
            ],
            LabelValue(
              'Medication price',
              _recommendationSource == 'not_applicable'
                  ? 'not applicable'
                  : plan.hasMedicationPrice
                  ? '${peso(plan.medicationCost)} per pig per treatment '
                        '(${plan.medication.priceSource.isEmpty ? 'source-verified' : plan.medication.priceSource}; verify matching + schedule)'
                  : 'no verified internet per-pig per-treatment price; internet package + listed + regular + sale + SRP shown separately; matching + schedule + local + currently purchasable checks separate',
            ),
            if (plan.medication.hasPackagePrice)
              LabelValue(
                'Package price',
                '${peso(plan.medication.packagePrice)}'
                    '${plan.medication.packageSize.isEmpty ? '' : ' ${plan.medication.packageSize}'} '
                    'listed; internet source; not per-pig per-treatment',
              ),
            if (plan.medication.hasRegularPrice)
              LabelValue(
                'Regular price',
                '${peso(plan.medication.regularPrice)}'
                    '${plan.medication.packageSize.isEmpty ? '' : ' ${plan.medication.packageSize}'} '
                    'source-listed regular',
              ),
            if (plan.medication.hasSrpPrice)
              LabelValue(
                'SRP',
                '${peso(plan.medication.srp)} source-listed SRP; not per-pig per-treatment',
              ),
            if (plan.medication.packagePriceVerified &&
                !plan.medication.hasPackagePrice)
              const LabelValue('Package price', 'no verified package price'),
            if (plan.hasFeedPrice)
              LabelValue(
                'Feed price source',
                plan.feedSource.isEmpty
                    ? 'Farmer-entered'
                    : '${plan.feedSource}'
                          '${plan.feedObservedAt == null ? '' : ' · ${fmtDate(plan.feedObservedAt!)}'}',
              ),
            if (plan.hasMedicationPrice || plan.medication.hasPackagePrice)
              LabelValue(
                'Medication price source',
                plan.medication.priceSource.isEmpty
                    ? 'Verified shared source'
                    : '${plan.medication.priceSource}'
                          '${plan.medication.priceObservedAt == null ? '' : ' · ${fmtDate(plan.medication.priceObservedAt!)}'}',
              ),
            LabelValue(
              'Est. budget',
              plan.hasFeedPrice && plan.hasMedicationPrice
                  ? '${peso(plan.feedCost)} feed + ${peso(plan.medicationCost)} med + ${peso(kPerPigOverhead)} overhead = ${peso(plan.totalBudget)}'
                  : 'total unknown; feed ${plan.hasFeedPrice ? peso(plan.feedCost) : 'price not set'} + medication ${plan.hasMedicationPrice ? peso(plan.medicationCost) : 'price not verified'} + ${peso(kPerPigOverhead)} overhead',
            ),
            LabelValue(
              'Monthly projection',
              plan.hasFeedPrice && plan.hasMedicationPrice
                  ? plan.canProjectMonthly
                        ? 'Monthly projection (schedule verified): '
                              '${peso(plan.monthlyBudget)}/month '
                              '(feed ${peso(plan.monthlyFeedCost)} + medication ${peso(plan.monthlyMedicationCost)} + overhead ${peso(plan.monthlyOverhead)}; schedule applied; overhead prorated)'
                        : 'Monthly projection (price-only; schedule not verified): '
                              '${peso(plan.priceOnlyMonthlyBudget)}/month '
                              '(feed ${peso(plan.monthlyFeedCost)} + medication ${peso(plan.priceOnlyMonthlyMedicationCost)} + overhead ${peso(plan.monthlyOverhead)}; '
                              'schedule not verified; medication component prorated one-time-to-target)'
                  : 'monthly total unknown; verified feed + medication prices required',
            ),
            const SizedBox(height: 6),
            Material(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(6),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(top: 4, bottom: 4),
                  leading: Icon(
                    Icons.info_outline,
                    size: 16,
                    color: Colors.green.shade800,
                  ),
                  title: Text(
                    'Insights',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.green.shade800,
                    ),
                  ),
                  iconColor: Colors.green.shade800,
                  collapsedIconColor: Colors.green.shade800,
                  dense: true,
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final insight in _pigInsights(f, plan))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• $insight',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.green.shade800,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 6),
            const Text(
              'Feed plan to target',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            LabelValue(
              'Plan status',
              _planError ??
                  (_feeds == null
                      ? 'Loading verified shared + farm feed prices...'
                      : _feedsLoadFailed
                      ? 'Could not load feed prices; verified pricing + farm feeds unavailable'
                      : 'Preparing plan...'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _retryPlan,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry plan'),
              ),
            ),
          ],
          if (!f.fromGrowth)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Add a second weight to estimate the market date.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ),
        ],
      ),
    );
  }

  /// Builds short conversational per-pig insights from verified forecast + feed +
  /// medication data. Unknown metrics are omitted; no `PHP0`, matching printed,
  /// prescription, contraindications, withdrawal, diagnosis, schedule, source,
  /// observedAt, or rendering claim is invented.
  List<String> _pigInsights(MarketForecast f, PigFeedPlan plan) {
    final insights = <String>[];
    final today = DateTime.now();
    final targetWeight = f.targetWeight;
    final currentWeight = plan.currentWeight;
    final lastWeight = f.lastWeight;
    final targetValid = targetWeight.isFinite && targetWeight > 0;
    final currentValid = currentWeight.isFinite && currentWeight > 0;
    final lastValid = lastWeight.isFinite && lastWeight > 0;
    final initialWeight = widget.pig.initialWeight;
    final initialValid =
        initialWeight != null && initialWeight.isFinite && initialWeight > 0;
    final knownWeight =
        currentValid || lastValid || initialValid || targetValid;

    final remaining = targetValid && currentValid
        ? (targetWeight - currentWeight).clamp(0.0, double.infinity).toDouble()
        : null;
    final progress = targetValid && currentValid
        ? ((currentWeight / targetWeight * 100).clamp(0.0, 100.0)).toDouble()
        : null;

    if (remaining != null) {
      final currentPart = kg(currentWeight);
      final targetPart = kg(targetWeight);
      insights.add(
        remaining == 0
            ? 'You’ve hit target! Current $currentPart; target $targetPart; remaining 0 kg; progress ${numFmt(progress ?? 100)}%. Good time to schedule transport + buyer.'
            : 'You’re at $currentPart of $targetPart; remaining ${kg(remaining)}; progress ${numFmt(progress!)}%.',
      );
    } else {
      insights.add(
        'Add weight + target weight; then I can tell you what remains + progress.',
      );
    }

    final weightParts = <String>[
      if (currentValid) 'current ${kg(currentWeight)}',
      if (lastValid) 'last ${kg(lastWeight)}',
      if (initialValid) 'initial ${kg(initialWeight)}',
      if (targetValid) 'target ${kg(targetWeight)}',
    ];
    if (knownWeight) {
      insights.add('Weight check: ${weightParts.join('; ')}.');
    }
    if (f.lastWeighInDate != null) {
      insights.add(
        'Last weigh-in ${fmtDate(f.lastWeighInDate)}; measured vs estimated is shown separately.',
      );
    }

    final source = f.adgSource.trim().isEmpty ? 'estimated' : f.adgSource;
    final sourceLabel = f.fromGrowth ? 'measured' : 'estimated';
    final adgKgPerDay = f.adg.isFinite && f.adg > 0 ? f.adg : 0.0;
    insights.add(
      'We’re using $sourceLabel growth; source $source; '
      'ADG ${adgKgPerDay > 0 ? '${numFmt(adgKgPerDay * 1000)} g/day' : 'pending; no invented rate'}.',
    );
    if (!f.fromGrowth) {
      insights.add(
        source == 'estimated'
            ? 'This is explicitly estimated; kDefaultDailyGainKg=${numFmt(kDefaultDailyGainKg)} kg/day fallback because measured + verified breed + sex ADG isn’t available.'
            : source == 'breed_sex'
            ? 'We’re using verified breed + sex reference growth; it’s still an estimate for this individual.'
            : 'We’re using verified combined-breed reference growth; it’s still an estimate for this individual.',
      );
    }

    if (f.projectedDate != null) {
      final projectedDate = f.projectedDate!;
      final daysLeft = f.daysLeftFrom(today);
      final timing = daysLeft == 0
          ? 'You’re at or above target / market day; schedule transport + buyer'
          : daysLeft <= 30
          ? 'It’s close; schedule transport + buyer within 30 days'
          : daysLeft <= 90
          ? 'It’s within 90 days; re-check after weigh-in'
          : 'It’s more than 90 days away; re-check after weigh-in';
      insights.add(
        'Projected market ${fmtDate(projectedDate)}; Days left $daysLeft. '
        'Days left == Projected market - today. '
        '$timing; daysToTarget ${plan.daysToTarget}; monthsToTarget ${numFmt(plan.monthsToTarget)}.',
      );
    } else if (remaining == 0) {
      insights.add(
        'You’re at or above target; Days left 0; schedule transport + buyer; no invented Projected market date.',
      );
    } else {
      insights.add(
        'Projected market pending; add a fresh weigh-in + measured history + verified growth rate; we won’t invent a date.',
      );
    }

    // `calendarDaysBetween` + `addCalendarDays` are used by forecast projection;
    // projectedDate = lastWeighIn + daysToTarget; Days left = projectedDate - today.
    if (f.projectedDate != null && f.lastWeighInDate != null) {
      final totalDays = f.daysToTarget;
      final rebuilt = addCalendarDays(f.lastWeighInDate!, totalDays);
      if (calendarDaysBetween(rebuilt, f.projectedDate!) != 0) {
        insights.add(
          'Projected market timing needs re-check after a fresh weigh-in.',
        );
      }
    }

    if (plan.hasFeedPrice) {
      insights.add(
        'Feed check: ${plan.feedName}; cheapest verified pickBestCheapFeed; '
        'FeedType.costPerKg ${peso(plan.feedCostPerKg)}/kg. '
        'Feed needed ${numFmt(plan.feedNeededKg)} kg; Monthly feed ${numFmt(plan.monthlyFeedKg)} kg/month; '
        'Feed cost ${peso(plan.feedCost)}; Monthly feed cost ${peso(plan.monthlyFeedCost)}; '
        'Feed source ${plan.feedSource.isEmpty ? 'farmer-entered' : plan.feedSource}.',
      );

      final feeds = _feeds ?? const <FeedType>[];
      final selectedFeed = pickBestCheapFeed(feeds);
      if (selectedFeed != null) {
        final unit = selectedFeed.unit.trim().isEmpty
            ? 'kg'
            : selectedFeed.unit;
        final unitCost = selectedFeed.unitCost;
        final unitWeightKg = selectedFeed.unitWeightKg;
        insights.add(
          'Feed is priced at ${peso(unitCost!)} per $unit; '
          'unitCost ${peso(unitCost)}; unit $unit; '
          'unitWeightKg=${unit == 'kg' ? 'not required for kg' : numFmt(unitWeightKg!)}; '
          'FeedType.costPerKg=${peso(plan.feedCostPerKg)}; Feed name=${plan.feedName}.',
        );
      }
    } else {
      insights.add(
        'We don’t have verified Feed pricing yet; add Feed type + FeedType.costPerKg + unit + unitWeightKg + unitCost; no invented price.',
      );
    }

    if (plan.hasMedicationPrice) {
      insights.add(
        'Medication check: ${plan.medication.name} has a verified per-pig per-treatment cost of ${peso(plan.medicationCost)}; '
        'hasCostPerTreatment=${plan.medication.hasCostPerTreatment}; '
        'hasPackagePrice=${plan.medication.hasPackagePrice}; package/listed price doesn’t replace per-pig per-treatment.',
      );
    } else {
      insights.add(
        'Medication pricing isn’t verified per pig per treatment; add a verified amount rather than guessing.',
      );
    }

    if (plan.hasFeedPrice && plan.hasMedicationPrice) {
      insights.add(
        'Putting it together, Est. budget per pig is ${peso(plan.totalBudget)}: '
        'Feed ${peso(plan.feedCost)} + Medication ${peso(plan.medicationCost)} + '
        'Overhead ${peso(kPerPigOverhead)}; no schedule required.',
      );
      if (plan.canProjectMonthly) {
        insights.add(
          'Monthly projection (schedule verified): you can expect ${peso(plan.monthlyBudget)}/month; '
          'Feed ${peso(plan.monthlyFeedCost)} + Medication ${peso(plan.monthlyMedicationCost)} + '
          'Overhead ${peso(plan.monthlyOverhead)}.',
        );
      } else {
        insights.add(
          'Monthly projection (price-only; schedule not verified): verified prices suggest ${peso(plan.priceOnlyMonthlyBudget)}/month; '
          'Feed ${peso(plan.monthlyFeedCost)} + Medication ${peso(plan.priceOnlyMonthlyMedicationCost)} + '
          'Overhead ${peso(plan.monthlyOverhead)}. We’ve prorated one-time-to-target medication, not verified schedule.',
        );
      }
    } else {
      insights.add(
        'We can’t total Feed + Medication + Overhead yet; Est. budget + Monthly projection need verified prices, not invented amounts.',
      );
    }

    switch (_recommendationSource) {
      case 'conditional_pending_vet':
        insights.add(
          'This pig has ongoing $_recommendationCondition, but no medication was recorded. '
          'I won’t invent treatment; Pig Technician / veterinarian should assess, and no diagnosis is inferred.',
        );
      case 'health_log_actual':
        insights.add(
          'You’ve recorded medication for this conditional event. We count per-pig per-treatment only when you logged it, '
          'and keep projected amounts separate to avoid double counting.',
        );
      case 'not_applicable':
        insights.add(
          'No medication recommendation applies right now; recorded inactive / died / recovered / not_applicable status controls, '
          'and no replacement is invented.',
        );
      case 'routine':
        insights.add(
          _recommendationCondition == 'recovered'
              ? 'This pig has recovered; routine recommendation returns.'
              : 'No active conditional event changes routine right now; nothing extra is invented.',
        );
    }

    final market = _latestMarketPrice;
    if (market != null) {
      insights.add(
        'Market check: hog price (news) ${peso(market.pricePerKg)}/kg · ${fmtDate(market.date)}; verify scope + source before sale.',
      );
    }

    return insights;
  }

  Widget _buildGrowthSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Wrap, not Row: the button is non-flexible, so in a Row it claimed
        // its intrinsic width FIRST and squeezed the heading to ~0 px,
        // which rendered "Growth records" one letter per line on a handset.
        // With Wrap the button simply drops to the next line when space is
        // tight.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            const Text(
              'Growth records',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            FilledButton.tonalIcon(
              onPressed: _addWeight,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add weight'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FutureBuilder<List<GrowthRecord>>(
          future: _growthFuture,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SizedBox(height: 80, child: PageLoader());
            }
            if (snap.hasError) {
              return ErrorRetry(
                message: loadFailure('growth records'),
                onRetry: () => setState(() {
                  _growthFuture = _loadGrowth();
                }),
              );
            }
            final records = snap.data!;
            if (records.isEmpty) {
              return EmptyState(
                title: 'No growth records',
                message: 'Tap "Add weight" to record the first measurement.',
                icon: Icons.show_chart,
              );
            }
            return Column(
              children: [
                SizedBox(height: 220, child: _buildChart(records)),
                const SizedBox(height: 8),
                ...records.map(
                  (g) => Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.monitor_weight_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(kg(g.weight)),
                      subtitle: Text(fmtDate(g.date)),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () async {
                          try {
                            await Api.instance.deleteGrowth(g.id);
                          } catch (err) {
                            if (!context.mounted) return;
                            showAppSnack(context, 'Failed to delete: $err');
                            return;
                          }
                          if (mounted) {
                            setState(() {
                              _growthFuture = _loadGrowth();
                            });
                          }
                        },
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildChart(List<GrowthRecord> records) {
    if (records.length < 2) {
      return const Center(
        child: Text('Add at least 2 weights to see a chart.'),
      );
    }
    final firstDate = records.first.date;
    final spots = records.map((g) {
      final days = g.date.difference(firstDate).inDays;
      return FlSpot(days.toDouble(), g.weight);
    }).toList();
    final minW = records.map((g) => g.weight).reduce((a, b) => a < b ? a : b);
    final maxW = records.map((g) => g.weight).reduce((a, b) => a > b ? a : b);
    final range = (maxW - minW).clamp(1, double.infinity).toDouble();
    final minX = spots.first.x;
    final maxX = spots.last.x == minX ? minX + 1 : spots.last.x;
    // Measured inside the builder so the axis step adapts to the real handset
    // width instead of assuming a desktop.
    return LayoutBuilder(
      builder: (context, constraints) {
        final chartWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        return LineChart(
          LineChartData(
            minY: (minW - range * 0.1).clamp(0, double.infinity).toDouble(),
            maxY: maxW + range * 0.1,
            gridData: FlGridData(show: true, drawVerticalLine: false),
            titlesData: FlTitlesData(
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 45,
                  interval: range <= 5 ? 1 : (range / 4).ceilToDouble(),
                  getTitlesWidget: (v, _) => Text(
                    '${v.round()}',
                    style: const TextStyle(fontSize: 10),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 20,
                  // Derive the step from the real chart width instead of a
                  // hardcoded divisor. "records / 6" assumed desktop width, so on
                  // a ~360 dp handset every label still drew and overlapped into
                  // unreadable D0D1D2D3... mush. reservedSize leaves room for
                  // side padding, and ~34 dp is a comfortable minimum pitch for
                  // a "D12"-style label at 10 px.
                  interval: math.max(
                    1,
                    ((maxX - minX) / ((chartWidth - 30) / 34)).ceilToDouble(),
                  ),
                  getTitlesWidget: (v, _) => Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'D${v.toInt()}',
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
              ),
              topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
            ),
            borderData: FlBorderData(show: false),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                color: Theme.of(context).colorScheme.primary,
                barWidth: 2.5,
                isStrokeCapRound: true,
                dotData: FlDotData(
                  show: true,
                  getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                    radius: 3,
                    color: Theme.of(context).colorScheme.primary,
                    strokeColor: Colors.white,
                    strokeWidth: 1.5,
                  ),
                ),
                belowBarData: BarAreaData(
                  show: true,
                  color: Theme.of(context).colorScheme.primaryContainer
                      .withAlpha(60),
                ),
              ),
            ],
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => Theme.of(context).colorScheme.surface,
                tooltipBorder: BorderSide(color: Colors.grey.shade300),
                getTooltipItems: (spots) => spots
                    .map(
                      (s) => LineTooltipItem(
                        kg(s.y),
                        const TextStyle(fontSize: 12),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHealthSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Same Wrap rationale as the Growth records header above.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            const Text(
              'Health log',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            FilledButton.tonalIcon(
              onPressed: _addingHealth ? null : _addHealth,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add record'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FutureBuilder<List<HealthEvent>>(
          future: _healthFuture,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SizedBox(height: 80, child: PageLoader());
            }
            if (snap.hasError) {
              return ErrorRetry(
                message: loadFailure('health records'),
                onRetry: () => setState(() {
                  _healthFuture = _loadHealth();
                }),
              );
            }
            final events = snap.data!;
            if (events.isEmpty) {
              return EmptyState(
                title: 'No health records',
                message:
                    'Tap "Add record" to log vaccinations, illness or injury.',
                icon: Icons.health_and_safety_outlined,
              );
            }
            return Column(
              children: events.map((h) {
                final color = switch (h.outcome) {
                  'recovered' => Colors.green.shade700,
                  'died' => Colors.red.shade700,
                  _ => Colors.orange.shade800,
                };
                return Card(
                  child: ListTile(
                    leading: Icon(
                      h.eventType == 'vaccination'
                          ? Icons.vaccines_outlined
                          : h.eventType == 'injury'
                          ? Icons.healing_outlined
                          : Icons.health_and_safety_outlined,
                      color: color,
                    ),
                    title: Text(
                      '${titleCase(h.eventType)} · ${titleCase(h.outcome)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(fmtDate(h.date)),
                        if (h.symptom.isNotEmpty) Text(h.symptom),
                        if (h.medication.isNotEmpty)
                          Text('Rx: ${h.medication}'),
                        if (h.costKnown) Text(peso(h.cost)),
                        if (h.notes.isNotEmpty)
                          Text(
                            h.notes,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                    isThreeLine: true,
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed: () async {
                        try {
                          await Api.instance.deleteHealth(h.id);
                        } catch (err) {
                          if (!context.mounted) return;
                          showAppSnack(context, 'Failed to delete: $err');
                          return;
                        }
                        if (mounted) {
                          setState(() {
                            _healthFuture = _loadHealth();
                          });
                        }
                      },
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  Future<void> _addHealth() async {
    if (_addingHealth) return;
    _addingHealth = true;
    try {
      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => HealthFormScreen(
            pigId: widget.pig.id,
            pigLabel: widget.pig.displayName,
          ),
        ),
      );
      if (result == true && mounted) {
        setState(() {
          _healthFuture = _loadHealth();
        });
      }
    } finally {
      _addingHealth = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _addWeight() async {
    final weightCtrl = TextEditingController();
    String? weightError;
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null) return;
    if (!mounted) return;
    final weight = await showDialog<double>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Record weight'),
          content: TextField(
            controller: weightCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            decoration: InputDecoration(
              suffixText: 'kg',
              hintText: 'e.g. 45.5',
              errorText: weightError,
            ),
            onChanged: (_) {
              if (weightError != null) {
                setDialogState(() => weightError = null);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final w = double.tryParse(weightCtrl.text.trim());
                // A zero or negative weight silently skews the herd average
                // weight shown on the dashboard, in sell-vs-hold and in the
                // growth chart, so it must never be accepted.
                if (w == null || !w.isFinite || w <= 0) {
                  setDialogState(
                    () => weightError = 'Enter a weight greater than 0 kg.',
                  );
                  return;
                }
                Navigator.pop(ctx, w);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (weight == null) return;
    if (!mounted) return;
    final record = GrowthRecord(
      id: '',
      pigId: widget.pig.id,
      date: date,
      weight: weight,
    );
    try {
      await Api.instance.saveGrowth(record, isNew: true);
    } catch (e) {
      if (mounted) showAppSnack(context, 'Failed to save weight: $e');
      return;
    }
    if (mounted) {
      setState(() {
        _growthFuture = _loadGrowth();
      });
    }
  }

  Future<void> _editPig() async {
    final changed = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PigFormScreen(pig: widget.pig)),
    );
    if (changed == true && mounted) {
      // The pig record changed; pop back to the list so it can reload and
      // show the updated values.
      Navigator.pop(context, true);
    }
  }

  Future<void> _confirmDelete() async {
    final confirm = await showConfirmDialog(
      context,
      title: 'Delete hog?',
      message: 'This will permanently remove this hog and all growth records.',
    );
    if (confirm != true) return;
    try {
      await Api.instance.deletePig(widget.pig.id);
    } catch (err) {
      if (mounted) showAppSnack(context, 'Failed to delete: $err');
      return;
    }
    if (mounted) Navigator.pop(context, true);
  }
}
