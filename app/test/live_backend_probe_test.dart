// Purpose: Regression tests for farmer login loads the real farm.
// Opt-in probe of the REAL backend. Skipped unless LIVE_BACKEND=1 is passed as
// a --dart-define, because it needs a running PocketBase and it writes records.
//
//   flutter test --dart-define=LIVE_BACKEND=1 \
//                --dart-define=LIVE_SERVER=http://127.0.0.1:8091
//
// Exercises the app's own Api/AppSession code paths against PocketBase
// instead of FakeApi/FakePocketBase, which is the gap unit tests cannot cover.
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/services/api.dart';

const _live = String.fromEnvironment('LIVE_BACKEND') == '1';
const _server = String.fromEnvironment(
  'LIVE_SERVER',
  defaultValue: 'http://127.0.0.1:8091',
);
// Credentials are passed at run time, never committed:
//   --dart-define=LIVE_EMAIL=... --dart-define=LIVE_PASSWORD=...
const _email = String.fromEnvironment(
  'LIVE_EMAIL',
  defaultValue: 'demo@agri.test',
);
const _password = String.fromEnvironment('LIVE_PASSWORD');
final _skip = !_live || _password.isEmpty;
// Admin probe credentials are also passed at run time:
//   --dart-define=LIVE_ADMIN_EMAIL=... --dart-define=LIVE_ADMIN_PASSWORD=...
const _adminEmail = String.fromEnvironment(
  'LIVE_ADMIN_EMAIL',
  defaultValue: 'owner@agri.test',
);
const _adminPassword = String.fromEnvironment('LIVE_ADMIN_PASSWORD');
final _skipAdmin = !_live || _adminPassword.isEmpty;

void main() {
  final server = _server;
  // Unique per run: a farmer cannot even look up another account to clean up
  // (users.listRule is `id = @request.auth.id`), so re-running with a fixed
  // email would collide. Leftovers are pruned manually via the superuser API.
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final farmerEmail = 'probe.farmer.$stamp@agri.test';
  final adminEmail = 'probe.admin.$stamp@agri.test';

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    Api.instance = Api();
    AppSession.instance.pb = PocketBase(server);
    AppSession.instance.serverUrl = server;
  });

  test('farmer login loads the real farm', () async {
    await AppSession.instance.login(_email, _password);
    final s = AppSession.instance;
    expect(s.authenticated, isTrue, reason: 'auth token should be valid');
    expect(s.isAdmin, isFalse);
    expect(s.farm, isNotNull, reason: 'farmer must resolve a farm');
    // ignore: avoid_print
    print(
      'PROBE farm="${s.farm?.getStringValue("name")}" '
      'region="${s.farmRegion}" city="${s.farmCity}"',
    );
  }, skip: _skip);

  test('every list endpoint returns real data for the farmer', () async {
    await AppSession.instance.login(_email, _password);
    final api = Api.instance;
    final results = <String, int>{};
    results['pigs'] = (await api.listPigs()).length;
    results['growth'] = (await api.listGrowthAll()).length;
    results['feeds'] = (await api.listFeeds()).length;
    results['expenses'] = (await api.listExpenses()).length;
    results['budgets'] = (await api.listBudgets()).length;
    results['breeding'] = (await api.listBreeding()).length;
    results['sales'] = (await api.listSales()).length;
    results['health'] = (await api.listHealth()).length;
    results['news'] = (await api.listNews()).length;
    results['prices'] = (await api.listPrices()).length;
    // ignore: avoid_print
    print('PROBE rows=$results');
    for (final e in results.entries) {
      expect(e.value, greaterThan(0), reason: '${e.key} returned no rows');
    }
  }, skip: _skip);

  test('new signup gets role=user and its own isolated farm', () async {
    final email = farmerEmail;
    // users.createRule is `@request.auth.id = ""` = "only while logged OUT".
    // A stale token from a previous test makes PocketBase deny the create, so
    // clear the auth store first to mirror the real app (register is reached
    // from the login screen, with no session).
    AppSession.instance.pb.authStore.clear();
    AppSession.instance.user = null;
    AppSession.instance.farm = null;
    await AppSession.instance.register(email, 'Probe!Pork#2026', 'Probe Farm');
    final s = AppSession.instance;
    expect(s.isAdmin, isFalse);
    expect(s.farm, isNotNull);
    expect(s.farm?.getStringValue('name'), 'Probe Farm');
    // The new account must not see the demo farm's records.
    expect(
      (await Api.instance.listPigs()),
      isEmpty,
      reason: 'tenant isolation broken: new account sees demo pigs',
    );
    // ignore: avoid_print
    print(
      'PROBE registered ${s.user?.getStringValue("email")} '
      'role="${s.user?.getStringValue("role")}"',
    );
  }, skip: !_live);

  test('admin login is farmless and admin routes work', () async {
    await AppSession.instance.login(_adminEmail, _adminPassword);
    final s = AppSession.instance;
    expect(s.isAdmin, isTrue, reason: 'role field should mark an admin');
    expect(s.farm, isNull, reason: 'admins are console-only and have no farm');
    final dir = await Api.instance.listAdmins();
    // ignore: avoid_print
    print(
      'PROBE admins=${dir.admins.map((a) => a.email).toList()} '
      'farmers=${dir.farmerCount}',
    );
    expect(dir.admins.length, greaterThanOrEqualTo(1));
  }, skip: _skipAdmin);

  test('a farmer cannot use the admin API', () async {
    await AppSession.instance.login(_email, _password);
    var blocked = false;
    try {
      await Api.instance.listAdmins();
    } catch (_) {
      blocked = true;
    }
    expect(blocked, isTrue, reason: 'farmer must not list admins');
  }, skip: _skip);

  test('an admin can register another admin over the real route', () async {
    await AppSession.instance.login(_adminEmail, _adminPassword);
    final email = adminEmail;
    await Api.instance.createAdmin(
      email: email,
      password: 'Probe!Admin#2026',
      name: 'Probe Admin',
    );
    final dir = await Api.instance.listAdmins();
    expect(dir.admins.any((a) => a.email == email), isTrue);

    // The freshly created admin must actually be able to sign in.
    await AppSession.instance.login(email, 'Probe!Admin#2026');
    expect(AppSession.instance.isAdmin, isTrue);
    expect(AppSession.instance.farm, isNull);
    // ignore: avoid_print
    print('PROBE created + signed in admin $email');
  }, skip: _skipAdmin);
}
