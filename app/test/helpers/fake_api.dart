// Purpose: in-memory Api test double + seeded records + CRUD + verification helpers.
import 'dart:typed_data';

import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/core/constants.dart';
import 'package:agri_planner/models/admin_account.dart';
import 'package:agri_planner/models/admin_backup.dart';
import 'package:agri_planner/models/audit_log.dart';
import 'package:agri_planner/models/breeding_event.dart';
import 'package:agri_planner/models/budget.dart';
import 'package:agri_planner/models/expense.dart';
import 'package:agri_planner/models/feed_type.dart';
import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/health_event.dart';
import 'package:agri_planner/models/market_price.dart';
import 'package:agri_planner/models/news_item.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/models/sale.dart';
import 'package:agri_planner/services/api.dart';

/// In-memory fake of the Api layer. Mirrors the real screen flows for widget
/// tests. The feed inventory (stock movements) has been removed, so feeds are
/// a cost catalogue only — no stock tracking.
class FakeApi extends Api {
  final List<Pig> pigs = [];
  final List<GrowthRecord> growth = [];
  final List<FeedType> feeds = [];
  final List<Medication> medications = [];
  final List<Expense> expenses = [];
  final List<Budget> budgets = [];
  final List<BreedingEvent> breeding = [];

  // ---------------- admin ----------------
  /// Seeded admin accounts; `farmerCount` stands in for the farmer head-count
  /// the real `/api/agri/admins` route reports alongside the list.
  final List<AdminAccount> admins = [];
  final List<RegisteredAccount> registeredAccounts = [];
  int farmerCount = 0;
  bool failAdmins = false;

  void seedAdmin(String email) => admins.add(
    AdminAccount(id: nextId('adm'), email: email, created: '2026-01-01'),
  );

  @override
  Future<AdminDirectory> listAdmins() async {
    if (failAdmins) throw StateError('Admins only.');
    return AdminDirectory(
      admins: List<AdminAccount>.from(admins),
      farmerCount: farmerCount,
    );
  }

  @override
  Future<AccountDirectory> listAccounts() async {
    if (failAdmins) throw StateError('Admins only.');
    final accountList = List<RegisteredAccount>.from(registeredAccounts);
    final adminCount = accountList.isEmpty
        ? admins.length
        : accountList.where((a) => a.isAdmin).length;
    final effectiveFarmerCount = accountList.isEmpty
        ? farmerCount
        : accountList.length - adminCount;
    return AccountDirectory(
      accounts: accountList,
      totalCount: accountList.isEmpty
          ? admins.length + farmerCount
          : accountList.length,
      registeredCount: accountList.isEmpty
          ? admins.length + farmerCount
          : accountList.length,
      adminCount: adminCount,
      farmerCount: effectiveFarmerCount,
      onlineCount: accountList.where((a) => a.online).length,
      offlineCount: accountList.where((a) => !a.online).length,
      activeCount: accountList.where((a) => a.accountStatus == 'active').length,
      inactiveCount: accountList
          .where((a) => a.accountStatus == 'inactive')
          .length,
      bannedCount: accountList.where((a) => a.accountStatus == 'banned').length,
    );
  }

  @override
  Future<void> setAccountStatus({
    required String userId,
    required String status,
    String reason = '',
  }) async {}

  @override
  Future<AuditLogsResult> listAuditLogs({
    int page = 1,
    int perPage = 50,
    String action = '',
    String resource = '',
    String actor = '',
    String outcome = '',
    String search = '',
    String since = '',
    String until = '',
  }) async => const AuditLogsResult();

  @override
  Future<Uint8List> exportAuditLogs() async => Uint8List(0);

  @override
  Future<List<AdminBackup>> listBackups() async => const [];

  @override
  Future<AdminBackup> createBackup() async =>
      const AdminBackup(name: 'test.zip');

  @override
  Future<Uint8List> downloadBackup(String name) async => Uint8List(0);

  @override
  Future<void> restoreBackup({
    required String name,
    required String confirmation,
  }) async {}

  @override
  Future<Map<String, dynamic>> createAdmin({
    required String email,
    required String password,
    String name = '',
  }) async {
    if (!AppSession.instance.isAdmin) {
      throw StateError('Admins only.');
    }
    if (password.length < 8) {
      throw StateError('Password must be at least 8 characters.');
    }
    final created = AdminAccount(
      id: nextId('adm'),
      email: email,
      created: '2026-01-01',
    );
    admins.add(created);
    return {
      'success': true,
      'admin': {'id': created.id, 'email': created.email},
    };
  }

  int _id = 0;
  String nextId(String prefix) => '$prefix${++_id}';

  void seedPig(Pig pig) => pigs.add(pig);

  void seedGrowth(GrowthRecord g) => growth.add(g);

  // ---------------- pigs ----------------
  @override
  Future<List<Pig>> listPigs({bool all = false}) async {
    final list = all
        ? List<Pig>.from(pigs)
        : pigs
              .where((p) => p.status == 'active' || p.status == 'sick')
              .toList();
    return list.reversed.toList();
  }

