import 'dart:convert';

import 'package:flutter/material.dart';

class PayloadDetailsCard extends StatelessWidget {
  const PayloadDetailsCard({super.key, required this.content});

  final String content;

  @override
  Widget build(BuildContext context) {
    final bytes = utf8.encode(content);
    final hex = bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Format: Data Matrix'),
            subtitle: const Text(
              'A 2D matrix barcode used to encode device information in a compact area.',
            ),
          ),
          const Divider(height: 1),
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
            leading: const Icon(Icons.data_object_outlined),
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
