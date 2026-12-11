import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../config/device_contract.dart';
import '../config/vtm_nus_contract.dart';
import '../models/device_descriptor.dart';
import '../providers/connection_controller.dart';
import '../services/vtm_nus_connection.dart';
import 'calibration_screen.dart';
import 'vtm_terminal_screen.dart';
import 'vtm_demo_calibration_screen.dart';
import '../vtm/vtm_demo_connection.dart';

class ProgrammerHomeScreen extends StatefulWidget {
  const ProgrammerHomeScreen({super.key});

  @override
  State<ProgrammerHomeScreen> createState() => _ProgrammerHomeScreenState();
}

class _ProgrammerHomeScreenState extends State<ProgrammerHomeScreen> {
  final _nearby = <String, ScanResult>{};
  final _rawAdvertisementIds = <String>{};
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<BluetoothAdapterState>? _adapterSubscription;
  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  bool _scanning = false;
  bool _connecting = false;
  String _status = 'Preparing Bluetooth…';
  String? _error;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    if (!AppConfig.demoMode) {
      _adapterSubscription = FlutterBluePlus.adapterState.listen((state) {
        _log('adapter state: $state');
        if (mounted) setState(() => _adapterState = state);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  Future<void> _scan() async {
    if (_scanning || _connecting) return;
    final connectionController = context.read<ConnectionController>();
    await connectionController.refreshDeviceNames();
    if (!mounted) return;
    setState(() {
      _nearby.clear(); _rawAdvertisementIds.clear(); _selectedId = null; _error = null;
      _scanning = true; _status = 'Requesting Bluetooth permissions…';
    });
    try {
      if (AppConfig.demoMode) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (mounted) setState(() => _status = 'Demo gateway found. Select it to connect.');
        return;
      }
      final allowed = await connectionController.requestBle();
      _log('BLE scan/connect permissions granted: $allowed');
      if (!allowed) throw StateError('Bluetooth permission is required. Allow Nearby devices/Bluetooth access, then retry.');
      if (!await FlutterBluePlus.isSupported) throw StateError('Bluetooth LE is not supported on this device.');
      _adapterState = FlutterBluePlus.adapterStateNow;
      if (_adapterState == BluetoothAdapterState.off) {
        await FlutterBluePlus.turnOn();
        _adapterState = FlutterBluePlus.adapterStateNow;
      }
      if (_adapterState != BluetoothAdapterState.on) throw StateError(_adapterMessage(_adapterState));

      await _scanSubscription?.cancel();
      _scanSubscription = FlutterBluePlus.scanResults.listen(_collect, onError: (Object error) {
        _log('scan stream failure: $error');
        if (mounted) setState(() => _error = 'BLE scan error: $error');
      });
      if (kDebugMode) FlutterBluePlus.setLogLevel(LogLevel.verbose, color: false);
      _log('starting unfiltered BLE scan for ${AppConfig.bleScanTimeout.inSeconds}s');
      await FlutterBluePlus.startScan(timeout: AppConfig.bleScanTimeout);
      await FlutterBluePlus.isScanning.where((scanning) => !scanning).first.timeout(
        AppConfig.bleScanTimeout + const Duration(seconds: 2),
      );
      if (mounted) {
        setState(() => _status = _rawAdvertisementIds.isEmpty
            ? 'No BLE advertisements were captured. Check Bluetooth and permissions, then scan again.'
            : 'Scan complete: ${_nearby.length} nearby BLE device(s). Select one.');
      }
    } on TimeoutException {
      _log('scan completion timed out');
      if (mounted) setState(() => _status = 'Scan timed out. Select a result or retry.');
    } catch (error) {
      _log('scan failure: $error');
      if (mounted) setState(() => _error = _clean(error));
    } finally {
      await FlutterBluePlus.stopScan();
      _log('scan stopped');
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _collect(List<ScanResult> results) {
    for (final result in results) {
      _rawAdvertisementIds.add(result.device.remoteId.str);
      _logAdvertisement(result);
      _nearby[result.device.remoteId.str] = result;
    }
    if (mounted) setState(() {});
  }

  void _logAdvertisement(ScanResult result) {
    if (!kDebugMode) return;
    final data = result.advertisementData;
    final prefix = _isVtm(result) ? 'VTM BLE scan' : 'Ulink BLE scan';
    debugPrint('$prefix: id=${result.device.remoteId.str} advName="${data.advName}" '
        'platformName="${result.device.platformName}" services=${data.serviceUuids} '
        'rssi=${result.rssi}; listed');
  }

  DeviceDescriptor _descriptor(ScanResult result) {
    final name = result.advertisementData.advName;
    final label = name.isNotEmpty ? name : result.device.platformName.isNotEmpty
        ? result.device.platformName : 'BLE-${result.device.remoteId.str}';
    return DeviceDescriptor(
      mode: TransportType.ble, deviceId: label, gatewayId: label,
      serviceUuid: DeviceContract.defaultBleServiceUuid,
      advertisingName: name.isEmpty ? null : name,
      bleDeviceId: result.device.remoteId.str,
    );
  }

  Future<void> _connect() async {
    final result = _selectedId == null ? null : _nearby[_selectedId];
    if (result == null || _connecting) return;
    if (_isVtm(result)) {
      await _connectVtm(result);
      return;
    }
    final descriptor = _descriptor(result);
    setState(() { _connecting = true; _error = null; _status = 'Connecting and discovering GATT services…'; });
    final success = await context.read<ConnectionController>().connect(descriptor);
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _error = success ? null : _clean(context.read<ConnectionController>().errorMessage ?? 'Connection failed.');
      _status = success ? 'Connected. GATT services and characteristics were discovered.' : 'Disconnected. Select the device and retry.';
    });
    if (success) await _openCalibration(descriptor);
  }

  /// VTM uses an independent Nordic UART path. It never enters the Ulink
  /// controller, so Ulink JSON/status/calibration commands cannot be sent.
  Future<void> _connectVtm(ScanResult selectedResult) async {
    final name = _advertisementName(selectedResult);
    final connection = VtmNusConnection(
      selectedName: name,
      selectedRemoteId: selectedResult.device.remoteId.str,
    );
    setState(() {
      _connecting = true;
      _error = null;
      _status = 'Looking for a fresh VTM advertisement…';
    });
    try {
      await connection.connect();
      if (!mounted) {
        await connection.dispose();
        return;
      }
      setState(() {
        _connecting = false;
        _status = 'Connected to Battery Mobile ESP UART.';
      });
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => VtmTerminalScreen(connection: connection, name: name),
        ),
      );
    } catch (error) {
      await connection.dispose();
      if (mounted) {
        setState(() {
          _connecting = false;
          _error = _clean(error);
          _status = 'VTM connection was not completed. Scan and retry.';
        });
      }
    }
  }

