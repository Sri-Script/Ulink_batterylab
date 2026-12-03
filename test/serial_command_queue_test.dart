import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ulink_batterylab/services/serial_command_queue.dart';

void main() {
  test('serializes overlapping commands in arrival order', () async {
    final queue = SerialCommandQueue();
    final order = <String>[];
    final gate = Completer<void>();

    final first = queue.schedule(() async {
      order.add('first-start');
      await gate.future;
      order.add('first-end');
      return 'first';
    });
    final second = queue.schedule(() async {
      order.add('second');
      return 'second';
    });

    await Future<void>.delayed(Duration.zero);
    expect(order, ['first-start']);
    gate.complete();
    expect(await first, 'first');
    expect(await second, 'second');
    expect(order, ['first-start', 'first-end', 'second']);
  });

  test('invalidates commands that have not started after disconnect', () async {
    final queue = SerialCommandQueue();
    final gate = Completer<void>();
    final first = queue.schedule(() => gate.future);
    final queued = queue.schedule(() async => 'should not run');
    final queuedExpectation = expectLater(queued, throwsA(isA<StateError>()));

    await Future<void>.delayed(Duration.zero);
    queue.invalidate();
    gate.complete();
    await first;
    await queuedExpectation;
  });
}
