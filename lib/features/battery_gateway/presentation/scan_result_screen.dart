import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../config/device_contract.dart';
import 'widgets/data_matrix_preview_card.dart';
import 'widgets/payload_details_card.dart';
import 'widgets/scan_result_action_buttons.dart';
import 'widgets/scanned_ucode_card.dart';

enum ScanResultExit { scanAgain }

class ScanResultScreen extends StatelessWidget {
  const ScanResultScreen({super.key, required this.content});

  final String content;

  Future<void> _copyContent(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: content));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Content copied to clipboard.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Content')),
      body: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          gradient: RadialGradient(
            center: const Alignment(-.6, -1.05),
            radius: 1.15,
            colors: [
              colors.primary.withValues(alpha: isDark ? .27 : .12),
              colors.surface,
            ],
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'SCAN COMPLETE',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.15,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Data Matrix content',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                ScannedUcodeCard(
                  content: content,
                  contentLabel:
                      DeviceContract.serialPattern.hasMatch(content.toUpperCase())
                      ? 'UCode'
                      : 'Scanned content',
                  onCopy: () => _copyContent(context),
                ),
                const SizedBox(height: 16),
                DataMatrixPreviewCard(content: content),
                const SizedBox(height: 16),
                PayloadDetailsCard(content: content),
                const SizedBox(height: 24),
                ScanResultActionButtons(
                  onScanAgain: () =>
                      Navigator.of(context).pop(ScanResultExit.scanAgain),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
