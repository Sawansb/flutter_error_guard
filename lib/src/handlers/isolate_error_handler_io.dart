import 'dart:async';
import 'dart:isolate';

import '../core/error_manager.dart';
import '../models/app_error_type.dart';
import '../models/error_severity.dart';
import '../models/error_source.dart';
import 'isolate_monitor_types.dart';

/// Whether `dart:isolate` monitoring is supported on the current platform.
const bool isIsolateMonitoringSupported = true;

/// VM/native implementation of child isolate error monitoring.
class PlatformIsolateErrorHandler {
  final ErrorManager _manager;
  final Set<_IoIsolateMonitorSubscription> _activeSubscriptions = {};

  /// Creates a [PlatformIsolateErrorHandler] wired to [_manager].
  PlatformIsolateErrorHandler(this._manager);

  /// Attaches an error listener to an existing [Isolate].
  IsolateMonitorSubscription monitorIsolate(
    Object isolate, {
    String? debugName,
    bool autoCloseOnExit = true,
  }) {
    if (isolate is! Isolate) {
      throw ArgumentError.value(
        isolate,
        'isolate',
        'Expected a dart:isolate Isolate instance.',
      );
    }

    final errorPort = ReceivePort();
    ReceivePort? exitPort;
    late final _IoIsolateMonitorSubscription subscription;

    final resolvedName = debugName ?? isolate.debugName;

    errorPort.listen((dynamic payload) {
      _handleIsolatePayload(payload, isolateDebugName: resolvedName);
    });

    isolate.addErrorListener(errorPort.sendPort);

    if (autoCloseOnExit) {
      exitPort = ReceivePort();
      exitPort.listen((_) {
        unawaited(subscription.cancel());
      });
      isolate.addOnExitListener(exitPort.sendPort);
    }

    subscription = _IoIsolateMonitorSubscription(
      isolate: isolate,
      errorPort: errorPort,
      exitPort: exitPort,
      onDisposed: () => _activeSubscriptions.remove(subscription),
    );
    _activeSubscriptions.add(subscription);
    return subscription;
  }

  /// Spawns a child isolate paused, attaches error monitoring, and resumes it
  /// so startup exceptions are never missed.
  Future<MonitoredIsolate> spawnMonitored<T>(
    void Function(T message) entryPoint,
    T message, {
    String? debugName,
    bool errorsAreFatal = true,
    bool autoCloseOnExit = true,
  }) async {
    final isolate = await Isolate.spawn<T>(
      entryPoint,
      message,
      paused: true,
      errorsAreFatal: errorsAreFatal,
      debugName: debugName,
    );

    final subscription = monitorIsolate(
      isolate,
      debugName: debugName,
      autoCloseOnExit: autoCloseOnExit,
    );

    final capability = isolate.pauseCapability;
    if (capability != null) {
      isolate.resume(capability);
    }

    return MonitoredIsolate(isolate: isolate, subscription: subscription);
  }

  /// Cancels all active isolate monitoring subscriptions and closes their ports.
  Future<void> disposeAll() async {
    final copy = List<_IoIsolateMonitorSubscription>.from(_activeSubscriptions);
    for (final subscription in copy) {
      await subscription.cancel();
    }
    _activeSubscriptions.clear();
  }

  void _handleIsolatePayload(dynamic payload, {String? isolateDebugName}) {
    String errorText = 'Uncaught child isolate error';
    StackTrace? stackTrace;

    if (payload is List && payload.isNotEmpty) {
      final rawError = payload[0];
      if (rawError != null) {
        errorText = rawError.toString();
      }
      if (payload.length > 1 && payload[1] != null) {
        final rawStack = payload[1].toString();
        if (rawStack.isNotEmpty) {
          stackTrace = StackTrace.fromString(rawStack);
        }
      }
    } else if (payload != null) {
      errorText = payload.toString();
    }

    _manager.handleError(
      RemoteIsolateException(errorText, isolateDebugName: isolateDebugName),
      stackTrace: stackTrace,
      source: ErrorSource.isolate,
      explicitType: AppErrorType.isolate,
      explicitSeverity: ErrorSeverity.critical,
      message: errorText,
    );
  }
}

class _IoIsolateMonitorSubscription implements IsolateMonitorSubscription {
  final Isolate _isolate;
  final ReceivePort _errorPort;
  final ReceivePort? _exitPort;
  final void Function() _onDisposed;
  bool _isActive = true;

  _IoIsolateMonitorSubscription({
    required Isolate isolate,
    required ReceivePort errorPort,
    required ReceivePort? exitPort,
    required void Function() onDisposed,
  }) : _isolate = isolate,
       _errorPort = errorPort,
       _exitPort = exitPort,
       _onDisposed = onDisposed;

  @override
  bool get isActive => _isActive;

  @override
  Future<void> cancel() async {
    if (!_isActive) {
      return;
    }
    _isActive = false;

    try {
      _isolate.removeErrorListener(_errorPort.sendPort);
    } catch (_) {
      // Isolate may already have terminated.
    }

    final exitPort = _exitPort;
    if (exitPort != null) {
      try {
        _isolate.removeOnExitListener(exitPort.sendPort);
      } catch (_) {
        // Isolate may already have terminated.
      }
      exitPort.close();
    }

    _errorPort.close();
    _onDisposed();
  }
}
