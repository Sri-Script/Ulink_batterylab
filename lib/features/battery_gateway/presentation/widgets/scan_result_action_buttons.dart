import 'package:flutter/material.dart';

class ScanResultActionButtons extends StatelessWidget {
  const ScanResultActionButtons({super.key, required this.onScanAgain});

  final VoidCallback onScanAgain;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 52,
        child: FilledButton.icon(
          onPressed: onScanAgain,
          icon: const Icon(Icons.qr_code_scanner_outlined),
          label: const Text('Scan Again'),
        ),
      ),
    ],
  );
}
