import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';

class DataMatrixPreviewCard extends StatelessWidget {
  const DataMatrixPreviewCard({super.key, required this.content});

  final String content;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          SizedBox(
            width: 200,
            height: 200,
            child: ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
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
            ),
          ),
          const SizedBox(height: 14),
          const Text('Generated from scanned content'),
        ],
      ),
    ),
  );
}
