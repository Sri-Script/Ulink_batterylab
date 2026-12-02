import 'package:flutter/material.dart';

class ScannedUcodeCard extends StatelessWidget {
  const ScannedUcodeCard({
    super.key,
    required this.content,
    required this.contentLabel,
    required this.onCopy,
  });

  final String content;
  final String contentLabel;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(contentLabel, style: theme.textTheme.labelLarge),
            const SizedBox(height: 12),
            SelectionArea(
              child: Text(
                content,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .5,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${content.characters.length} characters',
                  style: theme.textTheme.bodyMedium,
                ),
                const Spacer(),
                IconButton.filledTonal(
                  onPressed: onCopy,
                  tooltip: 'Copy scanned content',
                  icon: const Icon(Icons.copy_outlined),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
