import 'package:flutter/material.dart';
import 'package:pocketbase/pocketbase.dart';

import '../../core/app_session.dart';
import '../../core/format.dart';

import '../../models/admin_account.dart';
import '../../services/api.dart';
import '../../widgets/common.dart';
import 'audit_trail_section.dart';
import 'backups_section.dart';

/// Console-only landing screen for `admin` accounts.
///
/// Admins have no farm, so they never see the farm dashboard. This screen
/// replaces it: it lists the admin accounts and lets a signed-in admin
/// register another one via the server-side `/api/agri/admins` route.
class AdminConsoleScreen extends StatefulWidget {
  const AdminConsoleScreen({super.key});

  @override
  State<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends State<AdminConsoleScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();

  AdminDirectory _dir = const AdminDirectory();
  AccountDirectory _accounts = const AccountDirectory();
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final adminsFuture = Api.instance.listAdmins();
      final accountsFuture = Api.instance.listAccounts();
      final dir = await adminsFuture;
      final accounts = await accountsFuture;
      if (!mounted) return;
      setState(() {
        _dir = dir;
        _accounts = accounts;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _createAdmin() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (!email.contains('@')) {
      showAppSnack(context, 'Enter a valid email');
      return;
    }
    if (password.length < 8) {
      showAppSnack(context, 'Password must be at least 8 characters');
      return;
    }
    setState(() => _busy = true);
    try {
      await Api.instance.createAdmin(
        email: email,
        password: password,
        name: _name.text.trim(),
      );
      _email.clear();
      _password.clear();
      _name.clear();
      if (!mounted) return;
      showAppSnack(context, 'Admin account created');
      await _load();
    } on ClientException catch (e) {
      if (!mounted) return;
      final msg = e.response['message'] ?? '${e.originalError}';
      showAppSnack(context, 'Could not create admin: $msg');
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, 'Could not create admin: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _summaryTile({
    required String label,
    required int value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 8),
          Text(
            '$value',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  String _registeredAt(String raw) {
    final parsed = parsePbDate(raw);
    if (parsed != null) return fmtDate(parsed);
    return raw.isEmpty ? 'Registration date unavailable' : raw;
  }

  Widget _buildAccountsDashboard(ThemeData theme) {
    final accounts = _accounts.accounts;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Registered accounts dashboard',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh accounts',
                icon: const Icon(Icons.refresh),
                onPressed: _busy ? null : _load,
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (!_loading && _error == null)
            Text(
              '${_accounts.totalCount} total registered · '
              '${_accounts.farmerCount} hog farmers · '
              '${_accounts.adminCount} admins',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Text(
              'Could not load accounts: $_error',
              style: TextStyle(color: theme.colorScheme.error),
            )
          else ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _summaryTile(
                  label: 'Total registered',
                  value: _accounts.totalCount,
                  icon: Icons.groups_outlined,
                  color: Colors.green,
                ),
                _summaryTile(
                  label: 'Hog farmers',
                  value: _accounts.farmerCount,
                  icon: Icons.savings_outlined,
                  color: Colors.orange,
                ),
                _summaryTile(
                  label: 'Admins',
                  value: _accounts.adminCount,
                  icon: Icons.shield_outlined,
                  color: Colors.blue,
                ),
                _summaryTile(
                  label: 'Online',
                  value: _accounts.onlineCount,
                  icon: Icons.circle,
                  color: Colors.green,
                ),
                _summaryTile(
                  label: 'Offline',
                  value: _accounts.offlineCount,
                  icon: Icons.circle_outlined,
                  color: Colors.grey,
                ),
                _summaryTile(
                  label: 'Active',
                  value: _accounts.activeCount,
                  icon: Icons.check_circle_outline,
                  color: Colors.green,
                ),
                _summaryTile(
                  label: 'Inactive',
                  value: _accounts.inactiveCount,
                  icon: Icons.pause_circle_outline,
                  color: Colors.orange,
                ),
                _summaryTile(
                  label: 'Banned',
                  value: _accounts.bannedCount,
                  icon: Icons.block,
                  color: Colors.red,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (accounts.isEmpty)
              const Text('No registered accounts yet.')
            else
              ...accounts.map(
                (RegisteredAccount a) => Container(
                  margin: const EdgeInsets.only(top: 6),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      child: Icon(
                        a.isAdmin
                            ? Icons.shield_outlined
                            : Icons.person_outline,
                      ),
                    ),
                    title: Text(
                      a.name.isEmpty ? a.email : '${a.name} · ${a.email}',
                    ),
                    subtitle: Text(
                      [
                        a.isAdmin ? 'Admin' : 'Hog farmer',
                        a.online ? 'Online' : 'Offline',
                        if (a.accountStatus == 'banned')
                          'Banned'
                        else if (a.accountStatus == 'inactive')
                          'Inactive'
                        else
                          'Active',
                        if (a.lastLoginAt.isNotEmpty)
                          'Last login: ${_registeredAt(a.lastLoginAt)}',
                        if (a.lastSeenAt.isNotEmpty)
                          'Last seen: ${_registeredAt(a.lastSeenAt)}',
                        _registeredAt(a.created),
                        if (a.farmName.isNotEmpty) 'Farm: ${a.farmName}',
                        if (a.location.isNotEmpty) a.location,
                        if (a.verified) 'Verified',
                      ].join(' · '),
                    ),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Account actions',
                      enabled: !_busy,
                      onSelected: (status) => _setAccountStatus(a, status),
                      itemBuilder: (_) => [
                        if (a.accountStatus != 'active')
                          PopupMenuItem(
                            value: 'active',
                            child: Text(
                              a.accountStatus == 'banned'
                                  ? 'Unban + activate'
                                  : 'Reactivate',
                            ),
                          ),
                        if (a.accountStatus == 'active')
                          const PopupMenuItem(
                            value: 'inactive',
                            child: Text('Inactivate'),
                          ),
                        if (a.accountStatus != 'banned')
                          const PopupMenuItem(
                            value: 'banned',
                            child: Text('Ban'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<bool> _confirm(
    String title,
    String message,
    String confirmLabel,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _setAccountStatus(
    RegisteredAccount account,
    String status,
  ) async {
    if (_busy) return;
    if (status != 'active') {
      final verb = status == 'banned' ? 'Ban' : 'Inactivate';
      final ok = await _confirm(
        '$verb account?',
        status == 'banned'
            ? 'Ban ${account.email}? They cannot log in and current sessions are revoked. Another active admin must restore access.'
            : 'Inactivate ${account.email}? They cannot log in and current sessions are revoked. Login will require current-password verification + password change.',
        verb,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await Api.instance.setAccountStatus(userId: account.id, status: status);
      if (mounted) showAppSnack(context, 'Account status updated');
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          'Could not update account: check admin safeguards.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await AppSession.instance.logout();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Console'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: _signOut,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Signed in as admin',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AppSession.instance.user?.getStringValue('email') ?? '',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Admin accounts manage other admins. They do not own a '
                      'farm — hog farmer accounts are created from the sign-up '
                      'screen. Registered accounts + registration counts are '
                      'shown below.',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              _buildAccountsDashboard(theme),
              const SizedBox(height: 12),
              const BackupsSection(),
              const SizedBox(height: 12),
              const AuditTrailSection(),
              const SizedBox(height: 12),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Admin accounts',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Refresh',
                          icon: const Icon(Icons.refresh),
                          onPressed: _busy ? null : _load,
                        ),
                      ],
                    ),
                    // Only shown once the directory has actually loaded. This line used to be
                    // rendered unconditionally above the spinner, so while
                    // loading - and after any network failure - it asserted
                    // "0 admin(s) · 0 hog farmer(s)" as fact.
                    if (!_loading && _error == null)
                      Text(
                        '${_dir.admins.length} admins · '
                        '${_dir.farmerCount} hog farmers',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 12,
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_error != null)
                      Text(
                        'Could not load admins: $_error',
                        style: TextStyle(color: theme.colorScheme.error),
                      )
                    else if (_dir.admins.isEmpty)
                      const Text('No admin accounts yet.')
                    else
                      ..._dir.admins.map(
                        (AdminAccount a) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.shield_outlined),
                          title: Text(a.email),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Register a new admin',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: 'Name (optional)',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _password,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password (min 8 chars)',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy ? null : _createAdmin,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Create admin'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Only signed-in admins can reach this. The server rejects '
                      'anyone else, and a public sign-up can never claim the '
                      'admin role.',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
