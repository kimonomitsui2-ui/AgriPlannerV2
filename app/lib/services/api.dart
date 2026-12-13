import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:pocketbase/pocketbase.dart';

import '../core/app_session.dart';
import '../core/constants.dart';
import '../models/admin_account.dart';
import '../models/admin_backup.dart';
import '../models/audit_log.dart';
import '../models/budget.dart';
import '../models/breeding_event.dart';
import '../models/expense.dart';
import '../models/feed_type.dart';
import '../models/growth_record.dart';
import '../models/health_event.dart';
import '../models/market_price.dart';
import '../models/news_item.dart';
import '../models/pig.dart';
import '../models/sale.dart';

class Api {
  Api();
  static Api instance = Api();

  AppSession get _s => AppSession.instance;
  PocketBase get pb => _s.pb;
  String get _farm {
    final f = _s.farm;
    if (f == null) {
      throw StateError('No farm loaded. Please sign in again.');
    }
    return f.id;
  }

  /// Runs [action] against PocketBase. If the server is unreachable
  /// (connection refused / socket error), triggers LAN discovery to find a
  /// new server IP, swaps to it, and retries the action once. This is what
  /// makes the app automatically follow the backend when its IP changes
  /// (e.g. hotspot restarted with a different address).
  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ClientException catch (e) {
      // statusCode 0 = connection refused / DNS failure = server moved or down
      if (e.statusCode == 0) {
        final recovered = await _s.ensureConnection();
        if (recovered) {
          return await action();
        }
      }
      rethrow;
    }
  }

  // ---------------- pigs ----------------
  Future<List<Pig>> listPigs({bool all = false}) async {
    return await _run(() async {
      final res = await pb
          .collection('pigs')
          .getFullList(
            filter: 'farm = "$_farm"${all ? '' : ' && status = "active"'}',
            sort: '-created',
          );
      return res.map(Pig.fromRecord).toList();
    });
  }

  Future<Pig> savePig(Pig pig, {bool isNew = false}) async {
    final body = pig.toBody(_farm);
    return await _run(() async {
      if (isNew) {
        final rec = await pb.collection('pigs').create(body: body);
        return Pig.fromRecord(rec);
      }
      final current = await pb.collection('pigs').getOne(pig.id);
      if (current.getStringValue('status') == 'died' && pig.status != 'died') {
        throw StateError('Died hogs cannot have their status changed.');
      }
      final rec = await pb.collection('pigs').update(pig.id, body: body);
      return Pig.fromRecord(rec);
    });
  }

  Future<void> deletePig(String id) async {
    await _run(() async {
      await pb.collection('pigs').delete(id);
    });
  }

  // ---------------- growth ----------------
  Future<List<GrowthRecord>> listGrowth(String pigId) async {
    return await _run(() async {
      final res = await pb
          .collection('growth_records')
          .getFullList(
            filter: 'farm = "$_farm" && pig = "$pigId"',
            sort: 'date',
          );
      return res.map(GrowthRecord.fromRecord).toList();
    });
  }

  Future<GrowthRecord> saveGrowth(GrowthRecord g, {bool isNew = false}) async {
    final body = g.toBody(_farm, g.pigId);
    return await _run(() async {
      if (isNew) {
        final rec = await pb.collection('growth_records').create(body: body);
        return GrowthRecord.fromRecord(rec);
      }
      final rec = await pb
          .collection('growth_records')
          .update(g.id, body: body);
      return GrowthRecord.fromRecord(rec);
    });
  }

  Future<void> deleteGrowth(String id) async {
    await _run(() async {
      await pb.collection('growth_records').delete(id);
    });
  }

  /// All growth records for the farm (no pig filter).
  Future<List<GrowthRecord>> listGrowthAll() async {
    return await _run(() async {
      final res = await pb
          .collection('growth_records')
          .getFullList(filter: 'farm = "$_farm"', sort: 'date');
      return res.map(GrowthRecord.fromRecord).toList();
    });
  }

  // ---------------- feeds ----------------
  /// Farm-specific costs plus verified shared internet-price catalogue entries.
  /// `pickBestCheapFeed()` can choose across both; a farm's own prices are not
  /// required. Shared entries remain read-only for ordinary farmers.
  Future<List<FeedType>> listFeeds() async {
    return await _run(() async {
      final farmRes = await pb
          .collection('feed_types')
          .getFullList(filter: 'farm = "$_farm"', sort: 'name');
      List<FeedType> shared = [];
      try {
        final sharedRes = await pb
            .collection('feed_catalog')
            .getFullList(sort: 'name');
        shared = sharedRes
            .map((r) => FeedType.fromRecord(r, shared: true))
            .toList();
      } on ClientException catch (e) {
        // Backwards compatibility while a deployed backend awaits migration.
        if (e.statusCode != 404) rethrow;
      }
      return [...shared, ...farmRes.map(FeedType.fromRecord)];
    });
  }

  /// Shared verified medication prices + per-product provenance. Built-in app
  /// templates remain available separately when no verified internet source
  /// has been configured.
  Future<List<Medication>> listMedications() async {
    return await _run(() async {
      try {
        final res = await pb
            .collection('medication_catalog')
            .getFullList(sort: 'name');
        return res.map(Medication.fromRecord).toList();
      } on ClientException catch (e) {
        if (e.statusCode == 404) return <Medication>[];
        rethrow;
      }
    });
  }

  Future<FeedType> saveFeed(FeedType feed, {bool isNew = false}) async {
    final body = feed.toBody(_farm);
    return await _run(() async {
      if (isNew) {
        final rec = await pb.collection('feed_types').create(body: body);
        return FeedType.fromRecord(rec);
      }
      final rec = await pb.collection('feed_types').update(feed.id, body: body);
      return FeedType.fromRecord(rec);
    });
  }

  Future<void> deleteFeed(String id) async {
    await _run(() async {
      await pb.collection('feed_types').delete(id);
    });
  }

  // ---------------- expenses ----------------
  Future<List<Expense>> listExpenses({DateTime? from, DateTime? to}) async {
    return await _run(() async {
      var filter = 'farm = "$_farm"';
      if (from != null) filter += ' && date >= "${toPbDateLocal(from)}"';
      if (to != null) filter += ' && date <= "${toPbDateLocal(to)}"';
      final res = await pb
          .collection('expenses')
          .getFullList(filter: filter, sort: '-date');
      return res.map(Expense.fromRecord).toList();
    });
  }

  Future<Expense> saveExpense(Expense e, {bool isNew = false}) async {
    final body = e.toBody(_farm);
    return await _run(() async {
      if (isNew) {
        final rec = await pb.collection('expenses').create(body: body);
        return Expense.fromRecord(rec);
      }
      final rec = await pb.collection('expenses').update(e.id, body: body);
      return Expense.fromRecord(rec);
    });
  }

  Future<void> deleteExpense(String id) async {
    await _run(() async {
      await pb.collection('expenses').delete(id);
    });
  }

  // ---------------- budgets ----------------
  Future<List<Budget>> listBudgets() async {
    return await _run(() async {
      final res = await pb
          .collection('budgets')
          .getFullList(filter: 'farm = "$_farm"', sort: '-startDate');
      return res.map(Budget.fromRecord).toList();
    });
  }

  Future<Budget> saveBudget(Budget b, {bool isNew = false}) async {
    final body = b.toBody(_farm);
    return await _run(() async {
      if (isNew) {
        final rec = await pb.collection('budgets').create(body: body);
        return Budget.fromRecord(rec);
      }
      final rec = await pb.collection('budgets').update(b.id, body: body);
      return Budget.fromRecord(rec);
    });
  }

  Future<void> deleteBudget(String id) async {
    await _run(() async {
      await pb.collection('budgets').delete(id);
    });
  }

  // ---------------- breeding ----------------
  Future<List<BreedingEvent>> listBreeding({String? sowPigId}) async {
    return await _run(() async {
      final res = await pb
          .collection('breeding_events')
          .getFullList(
            filter:
                'farm = "$_farm"${sowPigId == null ? '' : ' && sowPig = "$sowPigId"'}',
            sort: '-date',
          );
      return res.map(BreedingEvent.fromRecord).toList();
    });
  }

  Future<BreedingEvent> saveBreeding(
    BreedingEvent e,
    String sowPigId, {
    bool isNew = false,
  }) async {
    final body = e.toBody(_farm, sowPigId);
    return await _run(() async {
      if (isNew) {
        final rec = await pb.collection('breeding_events').create(body: body);
        return BreedingEvent.fromRecord(rec);
      }
      final rec = await pb
          .collection('breeding_events')
          .update(e.id, body: body);
      return BreedingEvent.fromRecord(rec);
    });
  }

  Future<void> deleteBreeding(String id) async {
    await _run(() async {
      await pb.collection('breeding_events').delete(id);
    });
  }

  // ---------------- sales ----------------
  Future<List<Sale>> listSales({String? pigId}) async {
    return await _run(() async {
      final res = await pb
          .collection('sales')
          .getFullList(
            filter:
                'farm = "$_farm"${pigId == null ? '' : ' && pig = "$pigId"'}',
            sort: '-date',
          );
      return res.map(Sale.fromRecord).toList();
    });
  }

  Future<Sale> saveSale(Sale s, String pigId, {bool isNew = false}) async {
    final body = s.toBody(_farm, pigId);
    return await _run(() async {
      if (isNew) {
        final rec = await pb.collection('sales').create(body: body);
        return Sale.fromRecord(rec);
      }
      final rec = await pb.collection('sales').update(s.id, body: body);
      return Sale.fromRecord(rec);
    });
  }

  Future<void> deleteSale(String id) async {
    await _run(() async {
      await pb.collection('sales').delete(id);
    });
  }

  // ---------------- health records ----------------
  Future<List<HealthEvent>> listHealth({String? pigId}) async {
    return await _run(() async {
      final res = await pb
          .collection('pig_health_events')
          .getFullList(
            filter:
                'farm = "$_farm"${pigId == null ? '' : ' && pig = "$pigId"'}',
            sort: '-date',
          );
      return res.map(HealthEvent.fromRecord).toList();
    });
  }

  Future<HealthEvent> saveHealth(
    HealthEvent h,
    String pigId, {
    bool isNew = false,
  }) async {
    final body = h.toBody(_farm)..['pig'] = pigId;
    return await _run(() async {
      HealthEvent saved;
      if (isNew) {
        final rec = await pb.collection('pig_health_events').create(body: body);
        saved = HealthEvent.fromRecord(rec);
      } else {
        final rec = await pb
            .collection('pig_health_events')
            .update(h.id, body: body);
        saved = HealthEvent.fromRecord(rec);
      }
      await _syncPigStatusForHealthEvent(saved, pigId);
      return saved;
    });
  }

  Future<void> _syncPigStatusForHealthEvent(
    HealthEvent event,
    String pigId,
  ) async {
    const sickEventTypes = {'injury', 'illness', 'surgery'};
    final eventType = event.eventType.trim().toLowerCase();
    final outcome = event.outcome.trim().toLowerCase();
    final recovered = outcome == 'recovered';
    final died = outcome == 'died';
    if (!recovered && !died && !sickEventTypes.contains(eventType)) return;

    final pig = await pb.collection('pigs').getOne(pigId);
    final currentStatus = pig.getStringValue('status');
    if (currentStatus == 'sold' || currentStatus == 'died') return;

    if (died) {
      await pb.collection('pigs').update(pigId, body: {'status': 'died'});
      return;
    }
    if (recovered) {
      if (currentStatus != 'sick') return;
      await pb.collection('pigs').update(pigId, body: {'status': 'active'});
      return;
    }
    if (currentStatus != 'active') return;
    await pb.collection('pigs').update(pigId, body: {'status': 'sick'});
  }

  Future<void> deleteHealth(String id) async {
    await _run(() async {
      await pb.collection('pig_health_events').delete(id);
    });
  }

  // ---------------- news & market prices ----------------
  bool get hasLocation => !_s.farmLocation.isEmpty;

  Future<List<NewsItem>> listNews({String? category}) async {
    return await _run(() async {
      final parts = <String>[];
      if (hasLocation) parts.add('locationKey = "${_s.farmLocation.key}"');
      if (category != null) parts.add('category = "$category"');
      final res = await pb
          .collection('news_items')
          .getFullList(
            filter: parts.isEmpty ? null : parts.join(' && '),
            sort: '-publishedDate,-created',
          );
      return res.map(NewsItem.fromRecord).toList();
    });
  }

  Future<List<MarketPrice>> listPrices({int limit = 200}) async {
    return await _run(() async {
      final res = await pb
          .collection('market_prices')
          .getList(
            page: 1,
            perPage: limit,
            filter: hasLocation
                ? '(locationKey = "${_s.farmLocation.key}" || scope = "national")'
                : null,
            sort: '-date',
          );
      return res.items.map(MarketPrice.fromRecord).toList();
    });
  }

  /// Triggers the backend Google-News refresh for this farm's location.
  /// Returns the backend summary map (addedNews, addedPrices, cached, ...).
  Future<Map<String, dynamic>> refreshNews({bool force = false}) async {
    return await _run(() async {
      final loc = _s.farmLocation;
      final res = await pb.send<dynamic>(
        '/api/agri/news/refresh',
        method: 'GET',
        query: {
          'region': loc.region,
          'province': loc.province,
          'city': loc.city,
          if (force) 'force': '1',
        },
      );
      return (res as Map).cast<String, dynamic>();
    });
  }

  Future<MarketPrice> savePrice(MarketPrice p) async {
    final loc = _s.farmLocation;
    return await _run(() async {
      final rec = await pb
          .collection('market_prices')
          .create(
            body: p.toBody(
              locationKey: loc.key,
              region: loc.region,
              province: loc.province,
              city: loc.city,
            ),
          );
      return MarketPrice.fromRecord(rec);
    });
  }

  // ---------------- admin (console-only accounts) ----------------

  /// Registers a new admin through the server-side `/api/agri/admins` route.
  /// Deliberately not `users.create`: an admin cannot set another user's
  /// password via the records API, and widening `users.listRule` to let
  /// admins list admins would expose every farmer's record. The route is
  /// admin-guarded server-side and runs with `$app`.
  Future<Map<String, dynamic>> createAdmin({
    required String email,
    required String password,
    String name = '',
  }) async {
    return await _run(() async {
      final res = await pb.send(
        '/api/agri/admins',
        method: 'POST',
        body: {'email': email, 'password': password, 'name': name},
      );
      final map = (res as Map).cast<String, dynamic>();
      if (map['success'] != true) {
        throw StateError(
          (map['message'] ?? 'Could not create admin.').toString(),
        );
      }
      return map;
    });
  }

  /// Lists the admin accounts plus a farmer count, from `/api/agri/admins`.
  Future<AdminDirectory> listAdmins() async {
    return await _run(() async {
      final res = await pb.send('/api/agri/admins', method: 'GET');
      final map = (res as Map).cast<String, dynamic>();
      if (map['success'] != true) {
        throw StateError((map['message'] ?? 'Admins only.').toString());
      }
      final raw = (map['admins'] as List? ?? const []);
      return AdminDirectory(
        admins: raw
            .map(
              (e) => AdminAccount(
                id: (e as Map)['id']?.toString() ?? '',
                email: e['email']?.toString() ?? '',
                created: e['created']?.toString() ?? '',
              ),
            )
            .toList(),
        farmerCount: (map['farmerCount'] as num?)?.toInt() ?? 0,
      );
    });
  }

  /// Admin-only directory of every registered account + registration counts.
  Future<AccountDirectory> listAccounts() async {
    return await _run(() async {
      final res = await pb.send('/api/agri/accounts', method: 'GET');
      final map = (res as Map).cast<String, dynamic>();
      if (map['success'] != true) {
        throw StateError((map['message'] ?? 'Admins only.').toString());
      }
      return AccountDirectory.fromJson(map);
    });
  }

  Future<void> setAccountStatus({
    required String userId,
    required String status,
    String reason = '',
  }) async {
    await _run(() async {
      final res = await pb.send(
        '/api/agri/admins/users/${Uri.encodeComponent(userId)}/status',
        method: 'POST',
        body: {'status': status, 'reason': reason},
      );
      final map = (res as Map).cast<String, dynamic>();
      if (map['success'] != true) {
        throw StateError(
          (map['message'] ?? 'Could not change status.').toString(),
        );
      }
    });
  }

  // ---------------- audit trail (admin read-only) ----------------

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
  }) async {
    return await _run(() async {
      final res = await pb.send(
        '/api/agri/audit-logs',
        method: 'GET',
        query: {
          'page': page.toString(),
          'perPage': perPage.toString(),
          if (action.isNotEmpty) 'action': action,
          if (resource.isNotEmpty) 'resource': resource,
          if (actor.isNotEmpty) 'actor': actor,
          if (outcome.isNotEmpty) 'outcome': outcome,
          if (search.isNotEmpty) 'search': search,
          if (since.isNotEmpty) 'since': since,
          if (until.isNotEmpty) 'until': until,
        },
      );
      final map = (res as Map).cast<String, dynamic>();
      if (map['success'] != true) {
        throw StateError((map['message'] ?? 'Admins only.').toString());
      }
      return AuditLogsResult.fromJson(map);
    });
  }

  Future<Uint8List> exportAuditLogs() async {
    final res = await _run(
      () => pb.send('/api/agri/audit-logs/export', method: 'GET'),
    );
    return Uint8List.fromList(utf8.encode(jsonEncode(res)));
  }

  // ---------------- admin backups + restore ----------------

  Future<List<AdminBackup>> listBackups() async {
    return await _run(() async {
      final res = await pb.send('/api/agri/backups', method: 'GET');
      final map = (res as Map).cast<String, dynamic>();
      if (map['success'] != true) {
        throw StateError((map['message'] ?? 'Admins only.').toString());
      }
      return (map['backups'] as List? ?? const [])
          .whereType<Map>()
          .map((b) => AdminBackup.fromJson(b.cast<String, dynamic>()))
          .toList();
    });
  }

  Future<AdminBackup> createBackup() async {
    // No `_run` retry: a lost response must not accidentally create a second
    // backup or replace an existing one.
    final res = await pb.send('/api/agri/backups', method: 'POST', body: {});
    final map = (res as Map).cast<String, dynamic>();
    if (map['success'] != true) {
      throw StateError(
        (map['message'] ?? 'Could not create backup.').toString(),
      );
    }
    final raw = map['backup'] as Map? ?? const {};
    return AdminBackup.fromJson(raw.cast<String, dynamic>());
  }

  Future<Uint8List> downloadBackup(String name) async {
    if (name.isEmpty ||
        name.contains('/') ||
        name.contains('\\') ||
        name.contains('..') ||
        !name.toLowerCase().endsWith('.zip')) {
      throw StateError('Invalid backup name.');
    }
    final url = pb.buildURL(
      '/api/agri/backups/${Uri.encodeComponent(name)}/download',
    );
    final response = await http
        .get(
          url,
          headers: {
            if (pb.authStore.isValid) 'Authorization': pb.authStore.token,
          },
        )
        .timeout(const Duration(minutes: 5));
    if (response.statusCode >= 400) {
      throw StateError('Could not download backup.');
    }
    return response.bodyBytes;
  }

  Future<void> restoreBackup({
    required String name,
    required String confirmation,
  }) async {
    if (name.isEmpty ||
        name.contains('/') ||
        name.contains('\\') ||
        name.contains('..') ||
        !name.toLowerCase().endsWith('.zip')) {
      throw StateError('Invalid backup name.');
    }
    // Full-instance irreversible restore; server also requires active admin +
    // confirmation + safety backup. Never `_run` retry this request.
    final res = await pb.send(
      '/api/agri/backups/${Uri.encodeComponent(name)}/restore',
      method: 'POST',
      body: {'confirmation': confirmation},
    );
    if (res is! Map || res['success'] != true) {
      throw StateError('Could not start restore.');
    }
  }

  static String toPbDateLocal(DateTime d) {
    final l = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final off = l.timeZoneOffset;
    final sign = off.isNegative ? '-' : '+';
    final h = off.inHours.abs();
    final m = (off.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)}T${two(l.hour)}:${two(l.minute)}:${two(l.second)}$sign${two(h)}:$m';
  }
}
