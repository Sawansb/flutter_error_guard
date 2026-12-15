import 'dart:ui';

import '../core/error_manager.dart';
import '../models/error_source.dart';

/// Layer 3 error handler: captures uncaught root-isolate errors via
/// [PlatformDispatcher.instance.onError].
class AsyncErrorHandler {
  final ErrorManager _manager;

  ErrorCallback? _previousHandler;
  bool _isInstalled = false;

  /// Creates an [AsyncErrorHandler] wired to [_manager].
  AsyncErrorHandler(this._manager);

  /// Whether this handler is currently registered on
  /// [PlatformDispatcher.instance.onError].
  bool get isInstalled => _isInstalled;

  /// Installs this handler onto [PlatformDispatcher.instance.onError].
  ///
  /// Avoids duplicate installation and preserves any existing callback for
  /// chaining and restoration on [uninstall].
  void install() {
    if (_isInstalled) {
      return;
    }

    final current = PlatformDispatcher.instance.onError;
    if (current == _handlePlatformError) {
      _isInstalled = true;
      return;
    }

    _previousHandler = current;
    PlatformDispatcher.instance.onError = _handlePlatformError;
    _isInstalled = true;
  }

  /// Restores the previously installed [PlatformDispatcher.instance.onError].
  void uninstall() {
    if (!_isInstalled) {
      return;
    }

    if (PlatformDispatcher.instance.onError == _handlePlatformError) {
      PlatformDispatcher.instance.onError = _previousHandler;
    }
    _previousHandler = null;
    _isInstalled = false;
  }

  bool _handlePlatformError(Object error, StackTrace stack) {
    _manager.handleError(
      error,
      stackTrace: stack,
      source: ErrorSource.platformDispatcher,
    );

    if (_manager.config.chainPreviousHandler) {
      final previous = _previousHandler;
      if (previous != null && previous != _handlePlatformError) {
        return previous(error, stack);
      }
    }

    return true;
  }
}
