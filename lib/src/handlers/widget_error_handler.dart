import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../core/error_manager.dart';
import '../models/error_source.dart';
import '../screens/default_widget_error_fallback.dart';

/// Layer 2 error handler: replaces failed widget subtrees via [ErrorWidget.builder].
///
/// Note that [ErrorWidget.builder] only replaces the failed widget subtree and
/// does not replace the full application screen.
class WidgetErrorHandler {
  final ErrorManager _manager;

  ErrorWidgetBuilder? _previousBuilder;
  bool _isInstalled = false;
  int _fallbackDepth = 0;

  /// Creates a [WidgetErrorHandler] wired to [_manager].
  WidgetErrorHandler(this._manager);

  /// Whether this handler is currently registered on [ErrorWidget.builder].
  bool get isInstalled => _isInstalled;

  /// Installs this handler onto [ErrorWidget.builder] without duplicating.
  void install() {
    if (_isInstalled) {
      return;
    }

    final current = ErrorWidget.builder;
    if (current == _buildErrorWidget) {
      _isInstalled = true;
      return;
    }

    _previousBuilder = current;
    ErrorWidget.builder = _buildErrorWidget;
    _isInstalled = true;
  }

  /// Restores the previously installed [ErrorWidget.builder].
  void uninstall() {
    if (!_isInstalled) {
      return;
    }

    if (ErrorWidget.builder == _buildErrorWidget) {
      ErrorWidget.builder = _previousBuilder ?? _safeLeafErrorWidget();
    }
    _previousBuilder = null;
    _fallbackDepth = 0;
    _isInstalled = false;
  }

  Widget _buildErrorWidget(FlutterErrorDetails details) {
    // Recursion guard: if an error occurs while executing or building a
    // fallback widget, immediately return a minimal LeafRenderObjectWidget
    // with no child build phase so an infinite error loop cannot occur.
    if (_fallbackDepth > 0) {
      return _emergencyLeafErrorWidget(
        kDebugMode ? 'Recursive error inside widget error fallback' : '',
      );
    }

    _fallbackDepth += 1;
    try {
      final customBuilder = _manager.config.widgetErrorBuilder;
      if (customBuilder != null) {
        try {
          final customWidget = customBuilder(details);
          return _FallbackGuardWidget(
            onEnterBuild: () => _fallbackDepth += 1,
            onExitBuild: () {
              if (_fallbackDepth > 0) {
                _fallbackDepth -= 1;
              }
            },
            child: customWidget,
          );
        } catch (error, stackTrace) {
          _manager.handleError(
            error,
            stackTrace: stackTrace,
            source: ErrorSource.widgetBuilder,
            message: 'Exception inside widgetErrorBuilder',
          );
          return _buildSafeDefault(details);
        }
      }

      return _buildSafeDefault(details);
    } catch (_) {
      return _emergencyLeafErrorWidget('');
    } finally {
      if (_fallbackDepth > 0) {
        _fallbackDepth -= 1;
      }
    }
  }

  Widget _buildSafeDefault(FlutterErrorDetails details) {
    final showDetails = kDebugMode || _manager.config.showStackTrace;
    return _FallbackGuardWidget(
      onEnterBuild: () => _fallbackDepth += 1,
      onExitBuild: () {
        if (_fallbackDepth > 0) {
          _fallbackDepth -= 1;
        }
      },
      child: DefaultWidgetErrorFallback(
        details: details,
        showDetails: showDetails,
      ),
    );
  }

  static ErrorWidgetBuilder _safeLeafErrorWidget() {
    return (details) => ErrorWidget.withDetails(
      message: kDebugMode ? details.exceptionAsString() : '',
    );
  }

  static Widget _emergencyLeafErrorWidget(String message) {
    return ErrorWidget.withDetails(message: message);
  }
}

class _FallbackGuardWidget extends StatelessWidget {
  final Widget child;
  final VoidCallback onEnterBuild;
  final VoidCallback onExitBuild;

  const _FallbackGuardWidget({
    required this.child,
    required this.onEnterBuild,
    required this.onExitBuild,
  });

  @override
  StatelessElement createElement() => _FallbackGuardElement(this);

  @override
  Widget build(BuildContext context) => child;
}

class _FallbackGuardElement extends StatelessElement {
  _FallbackGuardElement(_FallbackGuardWidget super.widget);

  @override
  void performRebuild() {
    final guard = widget as _FallbackGuardWidget;
    guard.onEnterBuild();
    try {
      super.performRebuild();
    } finally {
      guard.onExitBuild();
    }
  }
}
