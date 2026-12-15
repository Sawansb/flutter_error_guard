import '../core/error_guard.dart';
import '../models/app_error_details.dart';
import '../models/app_error_type.dart';
import '../models/error_severity.dart';
import '../models/error_source.dart';
import 'network_error_helper.dart';

/// Optional, zero-dependency adapter for `package:http`, `HttpClient`, or
/// custom REST client failures.
class HttpErrorAdapter {
  HttpErrorAdapter._();

  /// Reports an unsuccessful HTTP status code (such as 401, 403, 404, or 5xx).
  static AppErrorDetails? captureStatusCode(
    int statusCode, {
    Uri? uri,
    String? method,
    Object? error,
    StackTrace? stackTrace,
    String? message,
  }) {
    final type = NetworkErrorHelper.classifyStatusCode(statusCode);
    final formattedMessage = NetworkErrorHelper.formatMessage(
      statusCode: statusCode,
      uri: uri,
      method: method,
      message: message,
    );

    return FlutterErrorGuard.reportError(
      error ?? StateError('HTTP request failed with status $statusCode'),
      stackTrace: stackTrace,
      type: type,
      severity: NetworkErrorHelper.severityForType(type),
      message: formattedMessage,
      source: ErrorSource.integration,
    );
  }

  /// Reports a transport or client exception from an HTTP call.
  static AppErrorDetails? captureException(
    Object error, {
    StackTrace? stackTrace,
    Uri? uri,
    String? method,
    String? message,
  }) {
    final formattedMessage = NetworkErrorHelper.formatMessage(
      uri: uri,
      method: method,
      message: (message != null && message.isNotEmpty)
          ? message
          : error.toString(),
      defaultMessage: 'HTTP transport failed',
    );

    return FlutterErrorGuard.reportError(
      error,
      stackTrace: stackTrace,
      type: AppErrorType.network,
      severity: ErrorSeverity.medium,
      message: formattedMessage,
      source: ErrorSource.integration,
    );
  }
}
