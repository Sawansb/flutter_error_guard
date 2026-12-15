import 'package:flutter/widgets.dart';

import '../integrations/custom_error_adapter.dart';
import '../logging/error_logger.dart';
import '../logging/error_sanitizer.dart';
import '../models/app_error_details.dart';
import '../models/app_error_type.dart';
import '../recovery/error_guard_actions.dart';
import '../screens/error_screen_manager.dart'
    show ErrorPresentationMode, defaultFullScreenErrorTypes;
import 'error_deduplicator.dart';

/// Builder signature for full-screen or root error recovery UI.
typedef ErrorScreenBuilder =
    Widget Function(
      BuildContext context,
      AppErrorDetails error,
      StackTrace? stackTrace,
    );

/// Builder signature for local widget-level error fallback UI.
typedef WidgetErrorFallbackBuilder =
    Widget Function(FlutterErrorDetails details);

/// Callback signature invoked when an error is processed by `flutter_error_guard`.
typedef ErrorEventCallback = void Function(AppErrorDetails error);

/// Predicate deciding whether a captured [error] should trigger full-screen UI.
typedef FullScreenErrorPredicate = bool Function(AppErrorDetails error);

/// Configuration options for `FlutterErrorGuard`.
@immutable
class ErrorGuardConfig {
  /// Whether eligible application-level errors may present a full-screen error UI.
  final bool showErrorScreen;

  /// Controls whether automatic full-screen UI appears only for unhandled UI
  /// errors, never automatically (`unhandledUiOnly`), or for all eligible
  /// categories (`fullScreenOnAllEligible`).
  ///
  /// Defaults to [ErrorPresentationMode.unhandledUiOnly] so background
  /// asynchronous, network, or hardware errors do not interrupt users unless
  /// explicitly opted into.
  final ErrorPresentationMode presentationMode;

  /// Error categories eligible for full-screen presentation when
  /// [showErrorScreen] is `true`, [presentationMode] is
  /// [ErrorPresentationMode.fullScreenOnAllEligible], and
  /// [shouldShowFullScreen] is `null`.
  final Set<AppErrorType> fullScreenErrorTypes;

  /// Optional predicate overriding [fullScreenErrorTypes] to decide whether an
  /// error triggers full-screen presentation.
  final FullScreenErrorPredicate? shouldShowFullScreen;

  /// Developer-configured recovery actions (retry, go home, contact support).
  final ErrorGuardActions actions;

  /// Whether captured errors are recorded in the in-memory error logger.
  final bool enableLogging;

  /// Maximum number of error entries retained in memory by the logger.
  final int maxLogSize;

  /// Whether built-in credential/token redaction runs before logging and
  /// reporting.
  final bool enableDefaultSanitization;

  /// Optional custom sanitizer applied before logging and adapter reporting.
  final ErrorSanitizerCallback? sanitizer;

  /// Optional callback invoked when an entry is stored in the logger.
  final ErrorLogCallback? onLog;

  /// Optional modular reporting adapters (Crashlytics, Sentry, custom APIs).
  final List<ErrorReportingAdapter> reportingAdapters;

  /// Whether diagnostic summaries are emitted to the debug console.
  final bool enableDebugLogs;

  /// Whether stack traces and internal error details may be displayed in UI.
  ///
  /// Defaults to `false` so production builds do not expose internal details.
  final bool showStackTrace;

  /// Whether duplicate error events within the deduplication window are suppressed.
  final bool enableDeduplication;

  /// Time window used by [deduplicationStrategy] to suppress duplicate events.
  final Duration deduplicationWindow;

  /// Strategy used to detect duplicate error events when [enableDeduplication]
  /// is `true`.
  final DeduplicationStrategy deduplicationStrategy;

  /// Whether captured framework/platform errors are forwarded to any handler
  /// that was already registered prior to `FlutterErrorGuard.initialize`.
  final bool chainPreviousHandler;

