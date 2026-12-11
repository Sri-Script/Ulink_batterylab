import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';

import 'scan_result_glass_card.dart';

class DataMatrixPreviewCard extends StatelessWidget {
  const DataMatrixPreviewCard({super.key, required this.content});

  final String content;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ScanResultGlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 200,
            height: 200,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: BarcodeWidget(
              barcode: Barcode.dataMatrix(),
              data: content,
              color: Colors.black,
              backgroundColor: Colors.white,
              drawText: false,
              errorBuilder: (_, __) => const Center(
                child: Icon(Icons.error_outline, color: Colors.black),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Generated from scanned content',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
