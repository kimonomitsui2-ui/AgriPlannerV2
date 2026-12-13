import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ph_locations.dart';
import '../services/network_discovery.dart';

class PasswordChangeRequiredException implements Exception {
  final String message;
  const PasswordChangeRequiredException([
    this.message = 'Password change required.',
  ]);
  @override
  String toString() => message;
}

class AppSession extends ChangeNotifier {
  AppSession._();
  static final AppSession instance = AppSession._();

  bool _passwordChangeRequired(ClientException e) {
    final response = e.response;
    final data = response['data'];
    final values = [
      response['code'],
      response['requiresPasswordChange'],
      if (data is Map) data['code'],
      if (data is Map) data['requiresPasswordChange'],
      response['message'],
    ];
    for (final value in values) {
      if (value == true) return true;
      final text = (value ?? '').toString().toLowerCase();
      if (text == 'password_change_required' ||
          text == 'requirespasswordchange' ||
          text.contains('password change required')) {
        return true;
      }
    }
    return false;
  }

  static const _kServerUrl = 'serverUrl';
  static const _kToken = 'token';
  static const _kUser = 'userJson';
  static const _kFarm = 'farmJson';
  static const _kSessionId = 'sessionId';
  static const _envServerUrl = String.fromEnvironment('DEFAULT_SERVER_URL');

  late PocketBase pb;
  String serverUrl = '';
  RecordModel? user;
  RecordModel? farm;
  String? sessionId;
  bool loaded = false;

  /// True when the last API call failed because the server was unreachable.
  /// Used by the UI to show a "Try again" connection button.
  bool serverUnreachable = false;

  /// Last known working server URL, so we can tell the user what changed.
  String? lastWorkingUrl;

  /// Set when this device is signed out because the account logged in elsewhere.
  String? sessionConflictMessage;

  /// Server-verified presence heartbeat; `activeSessionId` alone is not online.
  Timer? _presenceTimer;
  bool _presenceRequestInFlight = false;

  bool get authenticated => pb.authStore.isValid && user != null;

  /// True when the signed-in account has the `admin` role. Admins are
  /// console-only: they have no farm, so the app routes them to the admin
  /// console instead of the farm dashboard.
  bool get isAdmin =>
      authenticated && (user?.getStringValue('role') ?? '') == 'admin';

  String get farmRegion => farm?.getStringValue('region') ?? '';
  String get farmProvince => farm?.getStringValue('province') ?? '';
  String get farmCity => farm?.getStringValue('city') ?? '';

  PhLocation get farmLocation =>
      PhLocation(region: farmRegion, province: farmProvince, city: farmCity);

  String defaultServerUrl() {
    if (_envServerUrl.isNotEmpty) return _envServerUrl;
    if (kIsWeb) return Uri.base.origin;
    // Return loopback as a placeholder — LAN discovery will find the real
    // server on first launch (gateway .1, then own IP, then /24 subnet). A
    // dead compiled-in IP like 192.168.137.1 would fail before discovery runs.
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://127.0.0.1:8091';
    }
    return 'http://127.0.0.1:8091';
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();

    // A build compiled with DEFAULT_SERVER_URL is a deployed build: the
    // embedded public HTTPS URL always wins and LAN discovery is disabled.
    // This also overwrites any stale LAN URL left in the cache by an older
    // testing build.
    final hasEmbeddedUrl = _envServerUrl.isNotEmpty;

    // Use cached URL if present; otherwise use the compiled-in default.
    // LAN discovery runs off the startup path so init() never blocks — if a
    // server is found, we swap to its URL (see _tryDiscover).
    final cachedUrl = prefs.getString(_kServerUrl);
    if (hasEmbeddedUrl) {
      serverUrl = _envServerUrl;
      if (cachedUrl != _envServerUrl) {
        await prefs.setString(_kServerUrl, _envServerUrl);
      }
    } else if (cachedUrl != null && cachedUrl.isNotEmpty) {
      serverUrl = cachedUrl;
    } else {
      serverUrl = defaultServerUrl();
    }
    pb = PocketBase(serverUrl);

    // LAN discovery runs off the startup path so a slow or unreachable backend
    // never delays the first frame. It probes the gateway (.1) first, then the
    // device's own IP, then the rest of the /24 subnet. If a server is found,
    // swap to it. Never run it for deployed builds or web.
    if (!hasEmbeddedUrl && (cachedUrl == null || cachedUrl.isEmpty) && !kIsWeb) {
      unawaited(_tryDiscover(prefs));
    }

