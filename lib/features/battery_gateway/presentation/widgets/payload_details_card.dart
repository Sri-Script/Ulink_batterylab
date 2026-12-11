import 'dart:convert';

import 'package:flutter/material.dart';

import 'scan_result_glass_card.dart';

class PayloadDetailsCard extends StatelessWidget {
  const PayloadDetailsCard({super.key, required this.content});

  final String content;

  @override
  Widget build(BuildContext context) {
    final bytes = utf8.encode(content);
    final hex = bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    final colors = Theme.of(context).colorScheme;
    return ScanResultGlassCard(
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.secondaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.info_outline, color: colors.onSecondaryContainer),
            ),
            title: Text(
              'Format: Data Matrix',
              style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              'A 2D matrix barcode used to encode device information in a compact area.',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Decoded data',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ),
          ExpansionTile(
            iconColor: colors.primary,
            collapsedIconColor: colors.onSurfaceVariant,
            leading: Icon(Icons.data_object_outlined, color: colors.primary),
            title: const Text('Decoded UTF-8 bytes'),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: SelectableText(hex),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
