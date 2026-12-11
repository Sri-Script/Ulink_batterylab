import 'dart:async';

import 'package:flutter/material.dart';

import '../services/vtm_nus_connection.dart';

/// A minimal UART terminal. It deliberately has no Ulink calibration controls.
class VtmTerminalScreen extends StatefulWidget {
  const VtmTerminalScreen({super.key, required this.connection, required this.name});

  final VtmNusConnection connection;
  final String name;

  @override
  State<VtmTerminalScreen> createState() => _VtmTerminalScreenState();
}

class _VtmTerminalScreenState extends State<VtmTerminalScreen> {
  final _input = TextEditingController();
  final _messages = <String>[];
  StreamSubscription<String>? _receivedSubscription;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _receivedSubscription = widget.connection.receivedText.listen((text) {
      if (mounted) setState(() => _messages.add(text));
    });
  }

  Future<void> _send() async {
    final text = _input.text;
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.connection.writeText(text);
      _input.clear();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _receivedSubscription?.cancel();
    _input.dispose();
    widget.connection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const consoleBackground = Color(0xff10111e);
    const consoleText = Color(0xfff4edff);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: Text('${widget.name} UART'),
      ),
      body: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          gradient: RadialGradient(
            center: const Alignment(-.45, -1.1),
            radius: 1.05,
            colors: [
              colors.primary.withValues(alpha: isDark ? .30 : .15),
              colors.surface,
            ],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, kToolbarHeight + 20, 16, 20),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Connected to Battery Mobile ESP. No Ulink commands are sent automatically.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (widget.connection.diagnostics.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SelectableText(
                      'Diagnostics: ${widget.connection.diagnostics}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: consoleBackground,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: .72),
                      ),
                    ),
                    child: ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: _messages.length,
                      itemBuilder: (_, index) => SelectableText(
                        _messages[index],
                        style: const TextStyle(
                          color: consoleText,
                          fontFamily: 'monospace',
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh.withValues(
                      alpha: isDark ? .82 : .94,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: .72),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _input,
                          enabled: !_sending,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            labelText: 'Send UART text',
                            isDense: true,
                            filled: true,
                            fillColor: colors.surface.withValues(alpha: .42),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _sending ? null : _send,
                        icon: const Icon(Icons.send_outlined, size: 18),
                        label: const Text('Send'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
