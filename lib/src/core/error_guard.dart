import 'dart:async';

import 'package:flutter/widgets.dart';

import '../handlers/async_error_handler.dart';
import '../handlers/framework_error_handler.dart';
import '../handlers/isolate_error_handler.dart';
import '../handlers/isolate_monitor_types.dart';
import '../handlers/widget_error_handler.dart';
import '../handlers/zone_error_handler.dart';
import '../models/app_error_details.dart';
import '../models/app_error_type.dart';
import '../models/error_severity.dart';
import '../models/error_source.dart';
import '../recovery/error_recovery.dart';
import '../screens/error_overlay.dart';
import '../screens/error_screen_manager.dart';
import 'error_guard_config.dart';
import 'error_manager.dart';

/// Public entry point for configuring and interacting with `flutter_error_guard`.
class FlutterErrorGuard {
  FlutterErrorGuard._();

  static ErrorScreenManager _screenManager = ErrorScreenManager();
  static ErrorManager _manager = _createManager();
  static ErrorRecovery _recoveryManager = _createRecovery(_manager);

  static FrameworkErrorHandler? _frameworkHandler;
  static WidgetErrorHandler? _widgetHandler;
  static AsyncErrorHandler? _asyncHandler;
  static ZoneErrorHandler? _zoneHandler;
  static IsolateErrorHandler? _isolateHandler;
  static bool _isInitialized = false;

  static ErrorManager _createManager() {
    return ErrorManager(
      screenManager: _screenManager,
      onBeforeScreenShow: (details) {
        _recoveryManager.resetForError(details.id);
      },
    );
  }

  static ErrorRecovery _createRecovery(ErrorManager manager) {
    return ErrorRecovery(
      manager: manager,
      onDismissRequested: dismissErrorScreen,
    );
  }

  /// Root screen state manager used by [ErrorGuardScope].
  static ErrorScreenManager get screenManager => _screenManager;

  /// Recovery controller used by [ErrorGuardScope] and [DefaultErrorScreen].
  static ErrorRecovery get recoveryManager => _recoveryManager;

  /// Whether [initialize] has been called and handlers are currently active.
  static bool get isInitialized => _isInitialized;

  /// Active configuration for the error guard system.
  static ErrorGuardConfig get config => _manager.config;

  /// Number of non-duplicate errors processed since initialization or [dispose].
  static int get handledErrorCount => _manager.handledCount;

  /// Number of duplicate errors suppressed since initialization or [dispose].
  static int get suppressedDuplicateCount => _manager.suppressedDuplicateCount;

  /// Most recently processed error, if any.
  static AppErrorDetails? get lastError => _manager.lastError;

  /// Number of error entries currently stored in the in-memory log buffer.
  static int get logCount => _manager.getLogs().length;

  /// Returns an unmodifiable chronological snapshot of recorded errors.
  ///
  /// Returns an empty list when `ErrorGuardConfig.enableLogging` is `false`.
  static List<AppErrorDetails> getLogs() => _manager.getLogs();

  /// Removes all recorded error entries from the in-memory log buffer.
  static void clearLogs() => _manager.clearLogs();

  /// Whether a full-screen error overlay is currently visible.
  static bool get isErrorScreenVisible => _screenManager.isVisible;

  /// Currently presented full-screen error, or `null` if hidden.
  static AppErrorDetails? get currentScreenError => _screenManager.currentError;

  /// Whether child isolate monitoring is supported on the current platform.
  static bool get isIsolateMonitoringSupported =>
      IsolateErrorHandler.isSupported;

  /// Initializes `flutter_error_guard` with the given [config].
  ///
  /// Installs:
  /// - Layer 1: [FrameworkErrorHandler] (`FlutterError.onError`)
  /// - Layer 2: [WidgetErrorHandler] (`ErrorWidget.builder`)
  /// - Layer 3: [AsyncErrorHandler] (`PlatformDispatcher.instance.onError`)
  ///
  /// When [child] is provided, `WidgetsFlutterBinding.ensureInitialized()` is
  /// invoked and [child] is wrapped in [ErrorGuardScope] and launched via
  /// `runApp` so eligible errors can present a full-screen recovery interface.
  /// When [child] is omitted, handlers are installed without calling `runApp`
  /// (use [wrap] or [ErrorGuardScope] around your root widget to enable
  /// full-screen presentation).
  ///
  /// Calling [initialize] again updates the active configuration without
  /// installing duplicate error handlers.
  static void initialize({
    ErrorGuardConfig config = const ErrorGuardConfig(),
    Widget? child,
  }) {
    if (child != null) {
      WidgetsFlutterBinding.ensureInitialized();
    }

    _manager.updateConfig(config);

    if (!_isInitialized) {
      _frameworkHandler = FrameworkErrorHandler(_manager)..install();
      _widgetHandler = WidgetErrorHandler(_manager)..install();
      _asyncHandler = AsyncErrorHandler(_manager)..install();
      _zoneHandler ??= ZoneErrorHandler(_manager);
      _isolateHandler ??= IsolateErrorHandler(_manager);
      _isInitialized = true;
    }

    if (child != null) {
      runApp(ErrorGuardScope(child: child));
    }
  }

