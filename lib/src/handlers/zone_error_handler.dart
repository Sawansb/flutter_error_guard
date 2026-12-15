import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/error_manager.dart';
import '../models/error_source.dart';

/// Callback invoked when an uncaught error is trapped by a guarded [Zone].
typedef ZoneErrorCallback = void Function(Object error, StackTrace stackTrace);

/// Layer 4 error handler: provides explicit opt-in `runZonedGuarded` execution.
///
/// Flutter checks that `WidgetsFlutterBinding.ensureInitialized()` and `runApp()`
/// run in the same [Zone]. Always start the guarded zone at application startup
/// before initializing Flutter bindings, rather than wrapping individual widgets
/// or calling `runZonedGuarded` after binding initialization.
class ZoneErrorHandler {
  final ErrorManager _manager;

  /// Creates a [ZoneErrorHandler] wired to [_manager].
  ZoneErrorHandler(this._manager);

  /// Runs [body] inside a guarded [Zone] that forwards uncaught synchronous and
  /// asynchronous errors to [_manager].
  ///
  /// If [onZoneError] is supplied, it is invoked after centralized error
  /// handling (exceptions inside [onZoneError] are caught and ignored to prevent
  /// secondary zone loops).
  R? runGuarded<R>(
    R Function() body, {
    ZoneSpecification? zoneSpecification,
    Map<Object?, Object?>? zoneValues,
    ZoneErrorCallback? onZoneError,
  }) {
    return runZonedGuarded<R>(
      body,
      (error, stackTrace) {
        _manager.handleError(
          error,
          stackTrace: stackTrace,
          source: ErrorSource.zone,
        );

        if (onZoneError != null) {
          try {
            onZoneError(error, stackTrace);
          } catch (callbackError) {
            if (_manager.config.enableDebugLogs) {
              debugPrint(
                '[flutter_error_guard] Exception inside onZoneError callback: '
                '${callbackError.runtimeType}',
              );
            }
          }
        }
      },
      zoneValues: zoneValues,
      zoneSpecification: zoneSpecification,
    );
  }
}
