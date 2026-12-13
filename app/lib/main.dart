import 'package:flutter/material.dart';

import 'app.dart';
import 'services/connectivity_service.dart';
import 'services/notifications.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await NotificationService.instance.init();
  } catch (e) {
    // ignore initialization errors on release builds
  }
  try {
    ConnectivityService.instance.init();
  } catch (e) {
    // ignore initialization errors on release builds
  }
  runApp(const AgriPlannerApp());
}
