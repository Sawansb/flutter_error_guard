import 'package:flutter/foundation.dart';

import '../core/error_manager.dart';
import '../models/error_source.dart';

/// Layer 1 error handler: captures Flutter framework errors via [FlutterError.onError].
class FrameworkErrorHandler {
  final ErrorManager _manager;

  FlutterExceptionHandler? _previousHandler;
  bool _isInstalled = false;

  /// Creates a [FrameworkErrorHandler] wired to [_manager].
  FrameworkErrorHandler(this._manager);

  /// Whether this handler is currently registered on [FlutterError.onError].
  bool get isInstalled => _isInstalled;

  /// Installs this handler onto [FlutterError.onError] without duplicating.
  ///
  /// Any existing [FlutterError.onError] callback is preserved so errors can be
  /// chained when `ErrorGuardConfig.chainPreviousHandler` is `true` and
  /// restored cleanly on [uninstall].
  void install() {
    if (_isInstalled) {
      return;
    }

    final current = FlutterError.onError;
    if (current == _handleFlutterError) {
      _isInstalled = true;
      return;
    }

    _previousHandler = current;
    FlutterError.onError = _handleFlutterError;
    _isInstalled = true;
  }

  /// Restores the previously installed [FlutterError.onError] handler.
  void uninstall() {
    if (!_isInstalled) {
      return;
    }

    if (FlutterError.onError == _handleFlutterError) {
      FlutterError.onError = _previousHandler;
    }
    _previousHandler = null;
    _isInstalled = false;
  }

  void _handleFlutterError(FlutterErrorDetails details) {
    _manager.handleFlutterError(details, source: ErrorSource.framework);

    if (_manager.config.chainPreviousHandler) {
      final previous = _previousHandler;
      if (previous != null && previous != _handleFlutterError) {
        previous(details);
      }
    }
  }
}
