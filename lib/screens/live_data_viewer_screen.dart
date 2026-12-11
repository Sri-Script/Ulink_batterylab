import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../config/app_config.dart';

class LiveDataViewerScreen extends StatelessWidget {
  const LiveDataViewerScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    if (context.mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _simulateEsp32Data(BuildContext context) async {
    final variation = DateTime.now().millisecond / 1000;
    await FirebaseFirestore.instance
        .collection('devices')
        .doc('ULINK-GW-TEST01')
        .collection('telemetry')
        .add({
          // Mirrors the Ultratech PostRecord device payload: a gateway sends
          // multiple devices, each with numbered float register values.
          'devices': [
            {
              'deviceId': 'BATT-001',
              'DeviceParameters': [
                {'number': 1, 'address': 30001, 'value': 3.72 + variation * .03},
                {'number': 2, 'address': 30002, 'value': 25.1 + variation},
                {'number': 3, 'address': 30003, 'value': 82.4 - variation},
              ],
            },
            {
              'deviceId': 'BATT-002',
              'DeviceParameters': [
                {'number': 1, 'address': 30001, 'value': 3.69 + variation * .03},
                {'number': 2, 'address': 30002, 'value': 24.8 + variation},
                {'number': 3, 'address': 30003, 'value': 76.9 - variation},
              ],
            },
            {
              'deviceId': 'BATT-003',
              'DeviceParameters': [
                {'number': 1, 'address': 30001, 'value': 3.74 + variation * .03},
                {'number': 2, 'address': 30002, 'value': 25.4 + variation},
                {'number': 3, 'address': 30003, 'value': 88.2 - variation},
              ],
            },
          ],
          'timestamp': FieldValue.serverTimestamp(),
        });
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Simulated ESP32 device payload uploaded.'),
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('Live Device Data'),
        actions: [
          if (AppConfig.demoMode)
            IconButton(
              onPressed: () => _simulateEsp32Data(context),
              tooltip: 'Simulate ESP32 Data',
              icon: const Icon(Icons.science_outlined),
            ),
          IconButton(
            onPressed: () => _logout(context),
            tooltip: 'Logout',
            icon: const Icon(Icons.logout_outlined),
          ),
        ],
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          gradient: RadialGradient(
            center: const Alignment(-.48, -1.08),
            radius: 1.08,
            colors: [
              const Color(0xFFFF7BAA).withValues(alpha: isDark ? .24 : .13),
              const Color(0xFF8955D9).withValues(alpha: isDark ? .22 : .10),
              colors.surface,
            ],
            stops: const [0, .38, 1],
          ),
        ),
        child: SafeArea(
          top: false,
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance.collection('devices').snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _StaticDataState(
                  icon: Icons.error_outline,
                  message: 'Could not load live data: ${snapshot.error}',
                );
              }
              if (!snapshot.hasData) {
                return const _StaticDataState(
                  icon: Icons.cloud_sync_outlined,
                  loading: true,
                );
              }
              final devices = snapshot.data!.docs;
              if (devices.isEmpty) {
                return const _StaticDataState(
                  icon: Icons.sensors_off_outlined,
                  message: 'No uploaded device data yet.',
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, kToolbarHeight + 22, 12, 24),
                itemCount: devices.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _TelemetrySummaryHero(deviceCount: devices.length);
                  }
                  final device = devices[index - 1];
                  return _DeviceDataCard(deviceId: device.id);
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DeviceDataCard extends StatelessWidget {
  const _DeviceDataCard({required this.deviceId});

  final String deviceId;

  @override
  Widget build(BuildContext context) {
    final device = FirebaseFirestore.instance.collection('devices').doc(deviceId);
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh.withValues(alpha: .9),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .72)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.memory_outlined, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  deviceId,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _RecentCollection(
            title: 'Recent telemetry',
            stream: device
                .collection('telemetry')
                .orderBy('timestamp', descending: true)
                .limit(5)
                .snapshots(),
            itemBuilder: (data) {
              final devices = data['devices'];
              if (devices is List) {
                return _TelemetryDataRow(devices: devices);
              }
              return _DataRow(child: Text('${data['key']}: ${data['value']}'));
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(color: colors.outlineVariant),
          ),
          _RecentCollection(
            title: 'Recent live status snapshots',
            stream: device
                .collection('live_status_snapshots')
                .orderBy('uploadedAt', descending: true)
                .limit(3)
                .snapshots(),
            itemBuilder: (data) {
              final devices = data['devices'] as List? ?? const [];
              return _DataRow(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Text('${data['gatewayId'] ?? deviceId}: ${devices.length} devices'),
                    ...devices.map((device) {
                      final live = device is Map && device['live'] == true;
                      return Tooltip(
                        message: '${device is Map ? device['id'] ?? 'Unknown device' : 'Unknown device'}: ${live ? 'Live' : 'Offline'}',
                        child: Icon(
                          live
                              ? Icons.battery_full_outlined
                              : Icons.battery_unknown_outlined,
                          size: 20,
                          color: live
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).disabledColor,
                        ),
                      );
                    }),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RecentCollection extends StatelessWidget {
  const _RecentCollection({
    required this.title,
    required this.stream,
    required this.itemBuilder,
  });

  final String title;
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  final Widget Function(Map<String, dynamic>) itemBuilder;

  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: stream,
    builder: (context, snapshot) {
      if (snapshot.hasError) return Text('$title unavailable');
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final documents = snapshot.data!.docs;
      if (documents.isEmpty) return Text('$title: none');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelLarge),
          ...documents.map(
            (document) => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: itemBuilder(document.data()),
            ),
          ),
        ],
      );
    },
  );
}

class _StaticDataState extends StatelessWidget {
  const _StaticDataState({
    required this.icon,
    this.message,
    this.loading = false,
  });

