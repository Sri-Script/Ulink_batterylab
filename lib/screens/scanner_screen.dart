import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_zxing/flutter_zxing.dart' hide ScannerOverlay;
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../config/device_contract.dart';
import '../core/navigation/app_route_observer.dart';
import '../features/battery_gateway/presentation/data_matrix_scan_gate.dart';
import '../features/battery_gateway/presentation/scan_result_screen.dart';
import '../features/battery_gateway/presentation/widgets/gateway_action_button.dart';
import '../features/battery_gateway/presentation/widgets/gateway_connection_card.dart';
import '../features/battery_gateway/presentation/widgets/scanner_overlay.dart';
import '../features/battery_gateway/presentation/widgets/scanner_status_chip.dart';
import '../models/device_descriptor.dart';
import '../providers/connection_controller.dart';
import '../services/acknowledgement_sound_service.dart';
import '../services/wifi_gateway_discovery.dart';
import 'calibration_screen.dart';
import 'live_data_viewer_screen.dart';
import 'login_screen.dart';
import 'programmer_home_screen.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({
    super.key,
    this.bluetoothNeedsAttention = false,
    this.scannerTabVisible = true,
  });

  final bool bluetoothNeedsAttention;
  final bool scannerTabVisible;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen>
    with WidgetsBindingObserver, RouteAware {
  final DataMatrixScanGate _scanGate = DataMatrixScanGate();

  bool _handlingScan = false;
  bool _cameraAllowed = false;
  bool _scannerActive = false;
  bool _appIsResumed = true;
  bool _routeIsVisible = true;
  bool _cameraFailure = false;
  int _foregroundRouteOperations = 0;
  int _invalidScanGeneration = 0;
  ModalRoute<dynamic>? _route;
  GatewayScannerStatus _scannerStatus = GatewayScannerStatus.permissionRequired;
  String _scanStatus = 'Camera permission is required to scan';
  String? _feedback;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is! ModalRoute<dynamic> || identical(route, _route)) return;
    if (_route != null) appRouteObserver.unsubscribe(this);
    _route = route;
    _routeIsVisible = route.isCurrent;
    appRouteObserver.subscribe(this, route);
  }

  @override
  void didUpdateWidget(covariant ScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scannerTabVisible == widget.scannerTabVisible) return;
    if (widget.scannerTabVisible) {
      unawaited(_resumeScannerIfEligible());
    } else {
      unawaited(_pauseScanner());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsResumed = state == AppLifecycleState.resumed;
    if (_appIsResumed) {
      unawaited(_resumeScannerIfEligible());
    } else {
      unawaited(_pauseScanner());
    }
  }

  @override
  void didPushNext() {
    _routeIsVisible = false;
    unawaited(_pauseScanner());
  }

  @override
  void didPopNext() {
    _routeIsVisible = true;
    unawaited(_resumeScannerIfEligible());
  }

  bool get _canRunScanner =>
      mounted &&
      widget.scannerTabVisible &&
      _routeIsVisible &&
      _appIsResumed &&
      _cameraAllowed &&
      !_cameraFailure &&
      !_handlingScan &&
      _foregroundRouteOperations == 0 &&
      !_scanGate.isLocked;

  Future<void> _prepare() async {
    final controller = context.read<ConnectionController>();
    await controller.initialize();
    final allowed = await controller.requestCameraPermission();
    if (!mounted) return;
    setState(() {
      _cameraAllowed = allowed;
      _scannerStatus = allowed
          ? GatewayScannerStatus.ready
          : GatewayScannerStatus.permissionDenied;
      _scanStatus = allowed
          ? 'Point the camera at the Data Matrix code'
          : 'Camera permission is denied. Allow access and retry.';
    });
    if (allowed) {
      await _resumeScannerIfEligible();
    } else {
      await _pauseScanner();
    }
  }

  Future<void> _resumeScannerIfEligible() async {
    if (!_canRunScanner || _scannerActive) return;
    setState(() {
      // Mounting ReaderWidget creates the only CameraX stream. It owns and
      // disposes that stream when this flag becomes false.
      _scannerActive = true;
      _scannerStatus = GatewayScannerStatus.focusing;
      _scanStatus = 'Focusing…';
      _feedback = null;
    });
  }

  Future<void> _restartScanner() async {
    if (_handlingScan) return;
    await _pauseScanner();
    _invalidScanGeneration++;
    _scanGate.reset();
    setState(() {
      _cameraFailure = false;
      _feedback = null;
      _feedbackIsError = false;
    });
    if (_cameraAllowed) {
      await _resumeScannerIfEligible();
    } else {
      await _prepare();
    }
  }

  Future<void> _onCapture(Code code) async {
    if (_handlingScan ||
        _scanGate.isLocked ||
        code.format != Format.dataMatrix ||
        !_scanGate.tryLockFrame()) {
      return;
    }

    setState(() {
      _scannerActive = false;
      _scannerStatus = GatewayScannerStatus.codeDetected;
      _scanStatus = 'Code detected';
    });
    await _pauseScanner();
    if (!mounted) return;

    final result = _scanGate.validateLockedValue(code.text);

    if (result.type == DataMatrixScanResultType.invalid) {
      await _showInvalidDataMatrix();
      return;
    }

    final content = result.content!;
    setState(() {
      _handlingScan = true;
      _scannerStatus = GatewayScannerStatus.codeDetected;
      _scanStatus = 'Code detected. Opening scan result…';
    });
    // The scan gate locks before this asynchronous work, so one accepted Data
    // Matrix produces one acknowledgement and one scan result.
    await AcceptedDataMatrixResultAction(
      playAcknowledgement: () => const AcknowledgementSoundService().play(),
      openResult: _openScanResult,
    ).run(content);
  }

  Future<void> _showInvalidDataMatrix() async {
    final generation = ++_invalidScanGeneration;
    _showFeedback('No Data Matrix content was found. Try again.', error: true);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted || generation != _invalidScanGeneration || _handlingScan) {
      return;
    }
    _scanGate.unlockInvalidFrame();
    setState(() {
      _feedback = null;
      _feedbackIsError = false;
      _scannerStatus = GatewayScannerStatus.ready;
      _scanStatus = 'Point the camera at the Data Matrix code';
    });
    await _resumeScannerIfEligible();
  }

  Future<void> _openScanResult(String content) async {
    if (!mounted) return;
    final exit = await Navigator.of(context).push<ScanResultExit>(
      MaterialPageRoute<ScanResultExit>(
        builder: (_) => ScanResultScreen(content: content),
      ),
    );
    if (!mounted) return;
    if (exit == ScanResultExit.scanAgain) {
      _scanGate.reset();
      setState(() {
        _handlingScan = false;
        _scannerStatus = GatewayScannerStatus.ready;
        _scanStatus = 'Point the camera at the Data Matrix code';
      });
      await _resumeScannerIfEligible();
      return;
    }
    setState(() {
      _handlingScan = false;
      _scannerStatus = GatewayScannerStatus.ready;
      _scanStatus = 'Scan paused. Tap Restart scanner to scan another code.';
    });
  }

  void _showFeedback(String message, {required bool error}) {
    if (!mounted) return;
    setState(() {
      _feedback = message;
      _feedbackIsError = error;
      if (error) {
        _scannerStatus = GatewayScannerStatus.error;
        _scanStatus = message;
      }
    });
  }

  Future<void> _connect(
    DeviceDescriptor descriptor, {
    bool reconnect = false,
  }) async {
    final controller = context.read<ConnectionController>();
    setState(() {
      _handlingScan = true;
      _scannerActive = false;
      _scannerStatus = GatewayScannerStatus.connecting;
      _scanStatus = 'Connecting to device';
      _feedback = descriptor.mode == TransportType.ble
          ? 'Waiting for the gateway to advertise (up to 60s)...'
          : null;
      _feedbackIsError = false;
    });
    await _pauseScanner();
    final success = await controller.connect(descriptor, reconnect: reconnect);
    if (!mounted) return;
    if (success) {
      setState(() {
        _scannerStatus = GatewayScannerStatus.connected;
        _scanStatus = 'Connected - opening calibration';
      });
      await _showConnectedDialog(controller.deviceName(descriptor));
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const CalibrationScreen()),
      );
    } else {
      _showFeedback(
        _friendlyConnectionError(controller.errorMessage),
        error: true,
      );
    }
    if (mounted) {
      setState(() => _handlingScan = false);
      // A Data Matrix acceptance remains locked until an explicit restart.
      // Other existing connection flows may resume only after their route has
      // fully completed and the Scanner tab is visible again.
      await _resumeScannerIfEligible();
    }
  }

  Future<void> _showConnectedDialog(String deviceId) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      icon: Icon(
        Icons.check_circle,
        color: Theme.of(context).colorScheme.primary,
        size: 40,
      ),
      title: const Text('Connection successful'),
      content: Text('Connected to $deviceId.'),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Continue'),
        ),
      ],
    ),
  );

  String _friendlyConnectionError(String? message) {
    if (message?.contains('permission') ?? false) {
      return 'Bluetooth permission is required to connect to this gateway.';
    }
    if (message?.contains('not found') ?? false) {
      return 'That gateway was not found nearby. Try again.';
    }
    if (message?.contains('does not match') ?? false) {
      return 'The gateway found on Wi-Fi does not match the scanned device.';
    }
    return 'Could not connect to that gateway. Please try again.';
  }

  Future<void> _wifiDiscovery() async {
    _foregroundRouteOperations++;
    unawaited(_pauseScanner());
    try {
      if (!mounted) return;
      final result = await showModalBottomSheet<DeviceDescriptor>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const _WifiDiscoverySheet(),
      );
      if (!mounted) return;
      if (result != null) {
        await _connect(result);
      }
    } finally {
      _foregroundRouteOperations--;
      await _resumeScannerIfEligible();
    }
  }

  Future<void> _openBluetooth() async {
    unawaited(_pauseScanner());
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ProgrammerHomeScreen()),
    );
    await _resumeScannerIfEligible();
  }

  Future<void> _openLiveData() async {
    unawaited(_pauseScanner());
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              user == null ? const LoginScreen() : const LiveDataViewerScreen(),
        ),
      );
    } catch (_) {
      if (mounted) {
        _showFeedback(
          'Firebase is unavailable. Check the app configuration and try again.',
          error: true,
        );
      }
    } finally {
      await _resumeScannerIfEligible();
    }
  }

  void _onCameraReady() {
    if (!mounted || !_scannerActive || _scanGate.isLocked) return;
    setState(() {
      _scannerStatus = GatewayScannerStatus.scanning;
      _scanStatus = 'Hold steady — move slightly closer or farther away';
    });
  }

  void _onCameraError() {
    if (!mounted || _scannerStatus == GatewayScannerStatus.cameraUnavailable) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _scannerActive = false;
        _cameraFailure = true;
        _scannerStatus = GatewayScannerStatus.cameraUnavailable;
        _scanStatus = 'Camera is unavailable. Check access and retry.';
      });
      unawaited(_pauseScanner());
    });
  }

  Future<void> _pauseScanner() async {
    if (!mounted || !_scannerActive) return;
    setState(() => _scannerActive = false);
    // ReaderWidget owns the CameraX controller. Let Flutter dispose the
    // widget before a new scanner session can be mounted.
    await WidgetsBinding.instance.endOfFrame;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appRouteObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ConnectionController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Theme(
      data: theme.copyWith(
        cardTheme: theme.cardTheme.copyWith(
          color: scheme.surfaceContainerHigh.withValues(
            alpha: isDark ? .82 : .95,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            backgroundColor: scheme.surfaceContainerHigh.withValues(
              alpha: isDark ? .78 : .92,
            ),
            minimumSize: const Size(0, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .8)),
          ),
        ),
      ),
      child: Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('Connect Ulink Gateway'),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu),
            tooltip: 'Open menu',
            onPressed: () => context
                .findRootAncestorStateOfType<ScaffoldState>()
                ?.openDrawer(),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          gradient: RadialGradient(
            center: const Alignment(-.48, -1.08),
            radius: 1.08,
            colors: [
              scheme.primary.withValues(alpha: isDark ? .30 : .15),
              scheme.surface,
            ],
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, kToolbarHeight + 22, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Choose a connection method',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              GatewayConnectionCard(
                icon: Icons.qr_code_2,
                title: 'Scan Data Matrix',
                subtitle: 'Point the camera at the device Data Matrix code',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ScannerStatusChip(
                      status: _scannerStatus,
                      message: _scanStatus,
                    ),
                    const SizedBox(height: 12),
                    _ScannerPreview(
                      cameraAllowed: _cameraAllowed,
                      scannerActive: _scannerActive,
                      onDetect: _onCapture,
                      onCameraReady: _onCameraReady,
                      onCameraError: _onCameraError,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Keep the full Data Matrix code inside the frame',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'For small Data Matrix codes, hold the phone steady and '
                      'adjust distance until the code is sharp.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: _handlingScan ? null : _openBluetooth,
                  icon: const Icon(Icons.bluetooth),
                  label: const Text('Connect via Bluetooth'),
                ),
              ),
              if (controller.lastDevice case final last?) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    onPressed: _handlingScan
                        ? null
                        : () => _connect(last, reconnect: true),
                    icon: const Icon(Icons.link),
                    label: Text('Reconnect to ${last.deviceId}'),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Text('Utility actions', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              GatewayActionButton(
                onPressed: _handlingScan ? null : _wifiDiscovery,
                icon: Icons.wifi_find,
                label: 'Discover via Wi-Fi instead',
              ),
              const SizedBox(height: 8),
              GatewayActionButton(
                onPressed: _handlingScan ? null : _restartScanner,
                icon: Icons.refresh,
                label: 'Restart scanner',
              ),
              const SizedBox(height: 8),
              // This preserves the established Program a Device route exactly.
              GatewayActionButton(
                onPressed: _handlingScan
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ProgrammerHomeScreen(),
                        ),
                      ),
                onBeforePressed: () async {
                  unawaited(_pauseScanner());
                },
                icon: Icons.settings_input_antenna,
                label: 'Program a Device',
              ),
              const SizedBox(height: 8),
              GatewayActionButton(
                onPressed: _openLiveData,
                icon: Icons.cloud_outlined,
                label: 'View Live Data',
              ),
              if (AppConfig.demoMode) ...[
                const SizedBox(height: 8),
                GatewayActionButton(
                  onPressed: _handlingScan
                      ? null
                      : () => _connect(
                          DeviceDescriptor.fromScannedPayload(
                            DeviceContract.testStatusPayload['deviceId']!
                                as String,
                            barcode: false,
                          ),
                        ),
                  icon: Icons.science,
                  label: 'Use demo gateway',
                ),
              ],
              if (_feedback case final feedback?) ...[
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Row(
                    children: [
                      Icon(
                        _feedbackIsError ? Icons.error_outline : Icons.verified,
                        color: _feedbackIsError
                            ? theme.colorScheme.error
                            : theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          feedback,
                          style: TextStyle(
                            color: _feedbackIsError
                                ? theme.colorScheme.error
                                : theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
          ),
        ),
      ),
    );
  }
}

