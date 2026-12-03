import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/device_contract.dart';
import '../models/calibration_log_entry.dart';
import '../providers/connection_controller.dart';
import '../services/calibration_certificate_data.dart';
import 'calibration_certificate_screen.dart';

class CalibrationHistoryScreen extends StatefulWidget {
  const CalibrationHistoryScreen({super.key});

  @override
  State<CalibrationHistoryScreen> createState() =>
      _CalibrationHistoryScreenState();
}

class _CalibrationHistoryScreenState extends State<CalibrationHistoryScreen> {
  String? _signerName;
  Uint8List? _signaturePng;
  int? _exportingId;

  Future<void> _export(CalibrationLogEntry entry) async {
    final verified = VerifiedVoltageCalibration.tryFrom(entry);
    if (verified == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'This record is not a verified, committed voltage calibration.',
            ),
          ),
        );
      }
      return;
    }
    setState(() => _exportingId = entry.id);
    try {
      final controller = context.read<ConnectionController>();
      final authorization = await Navigator.of(context)
          .push<CertificateAuthorization>(
            MaterialPageRoute(
              builder: (_) => CalibrationCertificateScreen(
                record: verified.record,
                nodeRole: controller.deviceRole,
                initialIssuerName: _signerName,
                initialSignaturePng: _signaturePng,
              ),
            ),
          );
      if (authorization != null && mounted) {
        setState(() {
          _signerName = authorization.issuerName;
          _signaturePng = authorization.signaturePng;
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open certificate generation. Please try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _exportingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = context.read<ConnectionController>().history();
    return Scaffold(
      appBar: AppBar(title: const Text('Calibration History')),
      body: FutureBuilder<List<CalibrationLogEntry>>(
        future: history,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final entries = (snapshot.data ?? const <CalibrationLogEntry>[])
              .where(
                (entry) => VerifiedVoltageCalibration.tryFrom(entry) != null,
              )
              .toList();
          if (entries.isEmpty) {
            return const Center(
              child: Text('No calibration history for this device.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final exporting = _exportingId == entry.id;
              return ListTile(
                title: Text(entry.action),
                subtitle: Text(
                  '${DeviceContract.deviceTimestamp(entry.timestamp)}\n${entry.status}',
                ),
                isThreeLine: true,
                trailing: IconButton(
                  onPressed: exporting ? null : () => _export(entry),
                  icon: exporting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.picture_as_pdf),
                  tooltip: 'Download Certificate',
                ),
              );
            },
          );
        },
      ),
    );
  }
}
