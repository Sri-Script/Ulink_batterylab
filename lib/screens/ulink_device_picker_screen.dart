import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../services/permission_service.dart';
import '../services/ulink_ble_protocol_config.dart';
import '../services/ulink_ble_provisioning_client.dart';
import '../services/ulink_login_preferences.dart';
import '../services/ulink_api_repository.dart';
import 'ulink_login_screen.dart';
import 'ulink_wifi_provisioning_screen.dart';

typedef UlinkSettingsClientConnector =
    Future<UlinkSettingsClient> Function(
      BluetoothDevice device,
      UlinkBleProtocolConfig config,
    );

class UlinkDevicePickerScreen extends StatefulWidget {
  const UlinkDevicePickerScreen({
    super.key,
    this.config,
    this.loginPreferences,
    this.initialResults = const <ScanResult>[],
    this.startScanning = true,
    this.clientConnector,
  });
  final UlinkBleProtocolConfig? config;
  final UlinkLoginPreferences? loginPreferences;
  final List<ScanResult> initialResults;
  final bool startScanning;
  final UlinkSettingsClientConnector? clientConnector;

  @override
  State<UlinkDevicePickerScreen> createState() =>
      _UlinkDevicePickerScreenState();
}

class _UlinkDevicePickerScreenState extends State<UlinkDevicePickerScreen> {
  late final UlinkBleProtocolConfig _config =
      widget.config ?? UlinkBleProtocolConfig.environment;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  final Map<String, ScanResult> _results = <String, ScanResult>{};
  bool _scanning = false;
  bool _connecting = false;
  bool _loggingOut = false;
  String? _error;
  String? _selectedDeviceId;

