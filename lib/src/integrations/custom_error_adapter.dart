import 'dart:async';

import '../models/app_error_details.dart';
import '../models/error_severity.dart';

/// Filter predicate deciding whether an adapter should report [error].
typedef ErrorReportFilter = bool Function(AppErrorDetails error);

/// Modular interface for forwarding captured errors to external or custom
/// telemetry services (such as Crashlytics, Sentry, or internal REST APIs)
/// without adding mandatory third-party dependencies to `flutter_error_guard`.
abstract class ErrorReportingAdapter {
  /// Creates an [ErrorReportingAdapter].
  const ErrorReportingAdapter();

  /// Human-readable identifier for this adapter.
  String get name;

  /// Returns whether [error] should be forwarded to this adapter.
  bool shouldReport(AppErrorDetails error) => true;

  /// Dispatches [error] to the underlying service.
  ///
  /// Invoked asynchronously by `ErrorManager` so slow reporting operations do
  /// not block UI rendering or error handling.
  FutureOr<void> report(AppErrorDetails error);
}

/// Generic callback-based [ErrorReportingAdapter] for custom logging or
/// telemetry backends.
class CallbackErrorAdapter extends ErrorReportingAdapter {
  @override
  final String name;

  final FutureOr<void> Function(AppErrorDetails error) _onReport;
  final ErrorReportFilter? _filter;

  /// Creates a [CallbackErrorAdapter].
  const CallbackErrorAdapter({
    required FutureOr<void> Function(AppErrorDetails error) onReport,
    this.name = 'custom',
    ErrorReportFilter? filter,
  }) : _onReport = onReport,
       _filter = filter;

  @override
  bool shouldReport(AppErrorDetails error) => _filter?.call(error) ?? true;

  @override
  FutureOr<void> report(AppErrorDetails error) => _onReport(error);
}

/// Callback matching `FirebaseCrashlytics.instance.recordError`-style APIs
/// without importing `firebase_crashlytics`.
typedef CrashlyticsRecordCallback =
    FutureOr<void> Function(
      Object exception,
      StackTrace? stackTrace, {
      String? reason,
      bool fatal,
    });

/// Zero-dependency bridge adapter for Firebase Crashlytics.
///
/// Example:
/// ```dart
/// CrashlyticsErrorAdapter(
///   onRecordError: (error, stack, {reason, fatal = false}) =>
///       FirebaseCrashlytics.instance.recordError(
///         error,
///         stack,
///         reason: reason,
///         fatal: fatal,
///       ),
/// )
/// ```
class CrashlyticsErrorAdapter extends ErrorReportingAdapter {
  final CrashlyticsRecordCallback _onRecordError;
  final ErrorReportFilter? _filter;

  @override
  final String name;

  /// Creates a [CrashlyticsErrorAdapter].
  const CrashlyticsErrorAdapter({
    required CrashlyticsRecordCallback onRecordError,
    this.name = 'crashlytics',
    ErrorReportFilter? filter,
  }) : _onRecordError = onRecordError,
       _filter = filter;

  @override
  bool shouldReport(AppErrorDetails error) => _filter?.call(error) ?? true;

  @override
  FutureOr<void> report(AppErrorDetails error) {
    return _onRecordError(
      error.exception,
      error.stackTrace,
      reason: error.summary,
      fatal: error.severity == ErrorSeverity.critical,
    );
  }
}

/// Callback matching `Sentry.captureException`-style APIs without importing
/// `sentry_flutter`.
typedef SentryCaptureCallback =
    FutureOr<void> Function(
      Object exception,
      StackTrace? stackTrace, {
      AppErrorDetails? details,
    });

/// Zero-dependency bridge adapter for Sentry.
///
/// Example:
/// ```dart
/// SentryErrorAdapter(
///   onCaptureException: (error, stack, {details}) =>
///       Sentry.captureException(error, stackTrace: stack),
/// )
/// ```
class SentryErrorAdapter extends ErrorReportingAdapter {
  final SentryCaptureCallback _onCaptureException;
  final ErrorReportFilter? _filter;

  @override
  final String name;

  /// Creates a [SentryErrorAdapter].
  const SentryErrorAdapter({
    required SentryCaptureCallback onCaptureException,
    this.name = 'sentry',
    ErrorReportFilter? filter,
  }) : _onCaptureException = onCaptureException,
       _filter = filter;

  @override
  bool shouldReport(AppErrorDetails error) => _filter?.call(error) ?? true;

  @override
  FutureOr<void> report(AppErrorDetails error) {
    return _onCaptureException(
      error.exception,
      error.stackTrace,
      details: error,
    );
  }
}
