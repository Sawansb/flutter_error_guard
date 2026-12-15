import '../models/app_error_details.dart';

/// Callback signature for transforming or redacting [AppErrorDetails] before
/// logging or forwarding to external reporting adapters.
typedef ErrorSanitizerCallback =
    AppErrorDetails Function(AppErrorDetails error);

/// Built-in sanitizer that redacts common sensitive patterns such as bearer
/// tokens, passwords, secrets, and API keys from error messages and URIs.
class ErrorSanitizer {
  ErrorSanitizer._();

  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );

  static final RegExp _keyValuePattern = RegExp(
    r'(password|passwd|pwd|secret|token|api[_-]?key|access[_-]?token|refresh[_-]?token|authorization)\s*[:=]\s*(?!Bearer\b|\[REDACTED\])([^\s,&;]+)',
    caseSensitive: false,
  );

  static const Set<String> _sensitiveQueryKeys = {
    'token',
    'access_token',
    'refresh_token',
    'api_key',
    'apikey',
    'key',
    'secret',
    'password',
    'auth',
    'authorization',
    'signature',
    'sig',
  };

  /// Redacts known credential patterns from [input].
  static String redactText(String input) {
    var result = input.replaceAll(_bearerPattern, 'Bearer [REDACTED]');
    result = result.replaceAllMapped(_keyValuePattern, (match) {
      final key = match.group(1) ?? 'secret';
      return '$key=[REDACTED]';
    });
    return result;
  }

  /// Returns a URI string with sensitive query parameter values redacted.
  static String redactUri(Uri uri) {
    if (!uri.hasQuery) {
      return uri.toString();
    }
    final sanitizedParams = <String, String>{};
    for (final entry in uri.queryParameters.entries) {
      if (_sensitiveQueryKeys.contains(entry.key.toLowerCase())) {
        sanitizedParams[entry.key] = '[REDACTED]';
      } else {
        sanitizedParams[entry.key] = entry.value;
      }
    }
    return uri.replace(queryParameters: sanitizedParams).toString();
  }

  /// Returns a sanitized copy of [details] with message credentials redacted
  /// and optional stack trace stripping.
  static AppErrorDetails sanitizeDetails(
    AppErrorDetails details, {
    bool stripStackTrace = false,
  }) {
    final originalMessage = details.message;
    final sanitizedMessage = originalMessage != null
        ? redactText(originalMessage)
        : null;

    if (sanitizedMessage == originalMessage && !stripStackTrace) {
      return details;
    }

    return AppErrorDetails(
      id: details.id,
      type: details.type,
      exception: details.exception,
      stackTrace: stripStackTrace ? null : details.stackTrace,
      timestamp: details.timestamp,
      severity: details.severity,
      message: sanitizedMessage,
      source: details.source,
      library: details.library,
      contextDescription: details.contextDescription,
    );
  }

  /// Applies optional default credential redaction followed by [customSanitizer].
  static AppErrorDetails apply(
    AppErrorDetails details, {
    bool enableDefault = true,
    ErrorSanitizerCallback? customSanitizer,
  }) {
    var result = enableDefault ? sanitizeDetails(details) : details;
    if (customSanitizer != null) {
      try {
        result = customSanitizer(result);
      } catch (_) {
        // Retain default-sanitized entry if custom sanitizer fails.
      }
    }
    return result;
  }
}
