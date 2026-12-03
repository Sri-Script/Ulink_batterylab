import 'dart:async';

/// Runs device commands in arrival order and invalidates queued work when the
/// connection it belongs to is no longer usable.
class SerialCommandQueue {
  Future<void> _tail = Future<void>.value();
  int _generation = 0;

  Future<T> schedule<T>(Future<T> Function() operation) {
    final generation = _generation;
    final scheduled = _tail.then<T>((_) {
      if (generation != _generation) throw StateError('Device disconnected.');
      return operation();
    });
    _tail = scheduled.then<void>((_) {}, onError: (_, __) {});
    return scheduled;
  }

  void invalidate() => _generation++;
}
