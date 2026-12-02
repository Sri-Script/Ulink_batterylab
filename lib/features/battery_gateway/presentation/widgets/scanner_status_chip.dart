import 'package:flutter/material.dart';

enum GatewayScannerStatus {
  permissionRequired,
  permissionDenied,
  ready,
  focusing,
  scanning,
  codeDetected,
  connecting,
  connected,
  error,
  cameraUnavailable,
}

class ScannerStatusChip extends StatelessWidget {
  const ScannerStatusChip({
    super.key,
    required this.status,
    required this.message,
  });

  final GatewayScannerStatus status;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (status) {
      GatewayScannerStatus.permissionRequired => (
        Icons.camera_alt_outlined,
        scheme.primary,
      ),
      GatewayScannerStatus.permissionDenied => (
        Icons.block_outlined,
        scheme.error,
      ),
      GatewayScannerStatus.ready => (Icons.qr_code_2_outlined, scheme.primary),
      GatewayScannerStatus.focusing => (
        Icons.filter_center_focus,
        scheme.primary,
      ),
      GatewayScannerStatus.scanning => (
        Icons.center_focus_strong,
        scheme.primary,
      ),
      GatewayScannerStatus.codeDetected => (
        Icons.verified_outlined,
        scheme.primary,
      ),
      GatewayScannerStatus.connecting => (
        Icons.bluetooth_searching,
        scheme.primary,
      ),
      GatewayScannerStatus.connected => (
        Icons.check_circle_outline,
        Colors.greenAccent,
      ),
      GatewayScannerStatus.error => (Icons.error_outline, scheme.error),
      GatewayScannerStatus.cameraUnavailable => (
        Icons.no_photography_outlined,
        scheme.error,
      ),
    };

    return Semantics(
      liveRegion: true,
      label: 'Scanner status: $message',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: .94),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: color.withValues(alpha: .5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