  @override
  void initState() {
    super.initState();
    for (final result in widget.initialResults) {
      _results[result.device.remoteId.str] = result;
    }
    if (widget.startScanning) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startScan());
    }
  }

  Future<void> _startScan() async {
    await _stopScan();
    setState(() {
      _error = null;
      _results.clear();
    });
    try {
      if (!await PermissionService().requestBle()) {
        throw StateError(
          'Bluetooth permission is required to find U-Link devices.',
        );
      }
      if (!await FlutterBluePlus.isSupported) {
        throw StateError('Bluetooth LE is not supported on this device.');
      }
      await _waitForBluetoothOn();
      _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
        if (!mounted) return;
        setState(() {
          for (final result in results) {
            final name = result.advertisementData.advName;
            if (_matchesName(name)) {
              _results[result.device.remoteId.str] = result;
            }
          }
        });
      });
      if (mounted) setState(() => _scanning = true);
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 12));
      if (mounted) setState(() => _scanning = false);
    } catch (error) {
      if (mounted) {
        setState(() {
          _scanning = false;
          _error = _clean(error);
        });
      }
    }
  }

  bool _matchesName(String name) =>
      name.toUpperCase().startsWith(_config.normalizedNamePrefix);

  Future<void> _waitForBluetoothOn() async {
    // Subscribe before requesting Bluetooth so a phone that changes state
    // immediately still delivers its ON event. The stream, rather than the
    // cached state alone, is the readiness signal for starting a scan.
    final adapterOn = FlutterBluePlus.adapterState
        .where((state) => state == BluetoothAdapterState.on)
        .timeout(
          const Duration(seconds: 10),
          onTimeout: (sink) => sink.addError(
            StateError('Turn on Bluetooth to scan for U-Link devices.'),
          ),
        )
        .first;
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      await FlutterBluePlus.turnOn();
    }
    await adapterOn;
  }

  Future<void> _stopScan() async {
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
    if (mounted) setState(() => _scanning = false);
  }

  Future<void> _connect(ScanResult result) async {
    await _stopScan();
    if (!_config.isConfigured) {
      setState(() {
        _error =
            _config.validationError ??
            'U-Link BLE protocol has not been configured yet.';
      });
      return;
    }
    setState(() {
      _connecting = true;
      _error = null;
      _selectedDeviceId = result.device.remoteId.str;
    });
    final connector = widget.clientConnector;
    UlinkSettingsClient? client;
    try {
      if (connector == null) {
        final bleClient = UlinkBleProvisioningClient(config: _config);
        await bleClient.connect(result.device);
        client = bleClient;
      } else {
        client = await connector(result.device, _config);
      }
      if (!mounted) {
        await client!.disconnect();
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => UlinkWifiProvisioningScreen(client: client!),
        ),
      );
    } catch (error) {
      await client?.disconnect();
      if (mounted) setState(() => _error = _clean(error));
    } finally {
      if (mounted) {
        setState(() {
          _connecting = false;
          _selectedDeviceId = null;
        });
      }
    }
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      try {
        await (widget.loginPreferences ??
                SharedPreferencesUlinkLoginPreferences())
            .clearUsername();
      } finally {
        await UlinkApiRepository().logout();
      }
      if (!mounted) return;
      await Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const UlinkLoginScreen()),
        (route) => route.isFirst,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not sign out. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  String _clean(Object error) =>
      error.toString().replaceFirst(RegExp(r'^(StateError|Exception):\s*'), '');

  @override
  void dispose() {
    _stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final devices = _results.values.toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        flexibleSpace: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-.48, -1.08),
              radius: 1.7,
              colors: [
                const Color(0xFFFF7BAA).withValues(alpha: .2),
                const Color(0xFF8955D9).withValues(alpha: .14),
                Colors.transparent,
              ],
              stops: const [0, .55, 1],
            ),
          ),
        ),
        title: const Text('Choose U-Link device'),
        actions: [
          UlinkLogoutButton(
            loginPreferences: widget.loginPreferences,
            onLoggedOut: _logout,
            loggingOut: _loggingOut,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerHigh.withValues(alpha: .92),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Theme.of(
                      context,
                    ).colorScheme.outlineVariant.withValues(alpha: .8),
                  ),
                ),
                child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF7BAA), Color(0xFF8955D9)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _scanning
                          ? Icons.bluetooth_searching_outlined
                          : Icons.bluetooth_outlined,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                      _scanning
                          ? 'Scanning nearby U-Link devices…'
                          : 'Select a nearby U-Link device.',
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Bluetooth permission required to scan',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: _connecting
                            ? null
                            : const LinearGradient(
                                colors: [
                                  Color(0xFFFF7BAA),
                                  Color(0xFF8955D9),
                                ],
                              ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: IconButton(
                        onPressed: _connecting ? null : _startScan,
                        tooltip: 'Scan again',
                        color: Colors.white,
                        icon: const Icon(Icons.refresh_outlined),
                      ),
                    ),
                  ),
                ],
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.errorContainer.withValues(alpha: .92),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.error.withValues(
                        alpha: .45,
                      ),
                    ),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: devices.isEmpty
                  ? Center(
                      child: Container(
                        margin: const EdgeInsets.all(24),
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHigh.withValues(
                            alpha: .92,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bluetooth_disabled_outlined, size: 36),
                            SizedBox(height: 12),
                            Text(
                              'No matching U-Link advertisements found.',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: devices.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final result = devices[index];
                        final name = result.advertisementData.advName;
                        final selected =
                            _selectedDeviceId == result.device.remoteId.str;
                        return Container(
                          decoration: BoxDecoration(
                            color: selected
                                ? null
                                : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHigh
                                      .withValues(alpha: .94),
                            gradient: selected
                                ? const LinearGradient(
                                    colors: [
                                      Color(0xFFFF7BAA),
                                      Color(0xFF8955D9),
                                    ],
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: selected
                                  ? Colors.white.withValues(alpha: .5)
                                  : Theme.of(
                                      context,
                                    ).colorScheme.outlineVariant,
                            ),
                          ),
                          child: ListTile(
                            enabled: !_connecting,
                            selected: selected,
                            leading: Icon(
                              _signalIcon(result.rssi),
                              color: selected
                                  ? Colors.white
                                  : Theme.of(context).colorScheme.primary,
                            ),
                            title: Text(
                              name.isEmpty ? 'Unnamed U-Link device' : name,
                              style: selected
                                  ? const TextStyle(color: Colors.white)
                                  : null,
                            ),
                          subtitle: Text(
                            '${result.device.remoteId.str}  •  RSSI ${result.rssi} dBm',
                          ),
                          trailing: _connecting && selected
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.chevron_right),
                            onTap: () => _connect(result),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

IconData _signalIcon(int rssi) {
  if (rssi >= -60) return Icons.signal_cellular_alt;
  if (rssi >= -80) return Icons.signal_cellular_alt_outlined;
  return Icons.signal_cellular_nodata_outlined;
}

class UlinkLogoutButton extends StatelessWidget {
  const UlinkLogoutButton({
    super.key,
    this.loginPreferences,
    this.onLoggedOut,
    this.loggingOut = false,
  });

  final UlinkLoginPreferences? loginPreferences;
  final Future<void> Function()? onLoggedOut;
  final bool loggingOut;

  Future<void> _logout(BuildContext context) async {
    if (onLoggedOut != null) {
      await onLoggedOut!();
      return;
    }
    try {
      try {
        await (loginPreferences ?? SharedPreferencesUlinkLoginPreferences())
            .clearUsername();
      } finally {
        await UlinkApiRepository().logout();
      }
      if (context.mounted) {
        await Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const UlinkLoginScreen()),
          (route) => route.isFirst,
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not sign out. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Log out',
    button: true,
    child: SizedBox(
      width: 48,
      height: 48,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.errorContainer.withValues(
            alpha: .82,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: IconButton(
          onPressed: loggingOut ? null : () => _logout(context),
          color: Theme.of(context).colorScheme.error,
          icon: const Icon(Icons.logout_outlined),
          tooltip: 'Log out',
        ),
      ),
    ),
  );
}
