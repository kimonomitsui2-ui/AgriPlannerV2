import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/app_session.dart';
import '../../core/web_download.dart';
import '../../models/admin_backup.dart';
import '../../services/api.dart';
import '../../widgets/common.dart';

class BackupsSection extends StatefulWidget {
  const BackupsSection({super.key});

  @override
  State<BackupsSection> createState() => _BackupsSectionState();
}

class _BackupsSectionState extends State<BackupsSection> {
  List<AdminBackup> _backups = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final backups = await Api.instance.listBackups();
      if (!mounted) return;
      setState(() {
        _backups = backups;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load backups.';
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Api.instance.createBackup();
      if (mounted) showAppSnack(context, 'Backup created');
      await _load();
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not create backup.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download(AdminBackup backup) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await Api.instance.downloadBackup(backup.name);
      if (kIsWeb) {
        downloadBytesFile(
          Uint8List.fromList(bytes),
          backup.name,
          'application/zip',
        );
      } else {
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                bytes,
                name: backup.name,
                mimeType: 'application/zip',
              ),
            ],
            subject: backup.name,
          ),
        );
      }
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not download backup.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(AdminBackup backup) async {
    if (_busy) return;
    final confirmed = await _confirmRestore(backup.name);
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await Api.instance.restoreBackup(
        name: backup.name,
        confirmation: 'RESTORE',
      );
      if (mounted) {
        showAppSnack(
          context,
          'Restore started; verify server + backup contents.',
        );
        // Restore replaces accounts + session data; don't retain local auth.
        await _tryLogout();
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Could not start restore; safety backup was attempted first.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmRestore(String name) async {
    final controller = TextEditingController();
    var confirmed = false;
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('Restore full backup?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Restore "$name"?'),
                const SizedBox(height: 8),
                const Text(
                  'This replaces the ENTIRE instance: all farms, hogs, accounts, uploaded files, secrets, and audit logs; it can remove newer data. A current safety backup will be created first, but recovery is disruptive. Type RESTORE to confirm.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Type RESTORE'),
                  onChanged: (value) =>
                      setDialogState(() => confirmed = value == 'RESTORE'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: confirmed ? () => Navigator.pop(ctx, true) : null,
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                ),
                child: const Text('Restore full backup'),
              ),
            ],
          ),
        ),
      );
      return result == true;
    } finally {
      controller.clear();
      controller.dispose();
    }
  }

  Future<void> _tryLogout() async {
    try {
      await AppSession.instance.logout(reason: 'session_revoked');
    } catch (_) {}
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Backups + restore',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              IconButton(
                tooltip: 'Refresh backups',
                onPressed: _busy ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : _create,
                icon: const Icon(Icons.backup_outlined),
                label: const Text('Create backup'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Admin only. Full PocketBase backups include app data, uploaded files, accounts + secrets; protect + encrypt backup storage. Restore replaces the entire instance.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            )
          else if (_backups.isEmpty)
            const Text('No backups yet.')
          else
            ..._backups.map(
              (backup) => Container(
                margin: const EdgeInsets.only(top: 8),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.archive_outlined),
                  title: Text(
                    backup.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      _formatSize(backup.size),
                      if (backup.modified.isNotEmpty) backup.modified,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        tooltip: 'Download',
                        onPressed: _busy ? null : () => _download(backup),
                        icon: const Icon(Icons.download_outlined),
                      ),
                      IconButton(
                        tooltip: 'Restore',
                        onPressed: _busy ? null : () => _restore(backup),
                        icon: Icon(
                          Icons.restore,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
