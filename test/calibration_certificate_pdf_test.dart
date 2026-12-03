import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ulink_batterylab/models/calibration_log_entry.dart';
import 'package:ulink_batterylab/services/calibration_certificate_pdf.dart';

void main() {
  test(
    'generates the required one-page certificate from a verified CAL_VOLT record',
    () async {
      final record = CalibrationLogEntry(
        id: 1,
        deviceId: 'BATTERY-001',
        action: 'CAL_VOLT',
        value: jsonEncode({
          'true_volt': 3.700,
          'detected_volt': 3.712,
          'volt_factor': 0.998,
          'calibrated_volt': 3.700,
        }),
        timestamp: DateTime.utc(2026, 9, 3, 12, 30),
        direction: 'command',
        status: 'success',
      );
      final signature = base64Decode(
        'R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==',
      );

      final bytes = await generateCalibrationCertificatePdf(
        record: record,
        nodeRole: 'MASTER',
        signerName: 'Test Signer',
        signaturePng: signature,
        signedAt: DateTime.utc(2026, 9, 3, 13),
      );

      expect(utf8.decode(bytes.take(4).toList()), '%PDF');
      expect(bytes.length, greaterThan(1000));
    },
  );

  test('refuses a certificate for an unverified history entry', () async {
    final record = CalibrationLogEntry(
      id: 1,
      deviceId: 'BATTERY-001',
      action: 'volt',
      value: '{}',
      timestamp: DateTime.utc(2026, 9, 3),
      direction: 'command',
      status: 'success',
    );
    await expectLater(
      generateCalibrationCertificatePdf(
        record: record,
        nodeRole: 'MASTER',
        signerName: 'Test Signer',
        signaturePng: base64Decode(
          'R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==',
        ),
      ),
      throwsArgumentError,
    );
  });
}
