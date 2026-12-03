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

  Future<void> _captureSignature() async {
    final signature = await showSignatureCaptureDialog(context);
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
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Generate certificate')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card.filled(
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
          Card.outlined(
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
                    decoration: const InputDecoration(
                      labelText: 'Issuer name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _generating ? null : _captureSignature,
                    icon: const Icon(Icons.draw),
                    label: Text(
                      _signaturePng == null
                          ? 'Capture manual signature'
                          : 'Replace manual signature',
                    ),
                  ),
                  if (_signaturePng != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Manual signature captured',
                      style: TextStyle(color: scheme.primary),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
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
        ],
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
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
