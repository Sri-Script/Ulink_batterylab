import 'package:flutter/material.dart';

import 'scanner_screen.dart';
import 'ulink_login_screen.dart';

class ArchitectureChoiceScreen extends StatelessWidget {
  const ArchitectureChoiceScreen({
    super.key,
    this.batteryMonitorBuilder,
    this.ulinkBuilder,
  });

  final WidgetBuilder? batteryMonitorBuilder;
  final WidgetBuilder? ulinkBuilder;

  void _open(BuildContext context, WidgetBuilder builder) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: builder));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          gradient: RadialGradient(
            center: const Alignment(-.55, -.85),
            radius: 1.15,
            colors: [
              colors.primary.withValues(alpha: isDark ? .30 : .15),
              colors.surface,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.primaryContainer.withValues(alpha: .72),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Icon(
                        Icons.account_tree_outlined,
                        size: 30,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Ulink BatteryLab',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Choose your workspace',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Battery Monitor and U-Link provisioning use separate device flows.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 32),
                    _WorkspaceAction(
                      icon: Icons.link_outlined,
                      title: 'Continue with U-Link',
                      subtitle: 'Provision and manage U-Link devices',
                      gradient: const [Color(0xffb83b78), Color(0xff7654c8)],
                      onTap: () => _open(
                        context,
                        ulinkBuilder ?? (_) => const UlinkLoginScreen(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _WorkspaceAction(
                      icon: Icons.battery_charging_full_outlined,
                      title: 'Continue with Battery Monitor',
                      subtitle: 'Scan, inspect, and calibrate batteries',
                      gradient: const [Color(0xff3854ba), Color(0xff6959c4)],
                      onTap: () => _open(
                        context,
                        batteryMonitorBuilder ?? (_) => const ScannerScreen(),
                      ),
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

class _WorkspaceAction extends StatelessWidget {
  const _WorkspaceAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.gradient,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: title,
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: Ink(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(colors: gradient),
            boxShadow: [
              BoxShadow(color: gradient.first.withValues(alpha: .24), blurRadius: 22, offset: const Offset(0, 10)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), shape: BoxShape.circle),
                child: Icon(icon, color: Colors.white),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: TextStyle(color: Colors.white.withValues(alpha: .82), height: 1.25)),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    ),
  );
}