  Future<void> _connectDemo() async {
    final descriptor = DeviceDescriptor(mode: TransportType.ble, deviceId: 'ULINK-GW-TEST01', gatewayId: 'ULINK-GW-TEST01', serviceUuid: DeviceContract.defaultBleServiceUuid, advertisingName: 'ULINK-GW-TEST01');
    setState(() { _connecting = true; _status = 'Connecting to demo gateway…'; });
    final success = await context.read<ConnectionController>().connect(descriptor);
    if (mounted) setState(() { _connecting = false; _error = success ? null : context.read<ConnectionController>().errorMessage; _status = success ? 'Connected to demo gateway.' : 'Demo connection failed.'; });
    if (success && mounted) await _openCalibration(descriptor);
  }

  Future<void> _openVtmDemo() async {
    final connection = VtmDemoConnection();
    await connection.connect();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VtmDemoCalibrationScreen()));
    await connection.disconnect();
  }

  Future<void> _openCalibration(DeviceDescriptor descriptor) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        icon: Icon(Icons.check_circle, color: Theme.of(dialogContext).colorScheme.primary, size: 40),
        title: const Text('Connection successful'),
        content: Text('Connected to ${context.read<ConnectionController>().deviceName(descriptor)}.'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CalibrationScreen()),
    );
  }

  String _adapterMessage(BluetoothAdapterState state) => switch (state) {
    BluetoothAdapterState.on => 'Bluetooth is ready.',
    BluetoothAdapterState.off => 'Bluetooth is off. Turn it on, then retry.',
    BluetoothAdapterState.unauthorized => 'Bluetooth permission is denied. Allow it in system settings.',
    BluetoothAdapterState.unavailable => 'Bluetooth is unavailable on this device.',
    BluetoothAdapterState.turningOn => 'Bluetooth is turning on…',
    BluetoothAdapterState.turningOff => 'Bluetooth is turning off…',
    BluetoothAdapterState.unknown => 'Bluetooth state is unavailable. Check adapter and permissions.',
  };
  String _clean(Object error) => error.toString().replaceFirst(RegExp(r'^(StateError|Exception):\s*'), '');
  void _log(String message) { if (kDebugMode) debugPrint('Ulink BLE: $message'); }

  String _advertisementName(ScanResult result) {
    final advertised = result.advertisementData.advName;
    return advertised.isNotEmpty ? advertised : result.device.platformName;
  }

  bool _isVtm(ScanResult result) =>
      VtmNusContract.matchesName(_advertisementName(result));

  @override
  void dispose() { _scanSubscription?.cancel(); _adapterSubscription?.cancel(); FlutterBluePlus.stopScan(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ConnectionController>();
    // ignore: no_leading_underscores_for_local_identifiers
    String _name(ScanResult result) => _isVtm(result)
        ? _advertisementName(result)
        : controller.deviceName(_descriptor(result));
    final devices = _nearby.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
    final demo = AppConfig.demoMode;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    // ignore: non_constant_identifier_names
    Widget RadioListTile<T>({
      required T value,
      required Widget title,
      required Widget subtitle,
      bool isThreeLine = false,
      Widget? secondary,
    }) {
      final selected = value == _selectedId;
      return _DeviceTileShell(
        selected: selected,
        child: material.RadioListTile<T>(
          value: value,
          title: title,
          subtitle: subtitle,
          isThreeLine: isThreeLine,
          selected: selected,
          activeColor: selected ? colors.onPrimary : colors.primary,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          secondary: secondary,
        ),
      );
    }
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('Program a Device'),
        actions: [
          IconButton(
            onPressed: _scanning || _connecting ? null : _scan,
            icon: const Icon(Icons.refresh_outlined),
            tooltip: 'Scan again',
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
            stops: const [0, .42, 1],
          ),
        ),
        child: Padding(
        padding: const EdgeInsets.fromLTRB(16, kToolbarHeight + 20, 16, 16),
        child: Theme(
          data: theme.copyWith(
            cardTheme: theme.cardTheme.copyWith(
              color: colors.surfaceContainerHigh.withValues(
                alpha: isDark ? .84 : .95,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: .72),
                ),
              ),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                backgroundColor: colors.surfaceContainerHigh.withValues(
                  alpha: isDark ? .78 : .92,
                ),
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
                side: BorderSide(color: colors.outlineVariant.withValues(alpha: .8)),
              ),
            ),
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
            ),
          ),
          child: RadioGroup<String>(
          groupValue: _selectedId,
          onChanged: (value) {
            if (!demo && _connecting) return;
            setState(() => _selectedId = value);
          },
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _ProgrammerStatusHero(
            demo: demo,
            adapterState: _adapterState,
            adapterMessage: _adapterMessage(_adapterState),
            status: _status,
          ),
          Card(child: ListTile(title: const Text('VTM-TEST'), subtitle: const Text('Demo device — no Bluetooth hardware required'), leading: const Icon(Icons.science), trailing: FilledButton(onPressed: _connecting ? null : _openVtmDemo, child: const Text('Open VTM Demo')))),
          if (_error != null) _ErrorBanner(message: _error!),
          if (_scanning || _connecting) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Text('Nearby BLE devices (${demo ? 1 : devices.length})', style: Theme.of(context).textTheme.titleMedium),
          const Text('Select a device to attempt a BLE connection.'),
          Expanded(child: demo ? RadioListTile<String>(value: 'demo', title: const Text('ULINK-GW-TEST01'), subtitle: const Text('Demo gateway')) : devices.isEmpty ? _EmptyDeviceState(scanning: _scanning, adapterMessage: _adapterMessage(_adapterState)) : ListView.separated(itemCount: devices.length, separatorBuilder: (_, _) => const SizedBox(height: 8), itemBuilder: (_, index) {
            final result = devices[index]; final services = result.advertisementData.serviceUuids;
            // ignore: non_constant_identifier_names
            Widget RadioListTile<T>({
              required T value,
              required Widget title,
              required Widget subtitle,
              required bool isThreeLine,
              required Widget secondary,
            }) {
              final selected = value == _selectedId;
              final colors = Theme.of(context).colorScheme;
              final signal = result.rssi >= -60
                  ? Icons.signal_cellular_alt_outlined
                  : result.rssi >= -75
                  ? Icons.network_cell_outlined
                  : Icons.signal_cellular_nodata_outlined;
              return _DeviceTileShell(
                selected: selected,
                child: material.RadioListTile<T>(
                  value: value,
                  title: title,
                  subtitle: subtitle,
                  isThreeLine: isThreeLine,
                  selected: selected,
                  activeColor: selected ? colors.onPrimary : colors.primary,
                  contentPadding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
                  secondary: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconTheme(
                        data: IconThemeData(
                          color: selected ? colors.onPrimary : colors.primary,
                        ),
                        child: secondary,
                      ),
                      const SizedBox(height: 6),
                      Icon(
                        signal,
                        size: 18,
                        color: selected ? colors.onPrimary : colors.primary,
                      ),
                    ],
                  ),
                ),
              );
            }
            return RadioListTile<String>(value: result.device.remoteId.str, title: Text(_name(result)), subtitle: Text('ID: ${result.device.remoteId.str}\nRSSI: ${result.rssi} dBm • services: ${services.isEmpty ? 'none advertised' : services.join(', ')}'), isThreeLine: true, secondary: const Icon(Icons.bluetooth));
          })),
          OutlinedButton.icon(onPressed: _scanning || _connecting ? null : _scan, icon: const Icon(Icons.refresh_outlined), label: const Text('Scan again')),
          if (_selectedId != null) FilledButton.icon(onPressed: _connecting ? null : (demo ? _connectDemo : _connect), icon: const Icon(Icons.link), label: Text(_connecting ? 'Connecting / discovering…' : 'Connect selected device')),
          ]),
          ),
        ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.errorContainer.withValues(alpha: .82),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.error.withValues(alpha: .28)),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: colors.error),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: colors.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgrammerStatusHero extends StatelessWidget {
  const _ProgrammerStatusHero({
    required this.demo,
    required this.adapterState,
    required this.adapterMessage,
    required this.status,
  });

  final bool demo;
  final BluetoothAdapterState adapterState;
  final String adapterMessage;
  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ready = demo || adapterState == BluetoothAdapterState.on;
    final accent = ready ? colors.primary : colors.error;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh.withValues(alpha: .84),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: accent.withValues(alpha: .26)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              ready
                  ? Icons.bluetooth_connected_outlined
                  : Icons.bluetooth_disabled_outlined,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  demo ? 'Demo Bluetooth mode' : adapterMessage,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  status,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            label: ready ? 'Bluetooth ready' : 'Bluetooth needs attention',
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceTileShell extends StatelessWidget {
  const _DeviceTileShell({required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? null : colors.surfaceContainerHigh.withValues(alpha: .86),
        gradient: selected
            ? const LinearGradient(
                colors: [Color(0xFFCA5B9C), Color(0xFF7650BB)],
              )
            : null,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: selected
              ? Colors.white.withValues(alpha: .26)
              : colors.outlineVariant.withValues(alpha: .72),
        ),
      ),
      child: child,
    );
  }
}

class _EmptyDeviceState extends StatelessWidget {
  const _EmptyDeviceState({
    required this.scanning,
    required this.adapterMessage,
  });

  final bool scanning;
  final String adapterMessage;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh.withValues(alpha: .78),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: .72),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    scanning
                        ? Icons.bluetooth_searching_outlined
                        : Icons.bluetooth_disabled_outlined,
                    size: 36,
                    color: colors.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    scanning
                        ? 'Looking for BLE devices'
                        : 'No BLE devices captured',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    scanning
                        ? 'Keep the gateway nearby while the scan completes.'
                        : '$adapterMessage Check Bluetooth and permissions, then scan again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
