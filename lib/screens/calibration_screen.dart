import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/device_contract.dart';
import '../providers/connection_controller.dart';
import '../services/device_connection.dart' as device;
import '../services/device_id_generator.dart';
import '../widgets/connection_status_pill.dart';
import 'calibration_history_screen.dart';

class CalibrationScreen extends StatefulWidget {
  const CalibrationScreen({super.key});

  @override
  State<CalibrationScreen> createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends State<CalibrationScreen> {
  final Set<String> _busy = {};
  int _runSession = 0;
  bool _referenceDialogOpen = false;
  bool _terminalResultVisible = false;
  dynamic _lastDetectedTemp;
  dynamic _lastDetectedVoltage;
  String? _generatedDid;
  bool _sendingDid = false;

  void _generateDid() {
    if (_sendingDid) return;
    setState(() => _generatedDid = generateDeviceId(DateTime.now().toUtc()));
  }

  Future<void> _confirmAndSendDid(
    ConnectionController controller,
    String connectedDeviceId,
  ) async {
    final did = _generatedDid;
    if (did == null ||
        _sendingDid ||
        controller.connectionState != device.ConnectionState.connected) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: const Text('Send DID to U-Link?'),
        content: Text(
          'DID: $did\n\nThis will be sent to the connected U-Link: '
          '$connectedDeviceId.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Send DID'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final currentDeviceId = controller.descriptor?.deviceId;
    if (controller.connectionState != device.ConnectionState.connected ||
        currentDeviceId != connectedDeviceId) {
      _message(
        'The connected device changed. Reconnect and try again.',
        error: true,
      );
      return;
    }

    setState(() => _sendingDid = true);
    try {
      // The generic device_id contract preserves the existing BLE/Wi-Fi transport behavior.
      // Firmware must recognize device_id and persist/acknowledge it for end-to-end confirmation.
      // A successful BLE write is transport acceptance, not proof of persistence without a firmware ACK.
      final sent = await controller.write('device_id', did);
      if (!mounted) return;
      if (sent) {
        _message('DID write sent to $connectedDeviceId.');
      } else {
        _message(
          'Could not send the DID to $connectedDeviceId. Please try again.',
          error: true,
        );
      }
    } catch (_) {
      if (mounted) {
        _message(
          'Could not send the DID to $connectedDeviceId. Please try again.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _sendingDid = false);
    }
  }

  Future<void> _run(String key, String command) async {
    if (_busy.isNotEmpty) return;
    final session = ++_runSession;
    final controller = context.read<ConnectionController>();
    setState(() => _busy.add(key));
    try {
      final response = await controller.command(
        command,
        logKey: command.startsWith('CAL_VOLT:') ? 'CAL_VOLT' : key,
      );
      if (!_isCurrentRun(session)) return;
      final decoded = _json(response);
      final failed = _responseIndicatesFailure(response, decoded);
      if (!failed &&
          decoded != null &&
          (command.startsWith('CAL_TEMP') || command.startsWith('CAL_VOLT'))) {
        setState(() {
          if (command.startsWith('CAL_TEMP')) {
            _lastDetectedTemp = _firstValue(decoded, const [
              'detected_temp',
              'detected_temperature',
              'detectedTemp',
            ]);
          } else {
            _lastDetectedVoltage = _firstValue(decoded, const [
              'detected_volt',
              'detected_voltage',
              'detectedVoltage',
            ]);
          }
        });
      }
      if (_isWriteCommand(command)) {
        await _showCommandResult(
          command: command,
          response: response,
          decoded: decoded,
          failed: failed,
        );
      } else {
        _message(response, error: failed);
      }
      if (!_isCurrentRun(session)) return;
      if (!failed && (command == 'GET_CAL' || command.startsWith('RESET_'))) {
        await controller.refreshCalibrationStatus();
      }
    } catch (error) {
      if (!_isCurrentRun(session)) return;
      if (_isWriteCommand(command)) {
        await _showCommandFailure(
          command,
          _friendlyOperationFailure(command, error),
        );
      } else {
        _message(_clean(error), error: true);
      }
    } finally {
      if (_isCurrentRun(session)) setState(() => _busy.remove(key));
    }
  }

  bool _isCurrentRun(int session) => mounted && session == _runSession;

  Future<void> _reference(bool temperature) async {
    if (_busy.isNotEmpty || _referenceDialogOpen) return;
    setState(() => _referenceDialogOpen = true);
    final value = await _askCalibrationReference(temperature);
    if (mounted) setState(() => _referenceDialogOpen = false);
    if (value != null) {
      await _run(
        temperature ? 'temp' : 'volt',
        '${temperature ? 'CAL_TEMP' : 'CAL_VOLT'}:$value',
      );
    }
  }

  Future<String?> _askCalibrationReference(bool temperature) async {
    final textController = TextEditingController();
    final connection = context.read<ConnectionController>();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AnimatedBuilder(
        animation: connection,
        builder: (_, __) {
          final ready = temperature
              ? connection.hasLiveTemperatureReading
              : connection.hasLiveVoltageReading;
          return AlertDialog(
            backgroundColor:
                Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            title: Text(
              'True ${temperature ? 'temperature' : 'voltage'} reference',
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: textController,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    filled: true,
                    fillColor: Theme.of(
                      dialogContext,
                    ).colorScheme.surface.withValues(alpha: .42),
                  ),
                ),
                const SizedBox(height: 12),
                if (ready)
                  const Text('Live reading received. Calibration is ready.')
                else
                  const Row(
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Waiting for a live reading from the device...',
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: !ready
                    ? null
                    : () {
                        final text = textController.text.trim();
                        if (text.isEmpty) return;
                        Navigator.pop(dialogContext, text);
                      },
                child: const Text('Continue'),
              ),
            ],
          );
        },
      ),
    );
    textController.dispose();
    return value;
  }

  Future<String?> _ask(
    String title, {
    String? hint,
    bool allowEmpty = false,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: InputDecoration(
            hintText: hint,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
            filled: true,
            fillColor: Theme.of(
              dialogContext,
            ).colorScheme.surface.withValues(alpha: .42),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isEmpty && !allowEmpty) return;
              Navigator.pop(dialogContext, value);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _serial() async {
    final current = await context.read<ConnectionController>().command(
      'GET_SN',
      logKey: 'serial',
    );
    if (!mounted) return;
    final currentSuffix = current.startsWith('SN:BATTERY-')
        ? current.substring('SN:BATTERY-'.length)
        : '';
    final value = await _askSerialSuffix(currentSuffix);
    if (value == null) return;
    await _run('serial', 'SET_SN:$value');
  }

  Future<void> _renameDevice(ConnectionController connection) async {
    final field = TextEditingController(
      text: connection.deviceName(connection.descriptor!),
    );
    String? error;
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AnimatedBuilder(
        animation: connection,
        builder: (_, __) => StatefulBuilder(
          builder: (_, setDialogState) {
            final connected =
                connection.connectionState == device.ConnectionState.connected;
            final trimmed = field.text.trim();
            final valid = trimmed.isNotEmpty && trimmed.length <= 20;
            return AlertDialog(
              backgroundColor:
                  Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              title: const Text('Rename device'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: field,
                    autofocus: true,
                    enabled: connected,
                    onChanged: (value) => setDialogState(
                      () => error = value.trim().isEmpty
                          ? 'Name cannot be empty.'
                          : value.trim().length > 20
                          ? 'Name must be 20 characters or fewer.'
                          : null,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Device name',
                      errorText: error,
                      filled: true,
                      fillColor: Theme.of(
                        dialogContext,
                      ).colorScheme.surface.withValues(alpha: .42),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  if (!connected)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Device disconnected. Reconnect before renaming.',
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: connected && valid
                      ? () => Navigator.pop(dialogContext, trimmed)
                      : null,
                  child: const Text('Save'),
                ),
              ],
            );
          },
        ),
      ),
    );
    field.dispose();
    if (name == null || !mounted) return;
    try {
      await connection.renameConnectedDevice(name);
    } catch (error) {
      if (mounted) _message(_clean(error), error: true);
    }
  }

  Future<String?> _askSerialSuffix(String initialSuffix) async {
    final field = TextEditingController(text: initialSuffix);
    String? error;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) {
          final suffix = field.text;
          final valid = RegExp(r'^\d{1,3}$').hasMatch(suffix);
          return AlertDialog(
            backgroundColor:
                Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            title: const Text('Serial number'),
            content: TextField(
              controller: field,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (value) => setDialogState(
                () => error = RegExp(r'^\d{1,3}$').hasMatch(value)
                    ? null
                    : 'Enter between 1 and 3 digits.',
              ),
              decoration: InputDecoration(
                prefixText: 'BATTERY-',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                filled: true,
                fillColor: Theme.of(
                  dialogContext,
                ).colorScheme.surface.withValues(alpha: .42),
                helperText:
                    'Enter 1 to 3 digits. Example: 7 becomes BATTERY-007.',
                errorText: error,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: !valid
                    ? null
                    : () {
                        final normalized = suffix.padLeft(3, '0');
                        final serial = 'BATTERY-$normalized';
                        if (!DeviceContract.serialPattern.hasMatch(serial)) {
                          setDialogState(
                            () => error = 'Enter between 1 and 3 digits.',
                          );
                          return;
                        }
                        Navigator.pop(dialogContext, serial);
                      },
                child: const Text('Continue'),
              ),
            ],
          );
        },
      ),
    );
    field.dispose();
    return result;
  }

  Future<void> _clock() async {
    final value = await _ask(
      'Clock',
      hint: 'Blank reads; ISO-8601 sets with UTC offset.',
      allowEmpty: true,
    );
    if (value == null) return;
    if (value.isEmpty) {
      await _run('clock', 'GET_TIME');
      return;
    }
    final timestamp = DateTime.tryParse(value);
    if (timestamp == null) {
      _message(
        'Enter a complete ISO-8601 timestamp, for example 2026-09-03T12:30:00+05:30.',
        error: true,
      );
      return;
    }
    await _run(
      'clock',
      'SET_TIME:${DeviceContract.deviceTimestamp(timestamp)}',
    );
  }

  Future<void> _role() async {
    final current = await context.read<ConnectionController>().command(
      'GET_ROLE',
      logKey: 'role',
    );
    if (!mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: const Text('Node role'),
        content: Text(current),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'MAKE_AVAILABLE'),
            child: const Text('Make available'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 'MAKE_MASTER'),
            child: const Text('Make master'),
          ),
        ],
      ),
    );
    if (choice != null) await _run('role', choice);
  }

  void _message(String message, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message.trim(),
            style: TextStyle(
              color: error
                  ? Theme.of(context).colorScheme.onError
                  : Theme.of(context).colorScheme.onSurface,
            ),
          ),
          backgroundColor: error
              ? Theme.of(context).colorScheme.error
              : Theme.of(context).colorScheme.surfaceContainerHigh,
        ),
      );
  String _clean(Object error) =>
      error.toString().replaceFirst(RegExp(r'^(StateError|Exception):\s*'), '');

  bool _isWriteCommand(String command) =>
      command.startsWith('CAL_TEMP:') ||
      command.startsWith('CAL_VOLT:') ||
      command.startsWith('SET_SN:') ||
      command.startsWith('SET_TIME:') ||
      command == 'MAKE_MASTER' ||
      command == 'MAKE_AVAILABLE' ||
      command.startsWith('RESET_');

  bool _responseIndicatesFailure(
    String response,
    Map<String, dynamic>? decoded,
  ) {
    if (response.trimLeft().toUpperCase().startsWith('ERROR:')) return true;
    if (decoded == null) return false;
    final status = decoded['status']?.toString().toUpperCase();
    final result = decoded['result']?.toString().toUpperCase();
    return decoded['ok'] == false ||
        decoded['success'] == false ||
        decoded['valid'] == false ||
        decoded['reading_valid'] == false ||
        decoded['invalid_reading'] == true ||
        decoded['error'] != null ||
        decoded['errors'] != null ||
        status == 'ERROR' ||
        status == 'FAILED' ||
        status == 'FAILURE' ||
        result == 'ERROR' ||
        result == 'FAILED' ||
        result == 'FAILURE';
  }

  Future<void> _showCommandResult({
    required String command,
    required String response,
    required Map<String, dynamic>? decoded,
    required bool failed,
  }) {
    if (_terminalResultVisible) return Future<void>.value();
    _terminalResultVisible = true;
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        icon: Icon(
          failed ? Icons.error : Icons.check_circle,
          color: failed
              ? Theme.of(dialogContext).colorScheme.error
              : Theme.of(dialogContext).colorScheme.primary,
          size: 40,
        ),
        title: Text(
          failed
              ? (_deviceError(decoded) ?? 'Command failed')
              : 'Sent successfully',
        ),
        content: SingleChildScrollView(
          child: SelectableText(
            'Sent:\n$command\n\nDevice response:\n${_responseDetails(response, decoded)}',
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Continue'),
          ),
        ],
      ),
    ).whenComplete(() => _terminalResultVisible = false);
  }

  Future<void> _showCommandFailure(String command, String error) {
    if (_terminalResultVisible) return Future<void>.value();
    _terminalResultVisible = true;
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        icon: Icon(
          Icons.error,
          color: Theme.of(dialogContext).colorScheme.error,
          size: 40,
        ),
        title: const Text('Command failed'),
        content: Text('Sent: $command\n\n$error'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Continue'),
          ),
        ],
      ),
    ).whenComplete(() => _terminalResultVisible = false);
  }

  String _friendlyOperationFailure(String command, Object error) {
    if (error.toString().contains('Device disconnected')) {
      return 'The device disconnected before ${command.startsWith('CAL_VOLT') ? 'voltage calibration' : 'this operation'} completed. Reconnect and try again.';
    }
    if (command.startsWith('CAL_VOLT')) {
      return 'Voltage calibration was not accepted by the device. Check the reference voltage and live reading, then try again.';
    }
    return 'The device could not complete this operation. Please try again.';
  }

  String _responseDetails(String response, Map<String, dynamic>? decoded) {
    if (decoded == null) return response.trim();
    return const JsonEncoder.withIndent('  ').convert(decoded);
  }

  String? _deviceError(Map<String, dynamic>? decoded) =>
      decoded?['error']?.toString();

  Map<String, dynamic>? _json(String value) {
    try {
      final decoded = jsonDecode(value);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } on FormatException {
      return null;
    }
  }

  dynamic _firstValue(Map<String, dynamic> values, List<String> keys) {
    for (final key in keys) {
      if (values[key] != null) return values[key];
    }
    return null;
  }

  @override
  void dispose() {
    _runSession++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ConnectionController>();
    final descriptor = controller.descriptor;
    if (descriptor == null) {
      return const Scaffold(body: Center(child: Text('No device connected.')));
    }
    final connected =
        controller.connectionState == device.ConnectionState.connected;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          title: Text(controller.deviceName(descriptor)),
          actions: [
            Center(
              child: ConnectionStatusPill(state: controller.connectionState),
            ),
            IconButton(
              onPressed: connected ? () => _renameDevice(controller) : null,
              icon: const Icon(Icons.edit),
              tooltip: 'Rename device',
            ),
            IconButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CalibrationHistoryScreen(),
                ),
              ),
              icon: const Icon(Icons.history),
              tooltip: 'Calibration history',
            ),
            IconButton(
              onPressed: () async {
                await controller.disconnect();
                if (context.mounted) Navigator.pop(context);
              },
              icon: const Icon(Icons.link_off),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(54),
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh.withValues(
                  alpha: isDark ? .78 : .92,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: .72),
                ),
              ),
              child: TabBar(
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                tabs: const [
                  Tab(icon: Icon(Icons.monitor_heart), text: 'Live'),
                  Tab(icon: Icon(Icons.tune), text: 'Calibration'),
                ],
              ),
            ),
          ),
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
            padding: const EdgeInsets.only(top: kToolbarHeight + 54),
            child: TabBarView(
              children: [_live(controller), _actions(connected, controller)],
            ),
          ),
        ),
      ),
    );
  }

  Widget _live(ConnectionController controller) {
    final status = controller.calibrationStatus;
    final statusSerial = _firstValue(
      status ?? const <String, dynamic>{},
      const ['serial', 'serial_number', 'serialNumber'],
    )?.toString();
    Map<String, dynamic>? directReading;
    if (statusSerial != null) {
      for (final reading in controller.liveDevices) {
        if (reading['serial']?.toString() == statusSerial) {
          directReading = reading;
          break;
        }
      }
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _CalibrationHero(
          masterSerial: controller.masterSerial,
          reportingSlaveCount: controller.reportingSlaveCount,
          state: controller.connectionState,
        ),
        const SizedBox(height: 12),
        _CalibrationBlock(
          status: status,
          liveReading: directReading,
          detectedTemp: _lastDetectedTemp,
          detectedVoltage: _lastDetectedVoltage,
        ),
        const SizedBox(height: 20),
        Text('Live devices', style: Theme.of(context).textTheme.titleLarge),
        const Text(
          'Each dot flashes once when that device sends a new reading.',
        ),
        const SizedBox(height: 12),
        if (controller.liveDevices.isEmpty)
          const _CalibrationGlassCard(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Waiting for live data…'),
            ),
          ),
        ...controller.liveDevices.map((reading) {
          final serial = reading['serial']?.toString() ?? 'Unknown serial';
          return _LiveDeviceCard(
            key: ValueKey(serial),
            reading: reading,
            sequence: controller.liveUpdateSequence(serial),
          );
        }),
      ],
    );
  }

  Widget _actions(bool connected, ConnectionController controller) {
    final actions = <_Action>[
      _Action(
        'Calibrate Temperature',
        Icons.thermostat,
        () => _reference(true),
      ),
      _Action('Calibrate Voltage', Icons.bolt, () => _reference(false)),
      _Action(
        'View Calibration Status',
        Icons.fact_check,
        () => _run('status', 'GET_CAL'),
      ),
      _Action(
        'Reset Temperature Calibration',
        Icons.restart_alt,
        () => _run('resetTemp', 'RESET_TEMP_CAL'),
      ),
      _Action(
        'Reset Voltage Calibration',
        Icons.restart_alt,
        () => _run('resetVolt', 'RESET_VOLT_CAL'),
      ),
      _Action(
        'Reset All Calibration',
        Icons.delete_sweep,
        () => _run('resetAll', 'RESET_CAL'),
      ),
      _Action('Serial Number', Icons.tag, _serial),
      _Action('Role', Icons.account_tree, _role),
      _Action('Clock', Icons.schedule, _clock),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Detected values are saved only from the immediately preceding calibration response; firmware does not provide them continuously.',
        ),
        const SizedBox(height: 8),
        _didCard(connected, controller),
        const SizedBox(height: 8),
        ...actions.map(
          (action) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _CalibrationActionTile(
              icon: action.icon,
              title: action.title,
              busy: _busy.isNotEmpty,
              onTap: connected && _busy.isEmpty && !_referenceDialogOpen
                  ? action.run
                  : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _didCard(bool connected, ConnectionController controller) {
    final deviceId = controller.descriptor?.deviceId ?? 'Unknown device';
    return _CalibrationGlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Device ID (DID)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            _CalibrationDotValue(_generatedDid ?? 'No DID generated.'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: connected && !_sendingDid ? _generateDid : null,
                  child: const Text('Generate DID'),
                ),
                FilledButton(
                  onPressed: connected && _generatedDid != null && !_sendingDid
                      ? () => _confirmAndSendDid(controller, deviceId)
                      : null,
                  child: _sendingDid
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Send DID to U-Link'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CalibrationGlassCard extends StatelessWidget {
  const _CalibrationGlassCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh.withValues(
          alpha: theme.brightness == Brightness.dark ? .82 : .94,
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .72)),
      ),
      child: child,
    );
  }
}

