import 'package:flutter/material.dart';

import '../services/ulink_api_repository.dart';
import '../services/ulink_login_preferences.dart';
import 'api_ulink_dashboard_screen.dart';

class UlinkLoginScreen extends StatefulWidget {
  const UlinkLoginScreen({super.key, this.repository, this.loginPreferences});
  final UlinkApiRepository? repository;
  final UlinkLoginPreferences? loginPreferences;
  @override
  State<UlinkLoginScreen> createState() => _UlinkLoginScreenState();
}

class _UlinkLoginScreenState extends State<UlinkLoginScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  late final UlinkApiRepository _repository = widget.repository ?? UlinkApiRepository();
  late final UlinkLoginPreferences _preferences = widget.loginPreferences ?? SharedPreferencesUlinkLoginPreferences();

  @override
  void initState() { super.initState(); _restoreUsername(); }
  Future<void> _restoreUsername() async { try { final username = await _preferences.readUsername(); if (mounted && username != null) setState(() => _username.text = username); } catch (_) {} }

  Future<void> _submit() async {
    final username = _username.text.trim();
    final password = _password.text;
    if (username.isEmpty || password.isEmpty) { _message('Enter a username and password.'); return; }
    setState(() => _submitting = true);
    try {
      final login = await _repository.login(username: username, password: password);
      try { await _preferences.saveUsername(username); } catch (_) {}
      if (!mounted) return;
      final destination = login.session.userRole == 'SI'
          ? ApiSiDashboardScreen(login: login, repository: _repository, loginPreferences: _preferences)
          : ApiCompanyAdminDashboardScreen(login: login, repository: _repository, loginPreferences: _preferences);
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => destination));
    } on UlinkApiException catch (error) {
      if (mounted) _message(_userMessage(error));
    } on FormatException {
      if (mounted) _message('The service returned an invalid session. Please sign in again.');
    } catch (_) {
      if (mounted) _message('The service is unavailable. Please try again.');
    } finally { if (mounted) setState(() => _submitting = false); }
  }
  String _userMessage(UlinkApiException error) => switch (error.statusCode) { 401 || 403 => 'Invalid username or password.', 429 => 'Too many attempts. Please wait and try again.', _ => error.message };
  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), backgroundColor: Theme.of(context).colorScheme.error, behavior: SnackBarBehavior.floating));
  @override void dispose() { _username.dispose(); _password.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          filled: true,
          fillColor: colors.surfaceContainerHigh.withValues(
            alpha: isDark ? .84 : .95,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: colors.outlineVariant),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: colors.outlineVariant),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: colors.primary, width: 1.5),
          ),
        ),
      ),
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          title: const Text('U-Link sign in'),
        ),
        body: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface,
            gradient: RadialGradient(
              center: const Alignment(-.48, -1.08),
              radius: 1.08,
              colors: [
                const Color(0xFFFF7BAA).withValues(alpha: isDark ? .24 : .13),
                const Color(0xFF8955D9).withValues(alpha: isDark ? .22 : .10),
                colors.surface,
              ],
              stops: const [0, .4, 1],
            ),
          ),
          child: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, kToolbarHeight + 22, 20, 28),
              children: [
                const _UlinkAuthHero(),
                const SizedBox(height: 16),
                _GlassCredentialCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _username,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Username',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: _obscurePassword,
                        onSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: Padding(
                            padding: const EdgeInsets.all(4),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.primary.withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: IconButton(
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                tooltip: _obscurePassword
                                    ? 'Show password'
                                    : 'Hide password',
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _GradientSignInButton(
                  onPressed: _submitting ? null : _submit,
                  label: _submitting ? 'Signing in...' : 'Sign in',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UlinkAuthHero extends StatelessWidget {
  const _UlinkAuthHero();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh.withValues(alpha: .84),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.primary.withValues(alpha: .28)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.shield_outlined, color: colors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Sign in to view your U-Link hierarchy.',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassCredentialCard extends StatelessWidget {
  const _GlassCredentialCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh.withValues(alpha: isDark ? .84 : .95),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .72)),
      ),
      child: child,
    );
  }
}

class _GradientSignInButton extends StatelessWidget {
  const _GradientSignInButton({required this.onPressed, required this.label});

  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: enabled ? null : colors.surfaceContainerHighest,
          gradient: enabled
              ? const LinearGradient(
                  colors: [Color(0xFFCA5B9C), Color(0xFF7650BB)],
                )
              : null,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(22),
            child: SizedBox(
              height: 48,
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    color: enabled ? Colors.white : colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