  /// Wraps [child] in an [ErrorGuardScope] host widget for full-screen error
  /// presentation without calling `runApp`.
  static Widget wrap({required Widget child}) {
    return ErrorGuardScope(child: child);
  }

  /// Presents the full-screen error overlay for [error].
  ///
  /// Respects `ErrorGuardConfig.showErrorScreen` unless [force] is `true`.
  static void showErrorScreen(AppErrorDetails error, {bool force = false}) {
    if (!force && !_manager.config.showErrorScreen) {
      return;
    }
    _recoveryManager.resetForError(error.id);
    _screenManager.show(error);
  }

  /// Dismisses any currently displayed full-screen error overlay and resets
  /// active recovery attempt state.
  static void dismissErrorScreen() {
    _screenManager.dismiss();
    _recoveryManager.resetForError(null);
  }

  /// Runs [body] inside an explicit guarded [Zone] via `runZonedGuarded`.
  static R? runZoned<R>(
    R Function() body, {
    ErrorGuardConfig? config,
    ZoneSpecification? zoneSpecification,
    Map<Object?, Object?>? zoneValues,
    ZoneErrorCallback? onZoneError,
  }) {
    _zoneHandler ??= ZoneErrorHandler(_manager);

    return _zoneHandler!.runGuarded<R>(
      () {
        if (config != null) {
          initialize(config: config);
        }
        return body();
      },
      zoneSpecification: zoneSpecification,
      zoneValues: zoneValues,
      onZoneError: onZoneError,
    );
  }

  /// Attaches an error listener to an explicitly provided child [isolate].
  static IsolateMonitorSubscription monitorIsolate(
    Object isolate, {
    String? debugName,
    bool autoCloseOnExit = true,
  }) {
    _isolateHandler ??= IsolateErrorHandler(_manager);
    return _isolateHandler!.monitorIsolate(
      isolate,
      debugName: debugName,
      autoCloseOnExit: autoCloseOnExit,
    );
  }

  /// Spawns a child isolate paused, attaches error monitoring, and resumes it
  /// so early startup errors are captured reliably.
  static Future<MonitoredIsolate> spawnMonitoredIsolate<T>(
    void Function(T message) entryPoint,
    T message, {
    String? debugName,
    bool errorsAreFatal = true,
    bool autoCloseOnExit = true,
  }) {
    _isolateHandler ??= IsolateErrorHandler(_manager);
    return _isolateHandler!.spawnMonitored<T>(
      entryPoint,
      message,
      debugName: debugName,
      errorsAreFatal: errorsAreFatal,
      autoCloseOnExit: autoCloseOnExit,
    );
  }

  /// Manually reports an [error] into the centralized error pipeline.
  static AppErrorDetails? reportError(
    Object error, {
    StackTrace? stackTrace,
    AppErrorType? type,
    ErrorSeverity? severity,
    String? message,
    ErrorSource source = ErrorSource.manual,
  }) {
    return _manager.handleError(
      error,
      stackTrace: stackTrace,
      source: source,
      explicitType: type,
      explicitSeverity: severity,
      message: message,
    );
  }

  /// Uninstalls installed handlers, restores previous callbacks, cancels
  /// monitored isolate subscriptions, dismisses active error screens, and
  /// resets state.
  static void dispose() {
    _frameworkHandler?.uninstall();
    _widgetHandler?.uninstall();
    _asyncHandler?.uninstall();
    unawaited(_isolateHandler?.disposeAll() ?? Future<void>.value());

    _frameworkHandler = null;
    _widgetHandler = null;
    _asyncHandler = null;
    _zoneHandler = null;
    _isolateHandler = null;

    _screenManager.reset();
    _manager.reset();
    _screenManager = ErrorScreenManager();
    _manager = _createManager();
    _recoveryManager = _createRecovery(_manager);
    _isInitialized = false;
  }
}
