import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_session.dart';
import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/ph_locations.dart';
import '../../services/notifications.dart';
import '../../widgets/common.dart';
import '../../widgets/ph_location_picker.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late PhLocation _location;
  bool _savingLocation = false;
  bool _notifEnabled = true;
  TimeOfDay _notifTime = const TimeOfDay(hour: 7, minute: 0);

  @override
  void initState() {
    super.initState();
    _location = AppSession.instance.farmLocation;
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _notifEnabled = prefs.getBool(NotificationService.kEnabledKey) ?? true;
        _notifTime = TimeOfDay(
          hour: prefs.getInt(NotificationService.kHourKey) ?? 7,
          minute: prefs.getInt(NotificationService.kMinuteKey) ?? 0,
        );
      });
    });
  }

  Future<void> _saveLocation() async {
    setState(() => _savingLocation = true);
    try {
      await AppSession.instance.updateFarmLocation(_location);
      if (!mounted) return;
      showAppSnack(context, 'Location saved.');
    } catch (e) {
      if (mounted) showAppSnack(context, 'Failed to save location: $e');
    } finally {
      if (mounted) setState(() => _savingLocation = false);
    }
  }

  Future<void> _saveNotifPrefs() async {
    try {
      await NotificationService.instance.savePrefs(
        enabled: _notifEnabled,
        time: _notifTime,
      );
    } catch (e) {
      if (mounted) showAppSnack(context, 'Failed to update reminders: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSession.instance;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.tr(context, 'settings'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Farm location',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'Used to localize market prices and disease alerts in '
                  'News & Trends.',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                ),
                const SizedBox(height: 12),
                PhLocationPicker(
                  value: _location,
                  onChanged: (loc) => setState(() => _location = loc),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _savingLocation ? null : _saveLocation,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save location'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  L10n.tr(context, 'language'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'Switches the app language. Not all screens are translated '
                  'yet — untranslated text stays in English.',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const ValueKey('languageDropdown'),
                  initialValue: LocaleService.instance.locale.languageCode,
                  decoration: const InputDecoration(
                    labelText: 'Language',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final l in L10n.supported)
                      DropdownMenuItem(
                        value: l.languageCode,
                        child: Text(L10n.labelFor(l)),
                      ),
                  ],
                  onChanged: (code) async {
                    if (code == null || !mounted) return;
                    final target = Locale(code);
                    if (target == LocaleService.instance.locale) return;
                    await LocaleService.instance.set(target);
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  L10n.tr(context, 'remindersTitle'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'Farrowing alerts, low-feed warnings and a daily farm '
                  'check-in. Reminders are scheduled on this device and '
                  'work offline.',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(L10n.tr(context, 'enableReminders')),
                  value: _notifEnabled,
                  onChanged: (v) {
                    setState(() => _notifEnabled = v);
                    _saveNotifPrefs();
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(L10n.tr(context, 'dailyCheckin')),
                  trailing: Text(
                    '${_notifTime.hour.toString().padLeft(2, '0')}:${_notifTime.minute.toString().padLeft(2, '0')}',
                    style: const TextStyle(fontSize: 16),
                  ),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: _notifTime,
                    );
                    if (picked == null) return;
                    setState(() => _notifTime = picked);
                    _saveNotifPrefs();
                  },
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _notifEnabled
                        ? () => NotificationService.instance.showNow(
                            'Agri Planner',
                            'Test reminder — reminders are on.',
                          )
                        : null,
                    icon: const Icon(
                      Icons.notifications_active_outlined,
                      size: 18,
                    ),
                    label: Text(L10n.tr(context, 'sendTestReminder')),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.system_update_alt,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Update',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Download the latest APK from GitHub. Installing an app '
                  'update never changes the server or your farm data.',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: _openUpdatePage,
                      icon: const Icon(Icons.system_update_alt),
                      label: const Text('Get update'),
                    ),
                    TextButton(
                      onPressed: _showUpdateInstructions,
                      child: const Text('How to update'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Account',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                LabelValue('Farm', s.farm?.getStringValue('name') ?? '—'),
                LabelValue('Email', s.user?.getStringValue('email') ?? '—'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () async {
              await AppSession.instance.logout();
            },
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'Mobile-based Agri Planner v1.2.2',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openUpdatePage() async {
    final uri = Uri.parse(kUpdateUrl);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      showAppSnack(context, 'Could not open $kUpdateUrl');
    }
  }

  Future<void> _showUpdateInstructions() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update from GitHub'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '1. Open the GitHub releases page and download the newest APK.',
              ),
              SizedBox(height: 8),
              Text(
                '2. Install it over the current app. Your login stays and the '
                'farm data remains on the server.',
              ),
              SizedBox(height: 8),
              Text(
                '3. An APK update never changes the backend or database; those '
                'are updated separately.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _openUpdatePage();
            },
            child: const Text('Open GitHub'),
          ),
        ],
      ),
    );
  }
}
