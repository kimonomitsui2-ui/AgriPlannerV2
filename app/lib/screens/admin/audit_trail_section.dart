import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/web_download.dart';
import '../../models/audit_log.dart';
import '../../services/api.dart';
import '../../widgets/common.dart';

class AuditTrailSection extends StatefulWidget {
  const AuditTrailSection({super.key});

  @override
  State<AuditTrailSection> createState() => _AuditTrailSectionState();
}

class _AuditTrailSectionState extends State<AuditTrailSection> {
  AuditLogsResult _result = const AuditLogsResult();
  bool _loading = true;
  bool _busy = false;
  String? _error;
  int _page = 1;
  final int _perPage = 50;
  String _action = '';
  String _resource = '';
  String _actor = '';
  String _outcome = '';
  String _search = '';
  final _actionController = TextEditingController();
  final _resourceController = TextEditingController();
  final _actorController = TextEditingController();
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _actionController.dispose();
    _resourceController.dispose();
    _actorController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await Api.instance.listAuditLogs(
        page: _page,
        perPage: _perPage,
        action: _action.trim(),
        resource: _resource.trim(),
        actor: _actor.trim(),
        outcome: _outcome,
        search: _search.trim(),
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load audit logs.';
        _loading = false;
      });
    }
  }

  Future<void> _applyFilters() async {
    _page = 1;
    await _load();
  }

  Future<void> _downloadArchive() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await Api.instance.exportAuditLogs();
      final name =
          'agri_audit_archive_${DateTime.now().millisecondsSinceEpoch}.json';
      if (kIsWeb) {
        downloadBytesFile(
          Uint8List.fromList(bytes),
          name,
          'application/json;charset=utf-8',
        );
      } else {
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(bytes, name: name, mimeType: 'application/json'),
            ],
            subject: name,
          ),
        );
      }
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not export audit archive.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _created(String raw) {
    final parsed = parsePbDate(raw);
    return parsed == null
        ? raw
        : '${fmtDate(parsed)} ${parsed.toLocal().hour.toString().padLeft(2, '0')}:${parsed.toLocal().minute.toString().padLeft(2, '0')}';
  }

  String _value(Object? value) {
    if (value == null) return 'null';
    final text = value.toString();
    return text.length > 160 ? '${text.substring(0, 157)}...' : text;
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
                'Audit trail',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _downloadArchive,
                icon: const Icon(Icons.download_outlined),
                label: const Text('Archive'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Admin read-only. Append-only. Successful + failed admin/farm/hog + auth + backup events. Sanitized field names + only explicitly safe non-sensitive diffs; no passwords, tokens, session IDs, secrets, or private hog contents.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 180,
                child: TextField(
                  controller: _actionController,
                  onChanged: (v) => _action = v,
                  onSubmitted: (_) => _applyFilters(),
                  decoration: const InputDecoration(
                    labelText: 'Action',
                    isDense: true,
                  ),
                ),
              ),
              SizedBox(
                width: 160,
                child: TextField(
                  controller: _resourceController,
                  onChanged: (v) => _resource = v,
                  onSubmitted: (_) => _applyFilters(),
                  decoration: const InputDecoration(
                    labelText: 'Resource',
                    isDense: true,
                  ),
                ),
              ),
              SizedBox(
                width: 180,
                child: TextField(
                  controller: _actorController,
                  onChanged: (v) => _actor = v,
                  onSubmitted: (_) => _applyFilters(),
                  decoration: const InputDecoration(
                    labelText: 'Actor email / id',
                    isDense: true,
                  ),
                ),
              ),
              SizedBox(
                width: 190,
                child: DropdownButtonFormField<String>(
                  initialValue: _outcome.isEmpty ? '' : _outcome,
                  items: const [
                    DropdownMenuItem(
                      value: '',
                      child: Text('All', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'success',
                      child: Text('Success', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'failure',
                      child: Text('Failure', overflow: TextOverflow.ellipsis),
                    ),
                  ],
                  onChanged: (v) {
                    _outcome = v ?? '';
                    _applyFilters();
                  },
                  decoration: const InputDecoration(isDense: true),
                ),
              ),
              SizedBox(
                width: 200,
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => _search = v,
                  onSubmitted: (_) => _applyFilters(),
                  decoration: const InputDecoration(
                    labelText: 'Search safe fields',
                    isDense: true,
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: _applyFilters,
                child: const Text('Filter'),
              ),
              if (_action.isNotEmpty ||
                  _resource.isNotEmpty ||
                  _actor.isNotEmpty ||
                  _outcome.isNotEmpty ||
                  _search.isNotEmpty)
                TextButton(
                  onPressed: () {
                    _action = '';
                    _resource = '';
                    _actor = '';
                    _outcome = '';
                    _search = '';
                    _actionController.clear();
                    _resourceController.clear();
                    _actorController.clear();
                    _searchController.clear();
                    _applyFilters();
                  },
                  child: const Text('Clear'),
                ),
            ],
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
          else if (_result.logs.isEmpty)
            const Text('No audit events match.')
          else
            ..._result.logs.map(
              (log) => Container(
                margin: const EdgeInsets.only(top: 6),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  leading: Icon(
                    log.outcome == 'failure'
                        ? Icons.error_outline
                        : Icons.check_circle_outline,
                    color: log.outcome == 'failure' ? Colors.red : Colors.green,
                    size: 20,
                  ),
                  title: Text(
                    '${_created(log.created)} · ${log.actorEmail.isEmpty ? log.actorType : log.actorEmail} · ${log.action}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    [
                      log.resource,
                      if (log.resourceId.isNotEmpty) log.resourceId,
                      log.outcome,
                      if (log.failureReason.isNotEmpty) log.failureReason,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  children: [
                    if (log.changedFields.isNotEmpty)
                      Text(
                        'Changed fields: ${log.changedFields.join(', ')}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    if (log.diffs.isNotEmpty)
                      ...log.diffs.map(
                        (d) => Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${d.field}: ${_value(d.before)} → ${_value(d.after)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    if (log.farmId.isNotEmpty)
                      Text(
                        'Farm: ${log.farmId}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    if (log.requestId.isNotEmpty)
                      Text(
                        'Request: ${log.requestId}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '${_result.total} events · page ${_result.page}/${_result.totalPages}',
                style: const TextStyle(fontSize: 12),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Previous',
                onPressed: _page > 1
                    ? () {
                        _page--;
                        _load();
                      }
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: 'Next',
                onPressed: _page < _result.totalPages
                    ? () {
                        _page++;
                        _load();
                      }
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
