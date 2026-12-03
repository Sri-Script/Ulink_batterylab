import 'dart:convert';

import '../models/calibration_log_entry.dart';

/// A certificate can only use the successful response that was committed for
/// an explicit CAL_VOLT command; a history row by itself is not sufficient.
class VerifiedVoltageCalibration {
  const VerifiedVoltageCalibration({
    required this.record,
    required this.referenceVoltage,
    required this.detectedVoltage,
    required this.calibratedVoltage,
    required this.factor,
  });

  final CalibrationLogEntry record;
  final double referenceVoltage;
  final double detectedVoltage;
  final double calibratedVoltage;
  final double factor;

  static VerifiedVoltageCalibration? tryFrom(CalibrationLogEntry record) {
    if (record.action.toUpperCase() != 'CAL_VOLT' ||
        record.direction != 'command' ||
        record.status.toLowerCase() != 'success' ||
        record.value == null) {
      return null;
    }
    try {
      final decoded = jsonDecode(record.value!);
      if (decoded is! Map ||
          decoded['ok'] == false ||
          decoded['success'] == false ||
          decoded['error'] != null) {
        return null;
      }
      double? value(List<String> keys) {
        for (final key in keys) {
          final candidate = decoded[key];
          if (candidate is num) return candidate.toDouble();
          final parsed = double.tryParse(candidate?.toString() ?? '');
          if (parsed != null) return parsed;
        }
        return null;
      }

      final reference = value(const [
        'true_volt',
        'true_voltage',
        'volt_true_ref',
      ]);
      final detected = value(const [
        'detected_volt',
        'detected_voltage',
        'detectedVoltage',
      ]);
      final factor = value(const ['volt_factor', 'voltage_factor']);
      final calibrated = value(const ['calibrated_volt', 'calibrated_voltage']);
      if (reference == null ||
          detected == null ||
          factor == null ||
          calibrated == null) {
        return null;
      }
      return VerifiedVoltageCalibration(
        record: record,
        referenceVoltage: reference,
        detectedVoltage: detected,
        calibratedVoltage: calibrated,
        factor: factor,
      );
    } on FormatException {
      return null;
    }
  }
}