  @override
  Future<Pig> savePig(Pig pig, {bool isNew = false}) async {
    if (isNew) {
      final saved = Pig(
        id: nextId('p'),
        tag: pig.tag,
        name: pig.name,
        breed: pig.breed,
        sex: pig.sex,
        pigType: pig.pigType,
        status: pig.status,
        pen: pig.pen,
        birthDate: pig.birthDate,
        acquisitionDate: pig.acquisitionDate,
        initialWeight: pig.initialWeight,
        targetWeight: pig.targetWeight,
        notes: pig.notes,
      );
      pigs.add(saved);
      return saved;
    }
    final i = pigs.indexWhere((p) => p.id == pig.id);
    if (pigs[i].status == 'died' && pig.status != 'died') {
      throw StateError('Died hogs cannot have their status changed.');
    }
    pigs[i] = pig;
    return pig;
  }

  @override
  Future<void> deletePig(String id) async {
    pigs.removeWhere((p) => p.id == id);
    growth.removeWhere((g) => g.pigId == id);
  }

  // ---------------- growth ----------------
  @override
  Future<List<GrowthRecord>> listGrowth(String pigId) async {
    return growth.where((g) => g.pigId == pigId).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  @override
  Future<List<GrowthRecord>> listGrowthAll() async {
    return List<GrowthRecord>.from(growth);
  }

  @override
  Future<GrowthRecord> saveGrowth(GrowthRecord g, {bool isNew = false}) async {
    if (isNew) {
      final saved = GrowthRecord(
        id: nextId('g'),
        pigId: g.pigId,
        date: g.date,
        weight: g.weight,
        notes: g.notes,
      );
      growth.add(saved);
      return saved;
    }
    final i = growth.indexWhere((x) => x.id == g.id);
    growth[i] = g;
    return g;
  }

  @override
  Future<void> deleteGrowth(String id) async {
    growth.removeWhere((g) => g.id == id);
  }

  // ---------------- feeds ----------------
  @override
  Future<List<FeedType>> listFeeds() async {
    return List<FeedType>.from(feeds)..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<FeedType> saveFeed(FeedType feed, {bool isNew = false}) async {
    if (isNew) {
      final saved = FeedType(
        id: nextId('f'),
        name: feed.name,
        unit: feed.unit,
        unitWeightKg: feed.unitWeightKg,
        unitCost: feed.unitCost,
        notes: feed.notes,
      );
      feeds.add(saved);
      return saved;
    }
    final i = feeds.indexWhere((x) => x.id == feed.id);
    feeds[i] = feed;
    return feed;
  }

  @override
  Future<void> deleteFeed(String id) async {
    feeds.removeWhere((f) => f.id == id);
  }

  @override
  Future<List<Medication>> listMedications() async {
    return List<Medication>.from(medications);
  }

  // ---------------- expenses ----------------
  @override
  Future<List<Expense>> listExpenses({DateTime? from, DateTime? to}) async {
    var list = List<Expense>.from(expenses);
    if (from != null) list = list.where((e) => !e.date.isBefore(from)).toList();
    if (to != null) list = list.where((e) => !e.date.isAfter(to)).toList();
    return list.reversed.toList();
  }

  @override
  Future<Expense> saveExpense(Expense e, {bool isNew = false}) async {
    if (isNew) {
      final saved = Expense(
        id: nextId('e'),
        date: e.date,
        category: e.category,
        amount: e.amount,
        description: e.description,
      );
      expenses.add(saved);
      return saved;
    }
    final i = expenses.indexWhere((x) => x.id == e.id);
    expenses[i] = e;
    return e;
  }

  @override
  Future<void> deleteExpense(String id) async {
    expenses.removeWhere((e) => e.id == id);
  }

  // ---------------- budgets ----------------
  @override
  Future<List<Budget>> listBudgets() async {
    return List<Budget>.from(budgets)
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
  }

  @override
  Future<Budget> saveBudget(Budget b, {bool isNew = false}) async {
    if (isNew) {
      final saved = Budget(
        id: nextId('b'),
        name: b.name,
        startDate: b.startDate,
        endDate: b.endDate,
        amount: b.amount,
      );
      budgets.add(saved);
      return saved;
    }
    final i = budgets.indexWhere((x) => x.id == b.id);
    budgets[i] = b;
    return b;
  }

  @override
  Future<void> deleteBudget(String id) async {
    budgets.removeWhere((b) => b.id == id);
  }

  // ---------------- breeding ----------------
  @override
  Future<List<BreedingEvent>> listBreeding({String? sowPigId}) async {
    var list = List<BreedingEvent>.from(breeding);
    if (sowPigId != null) {
      list = list.where((e) => e.sowPigId == sowPigId).toList();
    }
    return list.reversed.toList();
  }

  @override
  Future<BreedingEvent> saveBreeding(
    BreedingEvent e,
    String sowPigId, {
    bool isNew = false,
  }) async {
    if (isNew) {
      final saved = BreedingEvent(
        id: nextId('ev'),
        sowPigId: sowPigId,
        boarPigId: e.boarPigId,
        eventType: e.eventType,
        date: e.date,
        expectedDate: e.expectedDate,
        outcome: e.outcome,
        notes: e.notes,
      );
      breeding.add(saved);
      return saved;
    }
    final i = breeding.indexWhere((x) => x.id == e.id);
    breeding[i] = e;
    return e;
  }

  @override
  Future<void> deleteBreeding(String id) async {
    breeding.removeWhere((e) => e.id == id);
  }

  // ---------------- news & market prices ----------------
  final List<NewsItem> news = [];
  final List<MarketPrice> prices = [];
  bool failNewsLoad = false;

  @override
  bool get hasLocation => !AppSession.instance.farmLocation.isEmpty;

  @override
  Future<List<NewsItem>> listNews({String? category}) async {
    if (failNewsLoad) throw Exception('offline');
    var list = List<NewsItem>.from(news);
    if (category != null) {
      list = list.where((n) => n.category == category).toList();
    }
    return list..sort((a, b) {
      final da = a.publishedDate;
      final db = b.publishedDate;
      if (da == db) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });
  }

  @override
  Future<List<MarketPrice>> listPrices({int limit = 200}) async {
    if (failNewsLoad) throw Exception('offline');
    return List<MarketPrice>.from(prices)
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  @override
  Future<Map<String, dynamic>> refreshNews({bool force = false}) async {
    return {
      'addedNews': 0,
      'addedPrices': 0,
      'queriesFetched': 1,
      'cached': !force,
    };
  }

  @override
  Future<MarketPrice> savePrice(MarketPrice p) async {
    final saved = MarketPrice(
      id: nextId('mp'),
      date: p.date,
      pricePerKg: p.pricePerKg,
      source: 'Manual',
      isManual: true,
      notes: p.notes,
    );
    prices.add(saved);
    return saved;
  }

  // ---------------- sales ----------------
  final List<Sale> sales = [];

  @override
  Future<List<Sale>> listSales({String? pigId}) async {
    var list = List<Sale>.from(sales);
    if (pigId != null) list = list.where((s) => s.pigId == pigId).toList();
    return list..sort((a, b) => b.date.compareTo(a.date));
  }

  @override
  Future<Sale> saveSale(Sale s, String pigId, {bool isNew = false}) async {
    if (isNew) {
      final saved = Sale(
        id: nextId('sl'),
        pigId: pigId,
        date: s.date,
        salePrice: s.salePrice,
        weightKg: s.weightKg,
        buyer: s.buyer,
        notes: s.notes,
      );
      sales.add(saved);
      return saved;
    }
    final i = sales.indexWhere((x) => x.id == s.id);
    sales[i] = s;
    return s;
  }

  @override
  Future<void> deleteSale(String id) async {
    sales.removeWhere((s) => s.id == id);
  }

  // ---------------- health records ----------------
  final List<HealthEvent> health = [];

  @override
  Future<List<HealthEvent>> listHealth({String? pigId}) async {
    var list = List<HealthEvent>.from(health);
    if (pigId != null) list = list.where((h) => h.pigId == pigId).toList();
    return list..sort((a, b) => b.date.compareTo(a.date));
  }

  @override
  Future<HealthEvent> saveHealth(
    HealthEvent h,
    String pigId, {
    bool isNew = false,
  }) async {
    if (isNew) {
      final saved = HealthEvent(
        id: nextId('h'),
        pigId: pigId,
        date: h.date,
        eventType: h.eventType,
        symptom: h.symptom,
        medication: h.medication,
        cost: h.cost,
        costKnown: h.costKnown,
        costScope: h.costScope,
        schedule: h.schedule,
        frequencyPerMonth: h.frequencyPerMonth,
        outcome: h.outcome,
        notes: h.notes,
      );
      health.add(saved);
      const sickEventTypes = {'injury', 'illness', 'surgery'};
      final eventType = h.eventType.trim().toLowerCase();
      final outcome = h.outcome.trim().toLowerCase();
      final recovered = outcome == 'recovered';
      final died = outcome == 'died';
      final pigIndex = pigs.indexWhere((p) => p.id == pigId);
      if (pigIndex >= 0 && pigs[pigIndex].status != 'sold') {
        final p = pigs[pigIndex];
        if (p.status != 'died') {
          String? newStatus;
          if (died) {
            newStatus = 'died';
          } else if (recovered && p.status == 'sick') {
            newStatus = 'active';
          } else if (!recovered &&
              sickEventTypes.contains(eventType) &&
              p.status == 'active') {
            newStatus = 'sick';
          }
          if (newStatus != null) {
            pigs[pigIndex] = Pig(
              id: p.id,
              tag: p.tag,
              name: p.name,
              breed: p.breed,
              sex: p.sex,
              pigType: p.pigType,
              status: newStatus,
              pen: p.pen,
              birthDate: p.birthDate,
              acquisitionDate: p.acquisitionDate,
              initialWeight: p.initialWeight,
              targetWeight: p.targetWeight,
              notes: p.notes,
            );
          }
        }
      }
      return saved;
    }
    final i = health.indexWhere((x) => x.id == h.id);
    health[i] = h;
    return h;
  }

  @override
  Future<void> deleteHealth(String id) async {
    health.removeWhere((h) => h.id == id);
  }
}
