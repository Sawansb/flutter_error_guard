/// Centralized error detection, classification, logging, and UI recovery
/// system for Flutter applications.
library;

export 'src/core/error_deduplicator.dart' show DeduplicationStrategy;
export 'src/core/error_guard.dart' show FlutterErrorGuard;
export 'src/core/error_guard_config.dart'
    show
        ErrorEventCallback,
        ErrorGuardConfig,
        ErrorScreenBuilder,
        FullScreenErrorPredicate,
        WidgetErrorFallbackBuilder;
export 'src/handlers/isolate_monitor_types.dart'
    show IsolateMonitorSubscription, MonitoredIsolate, RemoteIsolateException;
export 'src/handlers/zone_error_handler.dart' show ZoneErrorCallback;
export 'src/integrations/custom_error_adapter.dart'
    show
        CallbackErrorAdapter,
        CrashlyticsErrorAdapter,
        CrashlyticsRecordCallback,
        ErrorReportFilter,
        ErrorReportingAdapter,
        SentryCaptureCallback,
        SentryErrorAdapter;
export 'src/integrations/dio_error_adapter.dart' show DioErrorAdapter;
export 'src/integrations/http_error_adapter.dart' show HttpErrorAdapter;
export 'src/logging/error_logger.dart' show ErrorLogCallback, ErrorLogger;
export 'src/logging/error_sanitizer.dart'
    show ErrorSanitizer, ErrorSanitizerCallback;
export 'src/models/app_error_details.dart' show AppErrorDetails;
export 'src/models/app_error_type.dart' show AppErrorType;
export 'src/models/error_severity.dart' show ErrorSeverity;
export 'src/models/error_source.dart' show ErrorSource;
export 'src/recovery/error_guard_actions.dart'
    show ErrorActionCallback, ErrorGuardActions;
export 'src/recovery/error_recovery.dart'
    show ErrorRecovery, RecoveryAttemptStatus;
export 'src/screens/default_error_screen.dart' show DefaultErrorScreen;
export 'src/screens/default_widget_error_fallback.dart'
    show DefaultWidgetErrorFallback;
export 'src/screens/error_overlay.dart' show ErrorGuardScope, ErrorOverlay;
export 'src/screens/error_screen_manager.dart'
    show ErrorPresentationMode, defaultFullScreenErrorTypes;
