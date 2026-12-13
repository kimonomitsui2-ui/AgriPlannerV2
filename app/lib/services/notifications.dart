import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'api.dart';
import '../models/health_event.dart';

/// Local scheduling for farm reminders (farrowing, low feed, daily check-in).
///
/// Works fully offline (no server push needed on LAN). Schedules are rebuilt
/// every time the user signs in or changes the reminder settings.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _channelId = 'farm_reminders';
  static const _channelName = 'Farm reminders';
  static const _channelDesc =
      'Farrowing alerts, low-feed warnings and the daily farm check-in.';

  static const kEnabledKey = 'notif_enabled';
  static const kHourKey = 'notif_hour';
  static const kMinuteKey = 'notif_minute';

  static const _dailyId = 1;
  static const _farrowBaseId = 100;
  static const _healthBaseId = 3000;
  static const _testId = 999;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _tzReady = false;

  bool get ready => _ready;

  // Default MUST match the Settings switch, which reads
  // `?? true`. These disagreed: the UI showed reminders ON on a fresh install
  // while rescheduleAll() bailed out here and scheduled nothing at all.
  Future<bool> get _enabled async =>
      (await SharedPreferences.getInstance()).getBool(kEnabledKey) ?? true;

  Future<TimeOfDay> get _time async {
    final prefs = await SharedPreferences.getInstance();
    return TimeOfDay(
      hour: prefs.getInt(kHourKey) ?? 7,
      minute: prefs.getInt(kMinuteKey) ?? 0,
    );
  }

  NotificationDetails get _details => const NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// Initializes the plugin + requests Android 13+ runtime permission.
  Future<void> init() async {
    if (kIsWeb) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: androidInit,
          iOS: iosInit,
        ),
      );
      _ready = true;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission();
        } catch (_) {
          // permission prompt unavailable on this Android build
        }
      }
    } catch (e) {
      _ready = false;
    }
  }

  Future<void> _ensureTz() async {
    if (_tzReady) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Manila'));
    }
    _tzReady = true;
  }

  Future<void> showNow(String title, String body) async {
    if (!_ready) return;
    await _plugin.show(
      id: _testId,
      title: title,
      body: body,
      notificationDetails: _details,
    );
  }

  Future<void> _scheduleDaily(TimeOfDay time) async {
    await _ensureTz();
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    await _plugin.zonedSchedule(
      id: _dailyId,
      title: 'Daily farm check-in',
      body: 'Record growth, check feed stock and review your farm to-dos.',
      scheduledDate: scheduled,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  Future<void> _scheduleAt({
    required int id,
    required String title,
    required String body,
    required DateTime when,
  }) async {
    await _ensureTz();
    final local = tz.TZDateTime.from(when, tz.local);
    final now = tz.TZDateTime.now(tz.local);
    if (!local.isAfter(now)) return;
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: local,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  int _stableId(String seed, int base, int span) {
    var hash = 0;
    for (final code in seed.codeUnits) {
      hash = ((hash * 31) + code) & 0x7fffffff;
    }
    return base + (hash % span);
  }

  List<DateTime> _healthDueDates(HealthEvent h) {
    final outcome = h.outcome.trim().toLowerCase();
    if (outcome == 'died' || outcome == 'recovered') return const [];
    final schedule = h.schedule.trim().toLowerCase();
    final freq = h.frequencyPerMonth;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 90));

    DateTime atMorning(DateTime d) => DateTime(d.year, d.month, d.day, 8, 0);
    DateTime? nextInterval(int days) {
      if (days <= 0) return null;
      var d = DateTime(
        h.date.year,
        h.date.month,
        h.date.day,
      ).add(Duration(days: days));
      var guard = 0;
      while (!d.isAfter(start) && guard < 400) {
        d = d.add(Duration(days: days));
        guard++;
      }
      if (d.isAfter(end)) return null;
      return atMorning(d);
    }

    switch (schedule) {
      case 'weekly':
        final days = (freq != null && freq > 0)
            ? (30 / freq).round().clamp(5, 10)
            : 7;
        final d = nextInterval(days);
        return d == null ? const [] : [d];
      case 'monthly':
        final months = (freq != null && freq > 0)
            ? (1 / freq).round().clamp(1, 3)
            : 1;
        var d = DateTime(h.date.year, h.date.month + months, h.date.day, 8, 0);
        var guard = 0;
        while (!d.isAfter(start) && guard < 6) {
          d = DateTime(d.year, d.month + months, d.day, 8, 0);
          guard++;
        }
        return d.isAfter(end) ? const [] : [d];
      case 'prescribed_frequency':
      case 'actual_log':
        if (freq == null || freq <= 0) return const [];
        final days = (30 / freq).round().clamp(1, 30);
        final d = nextInterval(days);
        return d == null ? const [] : [d];
      case 'one_time_to_target':
      case 'unknown':
      default:
        return const [];
    }
  }

  /// Rebuilds all schedules from current farm data. Must be signed in.
  Future<void> rescheduleAll() async {
    if (!_ready) return;
    if (!await _enabled) return;
    final time = await _time;

    // Collect everything first, and only tear the old schedules down once the
    // replacement set has been built successfully. Cancelling up-front meant a
    // failed fetch (server down, no farm loaded) silently destroyed every
    // farrowing and low-feed alarm while the Settings toggle still read "on".
    var rebuilt = <Future<void> Function()>[];
    // The daily check-in MUST be part of the rebuilt set. Scheduling it before
    // the cancelAll() below wiped it and nothing put it back, so the daily
    // reminder silently stopped existing after any successful reschedule.
    rebuilt.add(() => _scheduleDaily(time));
    try {
      final api = Api.instance;
      // Feed inventory (stock tracking) has been removed, so there are no
      // low-feed alarms to schedule.
      final pigs = await api.listPigs(all: true);
      final byId = {for (final p in pigs) p.id: p};
      final breeding = await api.listBreeding();
      var j = 0;
      for (final e in breeding) {
        if (e.outcome == 'completed' || e.outcome == 'failed') continue;
        // A record id on the lock screen tells the farmer nothing; say the sow
        // is unlabelled instead of printing e.g. "8gd8d8yvprnq12w".
        final label = byId[e.sowPigId]?.tag ?? 'Unknown sow';
        final type = e.eventType.trim().toLowerCase();

        if (type == 'heat') {
          final whenDate = e.expectedDate ?? e.date;
          final when = DateTime(
            whenDate.year,
            whenDate.month,
            whenDate.day,
            8,
            0,
          );
          rebuilt.add(
            () => _scheduleAt(
              id: _farrowBaseId + j,
              title: 'Breeder heat reminder',
              body:
                  '$label is marked in heat. Check breeding schedule and readiness.',
              when: when,
            ),
          );
          j++;
          continue;
        }

        final expected = e.expectedDate ?? e.milestoneDate;
        if (expected == null) continue;
        if (!expected.isAfter(
          DateTime.now().subtract(const Duration(days: 1)),
        )) {
          continue;
        }
        final isFarrowing = type == 'mating';
        final isWeaning = type == 'farrowing';
        final title = isFarrowing
            ? 'Farrowing expected soon'
            : isWeaning
            ? 'Weaning due soon'
            : 'Breeding due soon';
        final body = isFarrowing
            ? 'Expected farrowing for $label is on ${expected.year}-${_pad(expected.month)}-${_pad(expected.day)}.'
            : isWeaning
            ? 'Weaning is due for $label on ${expected.year}-${_pad(expected.month)}-${_pad(expected.day)}.'
            : '$label has a breeding event due on ${expected.year}-${_pad(expected.month)}-${_pad(expected.day)}.';
        final id = _farrowBaseId + j;
        rebuilt.add(
          () => _scheduleAt(
            id: id,
            title: title,
            body: body,
            when: DateTime(
              expected.year,
              expected.month,
              expected.day - 1,
              8,
              0,
            ),
          ),
        );
        j++;
      }

      // Vaccination/health reminders: option 1 only (existing known schedule/date/frequency).
      final health = await api.listHealth();
      var h = 0;
      for (final event in health) {
        final dueDates = _healthDueDates(event);
        if (dueDates.isEmpty) continue;
        final pigLabel = byId[event.pigId]?.displayName ?? 'Your hog';
        final med = event.medication.trim().isEmpty
            ? event.eventType
            : event.medication.trim();
        for (final due in dueDates) {
          final id =
              _healthBaseId +
              _stableId('${event.id}|${due.toIso8601String()}|$h', 0, 50000);
          rebuilt.add(
            () => _scheduleAt(
              id: id,
              title: 'Health schedule reminder',
              body:
                  '$pigLabel: $med is due (${event.schedule.replaceAll('_', ' ')}).',
              when: due,
            ),
          );
          h++;
        }
      }
    } catch (_) {
      // Could not read farm data - keep the existing schedules rather than
      // cancelling them. They will be rebuilt on the next successful refresh.
      return;
    }

    await _plugin.cancelAll();
    for (final schedule in rebuilt) {
      await schedule();
    }
  }

  /// Cancels every scheduled reminder. Used when signing out so the next
  /// person to use the device does not receive the previous user's alerts.
  Future<void> cancelAll() async {
    if (!_ready) return;
    await _plugin.cancelAll();
  }

  Future<void> savePrefs({
    required bool enabled,
    required TimeOfDay time,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kEnabledKey, enabled);
    await prefs.setInt(kHourKey, time.hour);
    await prefs.setInt(kMinuteKey, time.minute);
    // Switching reminders OFF must actually clear what is already scheduled.
    // rescheduleAll() returns early when disabled, so without this the user's
    // existing daily check-in, farrowing alerts and low-feed warnings kept
    // firing after they had turned the feature off.
    if (!enabled) {
      await cancelAll();
      return;
    }
    await rescheduleAll();
  }

  String _pad(int n) => n.toString().padLeft(2, '0');
}
