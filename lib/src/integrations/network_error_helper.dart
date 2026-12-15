import '../logging/error_sanitizer.dart';
import '../models/app_error_type.dart';
import '../models/error_severity.dart';

/// Shared classification and message formatting helpers for HTTP/network
/// integration adapters.
class NetworkErrorHelper {
  NetworkErrorHelper._();

  /// Maps an HTTP [statusCode] to [AppErrorType.authentication],
  /// [AppErrorType.server], or [AppErrorType.network].
  static AppErrorType classifyStatusCode(int statusCode) {
    if (statusCode == 401 || statusCode == 403) {
      return AppErrorType.authentication;
    }
    if (statusCode >= 500) {
      return AppErrorType.server;
    }
    return AppErrorType.network;
  }

  /// Resolves severity for a network/HTTP [type].
  static ErrorSeverity severityForType(AppErrorType type) {
    return type == AppErrorType.network
        ? ErrorSeverity.medium
        : ErrorSeverity.high;
  }

  /// Formats a sanitized single-line diagnostic message from HTTP request metadata.
  static String formatMessage({
    int? statusCode,
    String? fallbackLabel,
    Uri? uri,
    String? method,
    String? message,
    String defaultMessage = 'HTTP request failed',
  }) {
    final parts = <String>[];
    if (method != null && method.isNotEmpty) {
      parts.add(method.toUpperCase());
    }
    if (uri != null) {
      parts.add(ErrorSanitizer.redactUri(uri));
    }
    if (statusCode != null) {
      parts.add('HTTP $statusCode');
    } else if (fallbackLabel != null && fallbackLabel.isNotEmpty) {
      parts.add(fallbackLabel);
    }
    if (message != null && message.isNotEmpty) {
      parts.add(ErrorSanitizer.redactText(message));
    }
    return parts.isEmpty ? defaultMessage : parts.join(' • ');
  }
}
