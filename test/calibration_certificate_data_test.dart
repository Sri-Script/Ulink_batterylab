import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ulink_batterylab/models/calibration_log_entry.dart';
import 'package:ulink_batterylab/services/calibration_certificate_data.dart';

CalibrationLogEntry record({
  String action = 'CAL_VOLT',
  String status = 'success',
  String? value,
}) => CalibrationLogEntry(
  id: 7,
  deviceId: 'BATTERY-001',
  action: action,
  value:
      value ??
      jsonEncode({
        'true_volt': 3.70,
        'detected_volt': 3.68,
        'calibrated_volt': 3.70,
        'volt_factor': 1.005,
      }),
  timestamp: DateTime.utc(2026, 10, 15, 13, 30),
  direction: 'command',
  status: status,
);

void main() {
  test(
    'accepts only a successful committed CAL_VOLT response with all values',
    () {
      final value = VerifiedVoltageCalibration.tryFrom(record());
      expect(value, isNotNull);
      expect(value!.referenceVoltage, 3.70);
    },
  );

  test(
    'does not infer certificate eligibility from a historical voltage row',
    () {
      expect(
        VerifiedVoltageCalibration.tryFrom(record(action: 'volt')),
        isNull,
      );
      expect(
        VerifiedVoltageCalibration.tryFrom(record(status: 'error')),
        isNull,
      );
      expect(
        VerifiedVoltageCalibration.tryFrom(
          record(value: '{"detected_volt":3.68}'),
        ),
        isNull,
      );
    },
  );
}
