/// Exception wrapper representing an uncaught error forwarded from a child isolate.
///
/// Dart isolate error listeners receive serialized strings rather than the
/// original exception instance because objects cannot generally cross isolate
/// memory boundaries unchanged.
class RemoteIsolateException implements Exception {
  /// String representation of the original exception thrown in the child isolate.
  final String errorDescription;

  /// Optional debug name of the monitored child isolate.
  final String? isolateDebugName;

  /// Creates a [RemoteIsolateException].
  const RemoteIsolateException(this.errorDescription, {this.isolateDebugName});

  @override
  String toString() {
    if (isolateDebugName != null && isolateDebugName!.isNotEmpty) {
      return 'RemoteIsolateException($isolateDebugName): $errorDescription';
    }
    return 'RemoteIsolateException: $errorDescription';
  }
}

/// Active subscription monitoring uncaught errors from a child isolate.
abstract class IsolateMonitorSubscription {
  /// Whether this subscription is still active and listening for errors.
  bool get isActive;

  /// Stops monitoring the isolate and closes underlying receive ports.
  Future<void> cancel();
}

/// Result of spawning an isolate with error monitoring attached from startup.
class MonitoredIsolate {
  /// The spawned isolate instance (`dart:isolate` `Isolate` on native/VM).
  final Object isolate;

  /// Subscription managing the attached error and exit listeners.
  final IsolateMonitorSubscription subscription;

  /// Creates a [MonitoredIsolate].
  const MonitoredIsolate({required this.isolate, required this.subscription});
}