class _ScannerPreview extends StatelessWidget {
  const _ScannerPreview({
    required this.cameraAllowed,
    required this.scannerActive,
    required this.onDetect,
    required this.onCameraReady,
    required this.onCameraError,
  });

  final bool cameraAllowed;
  final bool scannerActive;
  final ValueChanged<Code> onDetect;
  final VoidCallback onCameraReady;
  final VoidCallback onCameraError;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(
        color: Colors.black,
        child: cameraAllowed && scannerActive
            ? LayoutBuilder(
                builder: (context, constraints) => Stack(
                  fit: StackFit.expand,
                  children: [
                    ReaderWidget(
                      codeFormat: Format.dataMatrix,
                      resolution: ResolutionPreset.high,
                      lensDirection: CameraLensDirection.back,
                      cropPercent: 0,
                      tryHarder: true,
                      tryRotate: true,
                      tryInverted: false,
                      showScannerOverlay: false,
                      showGallery: false,
                      showToggleCamera: false,
                      showFlashlight: true,
                      onScan: onDetect,
                      onControllerCreated: (_, error) {
                        if (error != null) {
                          onCameraError();
                        } else {
                          onCameraReady();
                        }
                      },
                    ),
                    ScannerOverlay(
                      size: constraints.maxWidth * .78,
                      scanning: false,
                    ),
                  ],
                ),
              )
            : _ScannerMessage(
                icon: Icons.camera_alt_outlined,
                message: cameraAllowed
                    ? 'Scanner is paused.'
                    : 'Allow camera access to scan a gateway.',
              ),
      ),
    ),
  );
}