class _CalibrationHero extends StatelessWidget {
  const _CalibrationHero({
    required this.masterSerial,
    required this.reportingSlaveCount,
    required this.state,
  });

  final String? masterSerial;
  final int reportingSlaveCount;
  final device.ConnectionState state;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _CalibrationGlassCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.monitor_heart, color: colors.onPrimaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Connected device',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Master: $masterSerial - $reportingSlaveCount slave(s) reporting',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConnectionStatusPill(state: state),
          ],
        ),
      ),
    );
  }
}

class _CalibrationDotValue extends StatelessWidget {
  const _CalibrationDotValue(this.value);

  final String value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: value,
    child: ExcludeSemantics(
      child: Text(
        value,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontFamily: 'monospace',
          fontWeight: FontWeight.w800,
          letterSpacing: .8,
        ),
      ),
    ),
  );
}

class _CalibrationActionTile extends StatelessWidget {
  const _CalibrationActionTile({
    required this.icon,
    required this.title,
    required this.busy,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [colors.primary, colors.tertiary]),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          leading: Icon(icon, color: colors.onPrimary),
          title: Text(title, style: TextStyle(color: colors.onPrimary)),
          trailing: busy
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    color: colors.onPrimary,
                    strokeWidth: 2,
                  ),
                )
              : Icon(Icons.chevron_right, color: colors.onPrimary),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _CalibrationBlock extends StatelessWidget {
  const _CalibrationBlock({
    required this.status,
    required this.liveReading,
    required this.detectedTemp,
    required this.detectedVoltage,
  });
  final Map<String, dynamic>? status;
  final Map<String, dynamic>? liveReading;
  final dynamic detectedTemp;
  final dynamic detectedVoltage;

  dynamic _value(List<String> keys, {dynamic fallback}) {
    for (final key in keys) {
      if (liveReading?[key] != null) return liveReading![key];
      if (status?[key] != null) return status![key];
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) => _CalibrationGlassCard(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: status == null
          ? const Text('Calibration status unavailable.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Calibration status',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                _Field(
                  'Serial Number',
                  _value(const ['serial', 'serial_number', 'serialNumber']),
                ),
                _Field(
                  'Last Cal Temp Ref',
                  _value(const ['temp_true_ref', 'last_cal_temp_ref']),
                ),
                _Field('Temp Factor', _value(const ['temp_factor'])),
                _Field(
                  'Calibrated Temp',
                  _value(const [
                    'temperature',
                    'temp',
                    'temp_calibrated',
                    'calibrated_temp',
                  ]),
                ),
                _Field(
                  'Detected Temp (last calibration run)',
                  detectedTemp,
                  placeholder: 'not measured yet this session',
                ),
                _Field(
                  'Last Cal Volt Ref',
                  _value(const ['volt_true_ref', 'last_cal_volt_ref']),
                ),
                _Field(
                  'Voltage Factor',
                  _value(const ['volt_factor', 'voltage_factor']),
                ),
                _Field(
                  'Calibrated Voltage',
                  _value(const [
                    'voltage',
                    'volt',
                    'volt_calibrated',
                    'calibrated_voltage',
                  ]),
                ),
                _Field(
                  'Detected Voltage (last calibration run)',
                  detectedVoltage,
                  placeholder: 'not measured yet this session',
                ),
              ],
            ),
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {this.placeholder = '—'});
  final String label;
  final dynamic value;
  final String placeholder;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 190,
          child: Text(
            '$label:',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: _isProminent
              ? _CalibrationDotValue(value?.toString() ?? placeholder)
              : Text(value?.toString() ?? placeholder),
        ),
      ],
    ),
  );

  bool get _isProminent =>
      label == 'Serial Number' ||
      label == 'Calibrated Temp' ||
      label == 'Calibrated Voltage';
}