  final IconData icon;
  final String? message;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh.withValues(alpha: .86),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.outlineVariant.withValues(alpha: .72)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (loading)
                const SizedBox.square(
                  dimension: 32,
                  child: CircularProgressIndicator(),
                )
              else
                Icon(icon, size: 36, color: colors.primary),
              if (message != null) ...[
                const SizedBox(height: 12),
                Text(message!, textAlign: TextAlign.center),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TelemetrySummaryHero extends StatelessWidget {
  const _TelemetrySummaryHero({required this.deviceCount});

  final int deviceCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh.withValues(alpha: .86),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: colors.primary.withValues(alpha: .28)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(Icons.sensors_outlined, color: colors.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Live telemetry connected',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _SummaryMetricTile(
                    icon: Icons.router_outlined,
                    label: 'Gateways',
                    value: '$deviceCount',
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: _SummaryMetricTile(
                    icon: Icons.wifi_tethering_outlined,
                    label: 'Stream',
                    value: 'Active',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetricTile extends StatelessWidget {
  const _SummaryMetricTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFFCA5B9C), Color(0xFF7650BB)],
      ),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        Icon(icon, size: 19, color: Colors.white),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TelemetryDataRow extends StatelessWidget {
  const _TelemetryDataRow({required this.devices});

  final List devices;

  @override
  Widget build(BuildContext context) {
    final values = <int, dynamic>{};
    for (final device in devices) {
      if (device is! Map) continue;
      final parameters = device['DeviceParameters'];
      if (parameters is! List) continue;
      for (final parameter in parameters) {
        if (parameter is Map && parameter['number'] is int) {
          values.putIfAbsent(parameter['number'] as int, () => parameter['value']);
        }
      }
    }
    return _DataRow(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${devices.length} devices with DeviceParameters'),
          if (values.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (values[1] != null)
                  _DotMatrixReading(label: 'Voltage', value: '${values[1]} V'),
                if (values[2] != null)
                  _DotMatrixReading(label: 'Temperature', value: '${values[2]} C'),
                if (values[3] != null)
                  _DotMatrixReading(label: 'Status', value: '${values[3]}'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DataRow extends StatelessWidget {
  const _DataRow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: .88),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .68)),
      ),
      child: child,
    );
  }
}

class _DotMatrixReading extends StatelessWidget {
  const _DotMatrixReading({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: .78),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: colors.primary,
              fontFamily: 'monospace',
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
