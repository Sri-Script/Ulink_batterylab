/// Presentation-only guard for camera callbacks.
///
/// A camera can report the same symbol in several consecutive frames. This
/// accepts exactly one frame until the person explicitly starts another scan.
class DataMatrixScanGate {
  bool _locked = false;

  bool get isLocked => _locked;

  /// Atomically claims the current camera frame before any asynchronous camera
  /// or result-navigation work starts. The payload is deliberately checked later,
  /// after the active camera session has been paused.
  bool tryLockFrame() {
    if (_locked) return false;
    _locked = true;
    return true;
  }

  /// Validates a value from a frame which has already been claimed with
  /// [tryLockFrame]. The Content screen accepts every non-empty Data Matrix
  /// payload; it is intentionally not a device-connection entry point.
  DataMatrixScanResult validateLockedValue(String? rawValue) {
    final raw = rawValue?.trim();
    if (raw == null || raw.isEmpty) {
      return const DataMatrixScanResult.invalid();
    }

    return DataMatrixScanResult.accepted(raw);
  }

  /// Convenience entry point for focused tests and non-camera callers.
  DataMatrixScanResult accept(String? rawValue) {
    if (!tryLockFrame()) return const DataMatrixScanResult.ignored();
    return validateLockedValue(rawValue);
  }

  /// Invalid frames are only locked during a controlled debounce. A valid
  /// accepted frame remains locked until an explicit Restart scanner action.
  void unlockInvalidFrame() => _locked = false;

  void reset() => _locked = false;
}

enum DataMatrixScanResultType { accepted, invalid, ignored }

class DataMatrixScanResult {
  const DataMatrixScanResult._(this.type, [this.content]);

  const DataMatrixScanResult.accepted(String content)
    : this._(DataMatrixScanResultType.accepted, content);

  const DataMatrixScanResult.invalid()
    : this._(DataMatrixScanResultType.invalid);

  const DataMatrixScanResult.ignored()
    : this._(DataMatrixScanResultType.ignored);

  final DataMatrixScanResultType type;
  final String? content;
}

/// Performs the accepted-scan sequence in its required order. A successful
/// Data Matrix only opens decoded content. It never starts a device connection.
class AcceptedDataMatrixResultAction {
  const AcceptedDataMatrixResultAction({
    required this.playAcknowledgement,
    required this.openResult,
  });

  final Future<void> Function() playAcknowledgement;
  final Future<void> Function(String content) openResult;

  Future<void> run(String content) async {
    await playAcknowledgement();
    await openResult(content);
  }
}
