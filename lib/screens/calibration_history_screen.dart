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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('Calibration History'),
      ),
      body: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          gradient: RadialGradient(
            center: const Alignment(-.48, -1.08),
            radius: 1.08,
            colors: [
              colors.primary.withValues(alpha: isDark ? .30 : .15),
              colors.surface,
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: kToolbarHeight + 16),
          child: FutureBuilder<List<CalibrationLogEntry>>(
            future: history,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: _HistoryGlassCard(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                );
              }
              final entries = (snapshot.data ?? const <CalibrationLogEntry>[])
                  .where(
                    (entry) => VerifiedVoltageCalibration.tryFrom(entry) != null,
                  )
                  .toList();
              if (entries.isEmpty) {
                return const Center(
                  child: _HistoryGlassCard(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No calibration history for this device.'),
                    ),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) => _HistoryTimelineRow(
                  entry: entries[index],
                  exporting: _exportingId == entries[index].id,
                  onExport: () => _export(entries[index]),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HistoryGlassCard extends StatelessWidget {
  const _HistoryGlassCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh.withValues(
          alpha: theme.brightness == Brightness.dark ? .88 : .96,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .72)),
      ),
      child: child,
    );
  }
}

class _HistoryTimelineRow extends StatelessWidget {
  const _HistoryTimelineRow({
    required this.entry,
    required this.exporting,
    required this.onExport,
  });

  final CalibrationLogEntry entry;
  final bool exporting;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final timestamp = DeviceContract.deviceTimestamp(entry.timestamp);
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .72)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Semantics(
          label: 'Calibration status: ${entry.status}',
          child: ExcludeSemantics(
          child: SizedBox(
            width: 24,
            height: 48,
            child: Column(
              children: [
                Icon(Icons.verified_outlined, color: colors.primary),
                const SizedBox(height: 4),
                Container(width: 1, height: 20, color: colors.outlineVariant),
              ],
            ),
          ),
          ),
        ),
        title: Text(entry.action),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            _HistoryDotValue(timestamp),
            const SizedBox(height: 2),
            Text(entry.status),
          ],
        ),
        isThreeLine: true,
        trailing: Container(
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: .5),
            shape: BoxShape.circle,
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: .72),
            ),
          ),
          child: IconButton(
            onPressed: exporting ? null : onExport,
            icon: exporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf),
            tooltip: 'Download Certificate',
          ),
        ),
      ),
    );
  }
}

class _HistoryDotValue extends StatelessWidget {
  const _HistoryDotValue(this.value);

  final String value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: value,
    child: ExcludeSemantics(
      child: Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontFamily: 'monospace',
          fontWeight: FontWeight.w700,
          letterSpacing: .6,
        ),
      ),
    ),
  );
}
