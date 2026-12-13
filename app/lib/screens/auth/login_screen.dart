import 'package:flutter/material.dart';
import 'package:pocketbase/pocketbase.dart';
// Server address is embedded/configured by AppSession for deployed builds.

import '../../core/app_session.dart';
import '../../core/ph_locations.dart';
import '../../widgets/common.dart';
import '../../widgets/hog_icon.dart';
import '../../widgets/ph_location_picker.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _serverUnreachable = false;

  @override
  void initState() {
    super.initState();
    AppSession.instance.addListener(_onSessionChange);
    _serverUnreachable = AppSession.instance.serverUnreachable;
  }

  void _onSessionChange() {
    if (!mounted) return;
    setState(() {
      _serverUnreachable = AppSession.instance.serverUnreachable;
    });
  }

  @override
  void dispose() {
    AppSession.instance.removeListener(_onSessionChange);
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _retryConnection() async {
    setState(() => _busy = true);
    try {
      final recovered = await AppSession.instance.ensureConnection();
      if (!mounted) return;
      if (recovered) {
        showAppSnack(context, 'Server connection restored.');
      } else {
        showAppSnack(
          context,
          'Cannot reach the server right now. Please check your internet connection or try again later.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      AppSession.instance.sessionConflictMessage = null;
      await AppSession.instance.login(_email.text.trim(), _password.text);
    } on PasswordChangeRequiredException {
      if (mounted) await _showPasswordChangeRequired();
    } on ClientException catch (e) {
      final msg = e.response['message'] ?? '${e.originalError}';
      if (mounted) showAppSnack(context, 'Login failed: $msg');
    } catch (e) {
      if (mounted) showAppSnack(context, 'Cannot reach server: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showPasswordChangeRequired() async {
    final email = _email.text.trim();
    final currentPassword = _password.text;
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _InactivePasswordChangeDialog(
        email: email,
        currentPassword: currentPassword,
      ),
    );
    if (mounted) _password.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: HogIcon(size: 64)),
                    const SizedBox(height: 12),
                    Text(
                      'Agri Planner',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            fontSize: 26,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Decision Support System for Hog Farm Management',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 16),
                    if (AppSession.instance.sessionConflictMessage != null)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.lock_outline,
                              color: Colors.red,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                AppSession.instance.sessionConflictMessage!,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.red,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_serverUnreachable)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.orange.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.cloud_off_outlined,
                                  color: Colors.orange,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Cannot reach the server right now.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.orange,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : _retryConnection,
                                icon: _busy
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.refresh, size: 18),
                                label: _busy
                                    ? const Text('Checking...')
                                    : const Text('Try again'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.orange,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 32),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                      validator: (v) => v != null && v.contains('@')
                          ? null
                          : 'Enter a valid email',
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _password,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      validator: (v) => v != null && v.isNotEmpty
                          ? null
                          : 'Enter your password',
                      onFieldSubmitted: (_) => _login(),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _login,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Sign in'),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const RegisterScreen(),
                              ),
                            ),
                      child: const Text('Create an account'),
                    ),
                    // Server address is embedded for deployed builds.
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InactivePasswordChangeDialog extends StatefulWidget {
  final String email;
  final String currentPassword;
  const _InactivePasswordChangeDialog({
    required this.email,
    required this.currentPassword,
  });

  @override
  State<_InactivePasswordChangeDialog> createState() =>
      _InactivePasswordChangeDialogState();
}

