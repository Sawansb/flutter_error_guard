import '../core/error_manager.dart';
import 'isolate_monitor_types.dart';

/// Whether `dart:isolate` monitoring is supported on the current platform.
const bool isIsolateMonitoringSupported = false;

/// Web/stub implementation where `dart:isolate` is unavailable.
class PlatformIsolateErrorHandler {
  /// Creates a stub [PlatformIsolateErrorHandler].
  PlatformIsolateErrorHandler(ErrorManager manager);

  /// Throws [UnsupportedError] because isolates are not supported on Web.
  IsolateMonitorSubscription monitorIsolate(
    Object isolate, {
    String? debugName,
    bool autoCloseOnExit = true,
  }) {
    throw UnsupportedError(
      'Isolate monitoring is not supported on this platform.',
    );
  }

  /// Throws [UnsupportedError] because isolates are not supported on Web.
  Future<MonitoredIsolate> spawnMonitored<T>(
    void Function(T message) entryPoint,
    T message, {
    String? debugName,
    bool errorsAreFatal = true,
    bool autoCloseOnExit = true,
  }) {
    throw UnsupportedError(
      'Spawning monitored isolates is not supported on this platform.',
    );
  }

  /// No-op cleanup on platforms without isolates.
  Future<void> disposeAll() async {}
}
