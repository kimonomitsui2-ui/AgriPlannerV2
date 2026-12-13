import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Tracks whether the device currently has an internet connection.
///
/// On platforms without a connectivity plugin (e.g. widget tests), the
/// listeners are skipped silently and the service stays "online".
class ConnectivityService extends ChangeNotifier {
  ConnectivityService._();
  static final ConnectivityService instance = ConnectivityService._();

  bool _online = true;
  StreamSubscription<List<ConnectivityResult>>? _sub;

  bool get isOnline => _online;

  Future<void> init() async {
    try {
      await _bind();
    } catch (_) {}
  }

  Future<void> _bind() async {
    if (!kIsWeb) {
      final initial = await Connectivity().checkConnectivity();
      _online = initial.any((r) => r != ConnectivityResult.none);
    }
    _sub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online != _online) {
        _online = online;
        notifyListeners();
      }
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