class _ScannerMessage extends StatelessWidget {
  const _ScannerMessage({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _WifiDiscoverySheet extends StatefulWidget {
  const _WifiDiscoverySheet();

  @override
  State<_WifiDiscoverySheet> createState() => _WifiDiscoverySheetState();
}

class _WifiDiscoverySheetState extends State<_WifiDiscoverySheet> {
  late Future<List<DiscoveredGateway>> _results = WifiGatewayDiscovery()
      .discover();
  final _deviceId = TextEditingController();
  final _ip = TextEditingController();
  final _port = TextEditingController(text: '80');

  void _retry() {
    context.read<ConnectionController>().refreshDeviceNames();
    setState(() => _results = WifiGatewayDiscovery().discover());
  }

  void _manualConnect() {
    final id = _deviceId.text.trim().toUpperCase();
    final ip = _ip.text.trim();
    final port = int.tryParse(_port.text.trim());
    if (!DeviceContract.deviceIdPattern.hasMatch(id) ||
        !DeviceDescriptor.isValidIpv4(ip) ||
        port == null ||
        port < 1 ||
        port > 65535) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid gateway ID, IP address, and port.'),
        ),
      );
      return;
    }
    Navigator.pop(
      context,
      DeviceDescriptor(
        mode: TransportType.wifi,
        deviceId: id,
        gatewayId: id,
        ip: ip,
        port: port,
      ),
    );
  }

