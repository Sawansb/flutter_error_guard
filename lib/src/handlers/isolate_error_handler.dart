import '../core/error_manager.dart';
import 'isolate_error_handler_stub.dart'
    if (dart.library.isolate) 'isolate_error_handler_io.dart'
    as impl;
import 'isolate_monitor_types.dart';

/// Layer 5 error handler: forwards uncaught errors from explicitly monitored
/// child isolates to the main isolate's [ErrorManager].
///
/// Independently spawned isolates do not share error handlers automatically;
/// callers must explicitly monitor them using [monitorIsolate] or
/// [spawnMonitored].
class IsolateErrorHandler {
  final impl.PlatformIsolateErrorHandler _delegate;

  /// Creates an [IsolateErrorHandler] wired to [manager].
  IsolateErrorHandler(ErrorManager manager)
    : _delegate = impl.PlatformIsolateErrorHandler(manager);

  /// Whether child isolate monitoring is supported on the active platform.
  static bool get isSupported => impl.isIsolateMonitoringSupported;

  /// Attaches an error listener to an already-spawned [isolate].
  IsolateMonitorSubscription monitorIsolate(
    Object isolate, {
    String? debugName,
    bool autoCloseOnExit = true,
  }) {
    return _delegate.monitorIsolate(
      isolate,
      debugName: debugName,
      autoCloseOnExit: autoCloseOnExit,
    );
  }

  /// Spawns a monitored child isolate with error listeners attached prior to
  /// resuming execution so early startup errors are captured.
  Future<MonitoredIsolate> spawnMonitored<T>(
    void Function(T message) entryPoint,
    T message, {
    String? debugName,
    bool errorsAreFatal = true,
    bool autoCloseOnExit = true,
  }) {
    return _delegate.spawnMonitored<T>(
      entryPoint,
      message,
      debugName: debugName,
      errorsAreFatal: errorsAreFatal,
      autoCloseOnExit: autoCloseOnExit,
    );
  }

  /// Cancels all active isolate monitoring subscriptions.
  Future<void> disposeAll() => _delegate.disposeAll();
}
