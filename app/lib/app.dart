import 'package:flutter/material.dart';

import 'core/app_session.dart';
import 'core/l10n.dart';
import 'core/theme.dart';
import 'screens/admin/admin_console.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home_shell.dart';
import 'services/notifications.dart';

class AgriPlannerApp extends StatefulWidget {
  const AgriPlannerApp({super.key});

  @override
  State<AgriPlannerApp> createState() => _AgriPlannerAppState();
}

class _AgriPlannerAppState extends State<AgriPlannerApp> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    AppSession.instance.addListener(_onSession);
    // Never let session restore block the first frame: if the backend is
    // unreachable, time out and fall through to the login screen instead of
    // spinning forever.
    AppSession.instance
        .init()
        .timeout(
          const Duration(seconds: 10),
          onTimeout: () => AppSession.instance.markLoadFailed(),
        )
        .whenComplete(() {
          if (mounted) setState(() => _ready = true);
        });
    LocaleService.instance.addListener(_onLocale);
    LocaleService.instance.init();
  }

  void _onSession() {
    final session = AppSession.instance;
    if (session.authenticated) {
      NotificationService.instance.rescheduleAll();
    } else {
      // Signing out (or switching server) must clear the previous user's
      // alarms, otherwise a shared handset still announces the last farmer's
      // sow tags and feed names to whoever signs in next.
      NotificationService.instance.cancelAll();
    }
    if (mounted) setState(() {});
  }

  void _onLocale() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AppSession.instance.removeListener(_onSession);
    LocaleService.instance.removeListener(_onLocale);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: L10n.appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: LocaleService.instance.locale,
      supportedLocales: L10n.supported,
      localizationsDelegates: L10n.delegates,
      home: _ready
          ? (!AppSession.instance.authenticated
                ? const LoginScreen()
                // Admins are console-only and have no farm, so they get the
                // admin console instead of the farm dashboard.
                : AppSession.instance.isAdmin
                ? const AdminConsoleScreen()
                : const HomeShell())
          : const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}
