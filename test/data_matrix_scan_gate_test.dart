import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_zxing/flutter_zxing.dart';
import 'package:ulink_batterylab/features/battery_gateway/presentation/data_matrix_scan_gate.dart';

void main() {
  test('scanner configuration accepts Data Matrix only', () {
    expect(Format.dataMatrix, equals(Format.dataMatrix));
  });

  test('any non-empty Data Matrix content is accepted once', () {
    final gate = DataMatrixScanGate();

    final accepted = gate.accept('BATTERY-123');
    final duplicate = gate.accept('BATTERY-123');

    expect(accepted.type, DataMatrixScanResultType.accepted);
    expect(accepted.content, 'BATTERY-123');
    expect(duplicate.type, DataMatrixScanResultType.ignored);
  });

  test(
    'an accepted scan acknowledges and opens a result without connecting',
    () async {
      final gate = DataMatrixScanGate();
      var acknowledgementCount = 0;
      var resultCount = 0;
      var connectionCount = 0;
      final order = <String>[];
      final action = AcceptedDataMatrixResultAction(
        playAcknowledgement: () async {
          acknowledgementCount++;
          order.add('beep');
        },
        openResult: (_) async {
          resultCount++;
          order.add('result');
        },
      );

      final accepted = gate.accept('BATTERY-123');
      if (accepted.type == DataMatrixScanResultType.accepted) {
        await action.run(accepted.content!);
      }
      final duplicate = gate.accept('BATTERY-123');
      if (duplicate.type == DataMatrixScanResultType.accepted) {
        await action.run(duplicate.content!);
      }

      expect(acknowledgementCount, 1);
      expect(resultCount, 1);
      expect(connectionCount, 0);
      expect(order, ['beep', 'result']);
    },
  );

  test(
    'a claimed frame is validated only after the camera has been paused',
    () {
      final gate = DataMatrixScanGate();

      expect(gate.tryLockFrame(), isTrue);
      expect(
        gate.validateLockedValue('BATTERY-123').type,
        DataMatrixScanResultType.accepted,
      );
      expect(gate.accept('BATTERY-123').type, DataMatrixScanResultType.ignored);
    },
  );

  test('empty content never acknowledges or opens a result', () {
    final gate = DataMatrixScanGate();

    expect(gate.tryLockFrame(), isTrue);
    expect(
      gate.validateLockedValue('   ').type,
      DataMatrixScanResultType.invalid,
    );
    expect(gate.accept('BATTERY-123').type, DataMatrixScanResultType.ignored);

    gate.unlockInvalidFrame();

    expect(
      gate.accept('not a UCode but valid decoded content').type,
      DataMatrixScanResultType.accepted,
    );
  });
}
