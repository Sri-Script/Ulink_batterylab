import 'package:flutter/material.dart';

class GatewayActionButton extends StatelessWidget {
  const GatewayActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.onBeforePressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Future<void> Function()? onBeforePressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: SizedBox(
      height: 52,
      child: OutlinedButton.icon(
        onPressed: onPressed == null
            ? null
            : () async {
                await onBeforePressed?.call();
                onPressed!();
              },
        icon: Icon(icon),
        label: Text(label),
      ),
    ),
  );
}
