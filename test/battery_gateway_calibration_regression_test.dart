import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ulink_batterylab/models/device_descriptor.dart';
import 'package:ulink_batterylab/providers/connection_controller.dart';
import 'package:ulink_batterylab/screens/calibration_screen.dart';
import 'package:ulink_batterylab/services/device_connection.dart' as device;

void main() {
  testWidgets(
    'existing calibration screen remains available to a connected gateway',
    (tester) async {
      final controller = ConnectionController()
        ..descriptor = const DeviceDescriptor(
          mode: TransportType.ble,
          deviceId: 'BATTERY-123',
        )
        ..connectionState = device.ConnectionState.connected;

      await tester.pumpWidget(
        ChangeNotifierProvider<ConnectionController>.value(
          value: controller,
          child: const MaterialApp(home: CalibrationScreen()),
        ),
      );

      expect(find.byType(CalibrationScreen), findsOneWidget);
      expect(find.text('Calibration'), findsOneWidget);
    },
  );
}