  @override
  void dispose() {
    _deviceId.dispose();
    _ip.dispose();
    _port.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ConnectionController>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              Text(
                'Ulink gateways on Wi-Fi',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              const Text(
                'Searching the local network with mDNS (_ulink._tcp.local).',
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<DiscoveredGateway>>(
                future: _results,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final gateways = snapshot.data ?? [];
                  if (gateways.isEmpty) {
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.wifi_off),
                        title: const Text('No advertised gateways found'),
                        subtitle: const Text(
                          'Use manual connection below or scan again.',
                        ),
                        trailing: IconButton(
                          onPressed: _retry,
                          icon: const Icon(Icons.refresh),
                          tooltip: 'Search again',
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: gateways
                        .map(
                          (gateway) => Card(
                            child: ListTile(
                              leading: const Icon(Icons.router),
                              title: Text(
                                controller.deviceName(gateway.descriptor),
                              ),
                              subtitle: Text(
                                '${gateway.descriptor.ip}:${gateway.descriptor.port} - ${gateway.batteryCount ?? '?'} batteries',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () =>
                                  Navigator.pop(context, gateway.descriptor),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
              const SizedBox(height: 18),
              Text(
                'Manual fallback',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _deviceId,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Gateway ID',
                  hintText: 'ULINK-GW-TEST01',
                  filled: true,
                  fillColor: colors.surface.withValues(alpha: .5),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ip,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'IP address',
                        hintText: '192.168.1.42',
                        filled: true,
                        fillColor: colors.surface.withValues(alpha: .5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: _port,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Port',
                        filled: true,
                        fillColor: colors.surface.withValues(alpha: .5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _manualConnect,
                child: const Text('Connect manually'),
              ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
