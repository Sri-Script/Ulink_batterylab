import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../config/device_contract.dart';
import '../models/calibration_log_entry.dart';
import '../services/calibration_certificate_data.dart';
import '../services/calibration_certificate_pdf.dart';
import '../widgets/signature_capture_dialog.dart';

class CertificateAuthorization {
  const CertificateAuthorization(this.issuerName, this.signaturePng);
  final String issuerName;
  final Uint8List signaturePng;
}

/// Material 3 data-entry screen for one already-verified voltage calibration.
class CalibrationCertificateScreen extends StatefulWidget {
  const CalibrationCertificateScreen({
    super.key,
    required this.record,
    required this.nodeRole,
    this.initialIssuerName,
    this.initialSignaturePng,
  });

  final CalibrationLogEntry record;
  final String nodeRole;
  final String? initialIssuerName;
  final Uint8List? initialSignaturePng;

  @override
  State<CalibrationCertificateScreen> createState() =>
      _CalibrationCertificateScreenState();
}

class _CalibrationCertificateScreenState
    extends State<CalibrationCertificateScreen> {
  late final TextEditingController _issuer = TextEditingController(
    text: widget.initialIssuerName,
  );
  Uint8List? _signaturePng;
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    _signaturePng = widget.initialSignaturePng;
  }

  @override
  void dispose() {
    _issuer.dispose();
    super.dispose();
  }

  Future<void> _captureSignature(BuildContext signatureContext) async {
    final signature = await showSignatureCaptureDialog(signatureContext);
    if (signature != null && mounted) setState(() => _signaturePng = signature);
  }

  Future<void> _generate() async {
    final verified = VerifiedVoltageCalibration.tryFrom(widget.record);
    final name = _issuer.text.trim();
    if (verified == null || name.isEmpty || _signaturePng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter the issuer name and capture the manual signature.',
          ),
        ),
      );
      return;
    }
    setState(() => _generating = true);
    try {
      final bytes = await generateCalibrationCertificatePdf(
        record: verified.record,
        nodeRole: widget.nodeRole,
        signerName: name,
        signaturePng: _signaturePng!,
      );
      final serial = widget.record.deviceId.replaceAll(
        RegExp(r'[^A-Za-z0-9_-]'),
        '_',
      );
      final date = DeviceContract.deviceTimestamp(
        widget.record.timestamp,
      ).substring(0, 10).replaceAll('-', '');
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'Calibration_${serial}_$date.pdf',
      );
      if (mounted) {
        Navigator.pop(context, CertificateAuthorization(name, _signaturePng!));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not generate the certificate. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final values = VerifiedVoltageCalibration.tryFrom(widget.record)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('Generate certificate'),
      ),
      body: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          gradient: RadialGradient(
            center: const Alignment(-.48, -1.08),
            radius: 1.1,
            colors: [
              scheme.primary.withValues(alpha: isDark ? .30 : .15),
              scheme.surface,
            ],
          ),
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, kToolbarHeight + 24, 20, 28),
          children: [
          _CertificateGlassCard(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Verified voltage calibration',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Committed CAL_VOLT record #${widget.record.id}',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  _value(
                    'Reference',
                    '${values.referenceVoltage.toStringAsFixed(3)} V',
                  ),
                  _value(
                    'As received',
                    '${values.detectedVoltage.toStringAsFixed(3)} V',
                  ),
                  _value(
                    'As left',
                    '${values.calibratedVoltage.toStringAsFixed(3)} V',
                  ),
                  _value('Factor', values.factor.toStringAsFixed(6)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _CertificateGlassCard(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Authorization',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _issuer,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Issuer name',
                      filled: true,
                      fillColor: scheme.surface.withValues(alpha: .46),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(
                          color: scheme.outlineVariant.withValues(alpha: .72),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(color: scheme.primary, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Theme(
                    data: theme.copyWith(
                      dialogTheme: theme.dialogTheme.copyWith(
                        backgroundColor: scheme.surfaceContainerHigh,
                        surfaceTintColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                    ),
                    child: Builder(
                      builder: (signatureContext) => OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        onPressed: _generating
                            ? null
                            : () => _captureSignature(signatureContext),
                        icon: const Icon(Icons.draw),
                        label: Text(
                          _signaturePng == null
                              ? 'Capture manual signature'
                              : 'Replace manual signature',
                        ),
                      ),
                    ),
                  ),
                  if (_signaturePng != null) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      label: 'Authorization status: Manual signature captured',
                      child: Row(
                        children: [
                          Icon(Icons.verified, color: scheme.primary, size: 18),
                          const SizedBox(width: 6),
                          Text(
                            'Manual signature captured',
                            style: TextStyle(color: scheme.primary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [scheme.primary, scheme.tertiary]),
                borderRadius: BorderRadius.circular(22),
              ),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: scheme.onPrimary,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
                onPressed: _generating ? null : _generate,
                icon: _generating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.picture_as_pdf),
                label: const Text('Generate certificate PDF'),
              ),
            ),
          ),
          ],
        ),
      ),
    );
  }

  Widget _value(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        SizedBox(width: 110, child: Text(label)),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w800,
              letterSpacing: .7,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CertificateGlassCard extends StatelessWidget {
  const _CertificateGlassCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(
          alpha: theme.brightness == Brightness.dark ? .84 : .95,
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .72)),
      ),
      child: child,
    );
  }
}