  /// Optional custom full-screen error UI builder.
  final ErrorScreenBuilder? errorBuilder;

  /// Optional custom widget-level fallback builder used by `ErrorWidget.builder`.
  final WidgetErrorFallbackBuilder? widgetErrorBuilder;

  /// Optional callback invoked after an error passes normalization and classification.
  final ErrorEventCallback? onError;

  /// Creates an immutable [ErrorGuardConfig].
  const ErrorGuardConfig({
    this.showErrorScreen = true,
    this.presentationMode = ErrorPresentationMode.unhandledUiOnly,
    this.fullScreenErrorTypes = defaultFullScreenErrorTypes,
    this.shouldShowFullScreen,
    this.actions = const ErrorGuardActions(),
    this.enableLogging = true,
    this.maxLogSize = 100,
    this.enableDefaultSanitization = true,
    this.sanitizer,
    this.onLog,
    this.reportingAdapters = const [],
    this.enableDebugLogs = false,
    this.showStackTrace = false,
    this.enableDeduplication = true,
    this.deduplicationWindow = const Duration(seconds: 2),
    this.deduplicationStrategy = DeduplicationStrategy.fingerprintAndWindow,
    this.chainPreviousHandler = true,
    this.errorBuilder,
    this.widgetErrorBuilder,
    this.onError,
  });

  /// Returns a copy of this configuration with the specified fields updated.
  ErrorGuardConfig copyWith({
    bool? showErrorScreen,
    ErrorPresentationMode? presentationMode,
    Set<AppErrorType>? fullScreenErrorTypes,
    FullScreenErrorPredicate? shouldShowFullScreen,
    ErrorGuardActions? actions,
    bool? enableLogging,
    int? maxLogSize,
    bool? enableDefaultSanitization,
    ErrorSanitizerCallback? sanitizer,
    ErrorLogCallback? onLog,
    List<ErrorReportingAdapter>? reportingAdapters,
    bool? enableDebugLogs,
    bool? showStackTrace,
    bool? enableDeduplication,
    Duration? deduplicationWindow,
    DeduplicationStrategy? deduplicationStrategy,
    bool? chainPreviousHandler,
    ErrorScreenBuilder? errorBuilder,
    WidgetErrorFallbackBuilder? widgetErrorBuilder,
    ErrorEventCallback? onError,
  }) {
    return ErrorGuardConfig(
      showErrorScreen: showErrorScreen ?? this.showErrorScreen,
      presentationMode: presentationMode ?? this.presentationMode,
      fullScreenErrorTypes: fullScreenErrorTypes ?? this.fullScreenErrorTypes,
      shouldShowFullScreen: shouldShowFullScreen ?? this.shouldShowFullScreen,
      actions: actions ?? this.actions,
      enableLogging: enableLogging ?? this.enableLogging,
      maxLogSize: maxLogSize ?? this.maxLogSize,
      enableDefaultSanitization:
          enableDefaultSanitization ?? this.enableDefaultSanitization,
      sanitizer: sanitizer ?? this.sanitizer,
      onLog: onLog ?? this.onLog,
      reportingAdapters: reportingAdapters ?? this.reportingAdapters,
      enableDebugLogs: enableDebugLogs ?? this.enableDebugLogs,
      showStackTrace: showStackTrace ?? this.showStackTrace,
      enableDeduplication: enableDeduplication ?? this.enableDeduplication,
      deduplicationWindow: deduplicationWindow ?? this.deduplicationWindow,
      deduplicationStrategy:
          deduplicationStrategy ?? this.deduplicationStrategy,
      chainPreviousHandler: chainPreviousHandler ?? this.chainPreviousHandler,
      errorBuilder: errorBuilder ?? this.errorBuilder,
      widgetErrorBuilder: widgetErrorBuilder ?? this.widgetErrorBuilder,
      onError: onError ?? this.onError,
    );
  }
}