    final token = prefs.getString(_kToken);
    if (token != null && token.isNotEmpty) {
      pb.authStore.save(token, null);
      sessionId = prefs.getString(_kSessionId);
      final userJson = prefs.getString(_kUser);
      final farmJson = prefs.getString(_kFarm);
      if (userJson != null) {
        user = RecordModel.fromJson(
          jsonDecode(userJson) as Map<String, dynamic>,
        );
        if (farmJson != null) {
          farm = RecordModel.fromJson(
            jsonDecode(farmJson) as Map<String, dynamic>,
          );
        }
      }
      // A missing farm is NORMAL for an admin — they are console-only and own
      // none — so only go back to the server when we genuinely cannot render a
      // usable session from cache. Re-fetching for an admin would 404 on the
      // farm lookup and sign them out on every cold start.
      if (user == null || (!isAdmin && farm == null)) {
        await _refreshRecord();
      } else {
        // A usable cached session exists, but its access token still has to be
        // rotated: PocketBase tokens expire (~7 days) and this is the only
        // authRefresh() call site in the app, so without it a farmer is kicked
        // back to the login screen a week after signing in. Done off the
        // startup path so a slow or unreachable backend never delays the first
        // frame, and it never clears the cache on failure.
        unawaited(_refreshToken());
      }
    }
    if (authenticated) _startPresence();
    loaded = true;
    notifyListeners();
  }

  /// Retries LAN discovery — call this when the current server URL is
  /// unreachable (e.g. after moving to a different network). If a PocketBase
  /// server responds on /api/health, swaps to its URL and persists it.
  Future<bool> retryDiscovery() async {
    // Deployed builds use the embedded public URL; never replace it with a
    // LAN/loopback address discovered on the device's network.
    if (kIsWeb || _envServerUrl.isNotEmpty) return false;
    try {
      final discovered = await discoverPocketBaseServer().timeout(
        const Duration(seconds: 5),
        onTimeout: () => null,
      );
      if (discovered != null && discovered != serverUrl) {
        serverUrl = discovered;
        _replacePocketBasePreserveAuth(discovered);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_kServerUrl, discovered);
        notifyListeners();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  void _replacePocketBasePreserveAuth(String url) {
    final savedToken = pb.authStore.token;
    final savedRecord = pb.authStore.record;
    pb = PocketBase(url);
    if (savedToken.isNotEmpty) pb.authStore.save(savedToken, savedRecord);
  }

  /// Tries LAN discovery in the background. If a PocketBase server responds on
  /// /api/health, swaps to its URL and persists it. Runs after init() so it
  /// never blocks the first frame.
  Future<void> _tryDiscover(SharedPreferences prefs) async {
    if (_envServerUrl.isNotEmpty) return;
    try {
      final discovered = await discoverPocketBaseServer();
      if (discovered != null && discovered != serverUrl) {
        serverUrl = discovered;
        _replacePocketBasePreserveAuth(discovered);
        await prefs.setString(_kServerUrl, discovered);
        notifyListeners();
      }
    } catch (_) {}
  }

  /// Checks whether the current server is reachable by hitting /api/health.
  /// If not, runs LAN discovery to find a new server and swaps to it.
  /// Returns true if a working connection is available (either already or
  /// after discovery), false otherwise.
  Future<bool> ensureConnection() async {
    try {
      final health = await pb
          .send<dynamic>('/api/health', method: 'GET')
          .timeout(const Duration(seconds: 3));
      if (health != null) {
        serverUnreachable = false;
        notifyListeners();
        return true;
      }
    } catch (_) {
      // Fall through to discovery
    }
    if (kIsWeb || _envServerUrl.isNotEmpty) {
      // A deployed build cannot fall back to LAN discovery: the embedded
      // public URL is the only valid server.
      serverUnreachable = true;
      notifyListeners();
      return false;
    }
    return await retryDiscovery();
  }

  /// Rotates the access token for an already-cached session.
  Future<void> _refreshToken() async {
    try {
      final auth = await pb
          .collection('users')
          .authRefresh()
          .timeout(const Duration(seconds: 10));
      final record = auth.record;
      final ok = await _enforceSingleSession(record);
      if (!ok) return;
      user = record;
      await _persist();
    } catch (_) {
      // Offline or the token was rejected. The cached session stays; the next
      // cold start runs _refreshRecord(), which decides what to do.
    }
  }

  /// Re-reads the signed-in user (and, for farmers, their farm) from the
  /// server.
  ///
  /// Only a definitive rejection of the credentials ends the session. Being
  /// unable to reach the backend is an ordinary offline condition: the cached
  /// session stays valid so the app keeps working against local data instead of
  /// silently signing the user out.
  Future<void> _refreshRecord() async {
    try {
      final auth = await pb
          .collection('users')
          .authRefresh()
          .timeout(const Duration(seconds: 10));
      final record = auth.record;
      final ok = await _enforceSingleSession(record);
      if (!ok) return;

      // Read the role off the fresh record rather than the `isAdmin` getter,
      // which reads the possibly-stale `user` field.
      if (record.getStringValue('role') == 'admin') {
        // Admins own no farm; asking for one would 404 and end the session.
        user = record;
        farm = null;
      } else {
        final farmRes = await pb
            .collection('farms')
            .getFirstListItem('user.id = "${record.id}"')
            .timeout(const Duration(seconds: 10));
        // Assign only once the farm resolved. Setting `user` first and then
        // bailing on the fetch left `authenticated == true` with no farm,
        // which routes into a shell where every Api call throws.
        user = record;
        farm = farmRes;
      }
      await _persist();
    } on TimeoutException {
      // Backend unreachable - keep the cached session.
    } on ClientException catch (e) {
      // statusCode 0 means the request never reached the server.
      if (e.statusCode == 0) return;
      await logout();
    } catch (_) {
      await logout();
    }
  }

  /// Called when [init] exceeds its startup budget. Marks the session loaded
  /// with no credentials so the UI can proceed to the login screen.
  void markLoadFailed() {
    loaded = true;
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    sessionConflictMessage = null;
    dynamic auth;
    try {
      auth = await pb.collection('users').authWithPassword(email, password);
    } on ClientException catch (e) {
      if (_passwordChangeRequired(e)) throw PasswordChangeRequiredException();
      rethrow;
    }
    try {
      var record = auth.record;
      // Claim this login as the only active session for the account.
      // The server stores activeSessionId; any other device with an older
      // session id will be signed out on its next refresh/check.
      await _claimSession(record);
      record = user ?? record;

      RecordModel? resolvedFarm;
      // Admins are console-only and have no farm, so skip the farm lookup for
      // them - getFirstListItem would 404 and fail the whole login.
      if (record.getStringValue('role') != 'admin') {
        resolvedFarm = await pb
            .collection('farms')
            .getFirstListItem('user.id = "${record.id}"');
      }
      // Assign only once everything resolved. Setting `user` before the farm
      // lookup left a half-authenticated session behind whenever the lookup
      // threw: `authenticated` was true with no farm, so a later rebuild routed
      // into the shell where every Api call throws "No farm loaded".
      user = record;
      farm = resolvedFarm;
    } catch (_) {
      await logout();
      rethrow;
    }
    await _persist();
    notifyListeners();
  }

  Future<void> reactivateInactive({
    required String email,
    required String currentPassword,
    required String newPassword,
    required String newPasswordConfirm,
  }) async {
    final res = await pb.send<dynamic>(
      '/api/agri/auth/reactivate-inactive',
      method: 'POST',
      body: {
        'email': email.trim(),
        'currentPassword': currentPassword,
        'newPassword': newPassword,
        'newPasswordConfirm': newPasswordConfirm,
      },
    );
    if (res is! Map || res['success'] != true) {
      throw StateError('Could not change password.');
    }
  }

  /// Public self-registration. Always creates a plain `user` (hog farmer)
  /// with its own farm - never an admin. The backend hook independently
  /// forces role="user" and rejects any attempt to pass one.
  Future<void> register(
    String email,
    String password,
    String farmName, {
    PhLocation location = const PhLocation(),
  }) async {
    sessionConflictMessage = null;
    await pb
        .collection('users')
        .create(
          body: {
            'email': email,
            'password': password,
            'passwordConfirm': password,
            'role': 'user',
          },
        );
    final auth = await pb.collection('users').authWithPassword(email, password);
    user = auth.record;
    await _claimSession(user!);
    final created = await pb
        .collection('farms')
        .create(
          body: {
            'user': user!.id,
            'name': farmName,
            'location': location.label,
            'region': location.region,
            'province': location.province,
            'city': location.city,
            'currency': 'PHP',
          },
        );
    farm = created;
    await _persist();
    notifyListeners();
  }

  /// Updates the farm's market/disease watch location and persists it.
  Future<void> updateFarmLocation(PhLocation location) async {
    final current = farm;
    if (current == null) {
      throw StateError('No farm loaded. Please sign in again.');
    }
    final updated = await pb
        .collection('farms')
        .update(
          current.id,
          body: {
            'location': location.label,
            'region': location.region,
            'province': location.province,
            'city': location.city,
          },
        );
    farm = updated;
    await _persist();
    notifyListeners();
  }

  Future<void> _notifyServerLogout(String reason) async {
    if (pb.authStore.token.isEmpty) return;
    final sid = sessionId;
    try {
      await pb
          .send<dynamic>(
            '/api/agri/presence/logout',
            method: 'POST',
            body: {'sessionId': sid ?? '', 'reason': reason},
          )
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Local logout must still succeed; server presence expires after TTL.
    }
  }

  Future<void> logout({
    bool clearConflict = true,
    String reason = 'explicit',
  }) async {
    _stopPresence();
    await _notifyServerLogout(reason);
    pb.authStore.clear();
    user = null;
    farm = null;
    sessionId = null;
    if (clearConflict) sessionConflictMessage = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
    await prefs.remove(_kUser);
    await prefs.remove(_kFarm);
    await prefs.remove(_kSessionId);
    notifyListeners();
  }

  Future<void> setServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrl, url);
    pb = PocketBase(url);
    serverUrl = url;
    await logout();
  }

  String _newSessionId() {
    final r = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(32, (_) => chars[r.nextInt(chars.length)]).join();
  }

  void _startPresence() {
    if (!authenticated) return;
    _presenceTimer?.cancel();
    _presenceTimer = null;
    unawaited(_sendPresenceHeartbeat());
    _presenceTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => unawaited(_sendPresenceHeartbeat()),
    );
  }

  void _stopPresence() {
    _presenceTimer?.cancel();
    _presenceTimer = null;
  }

  @visibleForTesting
  void debugStopPresenceTimers() => _stopPresence();

  String _clientExceptionCode(ClientException e) {
    final data = e.response['data'];
    final candidates = [
      e.response['code'],
      e.response['reason'],
      if (data is Map) data['code'],
      if (data is Map) data['reason'],
      if (data is Map) data['error'],
    ];
    for (final value in candidates) {
      final code = (value ?? '').toString().trim();
      if (code.isNotEmpty) return code;
    }
    return '';
  }

  Future<void> _sendPresenceHeartbeat() async {
    if (!authenticated || _presenceRequestInFlight) return;
    final sid = sessionId;
    if (sid == null || sid.isEmpty) return;
    _presenceRequestInFlight = true;
    try {
      await pb
          .send<dynamic>(
            '/api/agri/presence/heartbeat',
            method: 'POST',
            body: {'sessionId': sid},
          )
          .timeout(const Duration(seconds: 8));
    } on ClientException catch (e) {
      if (e.statusCode == 0) return; // offline is not session revocation
      final code = _clientExceptionCode(e);
      final sessionConflict = code == 'session_conflict';
      final revoked =
          code == 'account_banned' ||
          code == 'account_inactive' ||
          code == 'session_revoked' ||
          code == 'account_revoked' ||
          e.statusCode == 401 ||
          e.statusCode == 403;
      if (sessionConflict) {
        sessionConflictMessage = 'This account was signed in on another device. Please sign in again.';
        await logout(clearConflict: false, reason: 'session_conflict');
      } else if (revoked) {
        sessionConflictMessage = 'Your session was revoked. Please sign in.';
        await logout(reason: 'session_revoked');
      } else {
        // Definitive HTTP rejection (not offline): stop retrying heartbeat
        // until next login/claim restarts it. No revocation is invented.
        _stopPresence();
      }
    } on TimeoutException {
      // Offline/pending heartbeat is not proof of another session or revocation.
    } finally {
      _presenceRequestInFlight = false;
    }
  }

  Future<void> _claimSession(RecordModel record) async {
    final sid = _newSessionId();
    try {
      final updated = await pb
          .collection('users')
          .update(record.id, body: {'activeSessionId': sid})
          .timeout(const Duration(seconds: 10));
      sessionId = sid;
      user = updated;
    } catch (_) {
      // If the backend doesn't have activeSessionId yet (migration not applied),
      // keep login working; single-device enforcement will activate once the
      // field exists.
      sessionId = sid;
      user = record;
    }
    _startPresence();
  }

  Future<bool> _enforceSingleSession(RecordModel record) async {
    final serverSid = record.getStringValue('activeSessionId');
    if (serverSid.isEmpty) return true; // legacy account / field not set yet
    final localSid = sessionId;
    if (localSid == null || localSid.isEmpty || localSid != serverSid) {
      sessionConflictMessage =
          'This account was signed in on another device. Please sign in again.';
      await logout(clearConflict: false, reason: 'session_conflict');
      return false;
    }
    return true;
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    if (serverUrl.isNotEmpty) await prefs.setString(_kServerUrl, serverUrl);
    await prefs.setString(_kToken, pb.authStore.token);
    await prefs.setString(_kUser, jsonEncode(user!.toJson()));
    if (sessionId != null && sessionId!.isNotEmpty) {
      await prefs.setString(_kSessionId, sessionId!);
    } else {
      await prefs.remove(_kSessionId);
    }
    // Admins are console-only and have no farm, so this key is simply absent
    // for them rather than holding a null.
    if (farm != null) {
      await prefs.setString(_kFarm, jsonEncode(farm!.toJson()));
    } else {
      await prefs.remove(_kFarm);
    }
  }
}
