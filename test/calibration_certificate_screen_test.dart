import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ulink_batterylab/models/calibration_log_entry.dart';
import 'package:ulink_batterylab/screens/calibration_certificate_screen.dart';

void main() {
  testWidgets('shows a Material certificate workflow for a verified record', (
    tester,
  ) async {
    final record = CalibrationLogEntry(
      id: 9,
      deviceId: 'BATTERY-101',
      action: 'CAL_VOLT',
      value: jsonEncode({
        'true_volt': 3.7,
        'detected_volt': 3.68,
        'calibrated_volt': 3.7,
        'volt_factor': 1.005,
      }),
      timestamp: DateTime.utc(2026, 10, 15),
      direction: 'command',
      status: 'success',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: CalibrationCertificateScreen(record: record, nodeRole: 'MASTER'),
      ),
    );
    expect(find.text('Generate certificate'), findsOneWidget);
    expect(find.text('Verified voltage calibration'), findsOneWidget);
    expect(find.text('Issuer name'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pump();
    expect(find.text('Generate certificate PDF'), findsOneWidget);
  });
}