class _InactivePasswordChangeDialogState
    extends State<_InactivePasswordChangeDialog> {
  final _form = GlobalKey<FormState>();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _newPassword.clear();
    _confirmPassword.clear();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  void _clearAndPop(bool result) {
    _newPassword.clear();
    _confirmPassword.clear();
    if (mounted) Navigator.pop(context, result);
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AppSession.instance.reactivateInactive(
        email: widget.email,
        currentPassword: widget.currentPassword,
        newPassword: _newPassword.text,
        newPasswordConfirm: _confirmPassword.text,
      );
      await AppSession.instance.login(widget.email, _newPassword.text);
      if (mounted) _clearAndPop(true);
    } on ClientException catch (e) {
      final msg = e.response['message'] ?? 'Could not change password.';
      if (mounted) showAppSnack(context, 'Password change failed: $msg');
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Password change failed; check your current password + try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Confirm password + change password'),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'This inactive account requires your current password confirmation. Choose a new password; it must meet the unique + 8+ uppercase + number + special rules.',
              ),
              const SizedBox(height: 12),
              // Current password was verified by the login attempt; server
              // re-verifies it. It is not shown or editable here.
              TextFormField(
                controller: _newPassword,
                obscureText: true,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'New password'),
                validator: (value) {
                  final error = validateStrongPassword(value);
                  if (error != null) return error;
                  if (value == widget.currentPassword) {
                    return 'Choose a new password different from your current password';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmPassword,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm new password',
                ),
                validator: (value) => value == _newPassword.text
                    ? null
                    : 'Confirm password must match',
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 8),
              const Text(
                'Unique · 8+ chars · uppercase · number · special',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => _clearAndPop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Change password + sign in'),
        ),
      ],
    );
  }
}

String? validateStrongPassword(String? value) {
  final password = value ?? '';
  if (password.isEmpty) return 'Enter a password';
  if (password.length < 8) return 'At least 8 characters';
  if (!RegExp(r'[A-Z]').hasMatch(password)) {
    return 'Add at least one uppercase letter';
  }
  if (!RegExp(r'[0-9]').hasMatch(password)) {
    return 'Add at least one number';
  }
  if (!RegExp(r'[^A-Za-z0-9]').hasMatch(password)) {
    return 'Add at least one special character';
  }
  return null;
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _farmName = TextEditingController();
  PhLocation _location = const PhLocation();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _farmName.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    if (_location.city.isEmpty) {
      setState(() {});
      showAppSnack(context, 'Select your region, province and city');
      return;
    }
    setState(() => _busy = true);
    try {
      await AppSession.instance.register(
        _email.text.trim(),
        _password.text,
        _farmName.text.trim(),
        location: _location,
      );
      if (mounted) Navigator.pop(context);
    } on ClientException catch (e) {
      final msg = e.response['message'] ?? '${e.originalError}';
      if (mounted) showAppSnack(context, 'Registration failed: $msg');
    } catch (e) {
      if (mounted) showAppSnack(context, 'Cannot reach server: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _farmName,
                      decoration: const InputDecoration(
                        labelText: 'Farm name',
                        prefixIcon: Icon(Icons.home_work_outlined),
                      ),
                      validator: (v) => v != null && v.trim().isNotEmpty
                          ? null
                          : 'Enter a farm name',
                    ),
                    const SizedBox(height: 20),
                    FormField<PhLocation>(
                      initialValue: _location,
                      validator: (loc) => loc == null || loc.city.isEmpty
                          ? 'Select your region, province and city'
                          : null,
                      builder: (field) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Your location',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Used to localize market prices and disease alerts '
                            'in News & Trends.',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 8),
                          PhLocationPicker(
                            value: _location,
                            onChanged: (loc) {
                              setState(() => _location = loc);
                              field.didChange(loc);
                            },
                          ),
                          if (field.hasError)
                            Padding(
                              padding: const EdgeInsets.only(top: 8, left: 4),
                              child: Text(
                                field.errorText!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                      validator: (v) => v != null && v.contains('@')
                          ? null
                          : 'Enter a valid email',
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _password,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(Icons.lock_outline),
                        helperText:
                            'Unique · 8+ chars · uppercase · number · special',
                      ),
                      validator: validateStrongPassword,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _confirm,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Confirm password',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      validator: (v) =>
                          v == _password.text ? null : 'Passwords do not match',
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _register,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Create my account'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      child: const Text('Back to sign in'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