class _LiveDeviceCard extends StatefulWidget {
  const _LiveDeviceCard({
    super.key,
    required this.reading,
    required this.sequence,
  });
  final Map<String, dynamic> reading;
  final int sequence;
  @override
  State<_LiveDeviceCard> createState() => _LiveDeviceCardState();
}

class _LiveDeviceCardState extends State<_LiveDeviceCard> {
  Timer? _timer;
  bool _flashing = false;
  @override
  void initState() {
    super.initState();
    if (widget.sequence > 0) _pulse();
  }

  @override
  void didUpdateWidget(covariant _LiveDeviceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sequence != oldWidget.sequence) _pulse();
  }

  void _pulse() {
    _timer?.cancel();
    if (mounted) setState(() => _flashing = true);
    _timer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _flashing = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reading = widget.reading;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant.withValues(
            alpha: .72,
          ),
        ),
      ),
      child: ListTile(
        leading: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _flashing
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.primary.withValues(alpha: .25),
          ),
        ),
        title: Text(reading['serial']?.toString() ?? 'Unknown serial'),
        subtitle: Text(
          'Calibrated Temp: ${reading['temperature'] ?? reading['temp'] ?? '—'}\nCalibrated Voltage: ${reading['voltage'] ?? reading['volt'] ?? '—'}\nDatetime: ${reading['datetime'] ?? 'UNSYNCED'}',
        ),
        isThreeLine: true,
      ),
    );
  }
}

class _Action {
  const _Action(this.title, this.icon, this.run);
  final String title;
  final IconData icon;
  final VoidCallback run;
}
