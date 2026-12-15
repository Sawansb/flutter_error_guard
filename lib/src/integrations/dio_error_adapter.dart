import '../core/error_guard.dart';
import '../models/app_error_details.dart';
import '../models/app_error_type.dart';
import '../models/error_source.dart';
import 'network_error_helper.dart';

/// Optional, zero-dependency adapter for normalizing and reporting `Dio`
/// network and HTTP errors through [FlutterErrorGuard].
///
/// Network failures are classified as [AppErrorType.network],
/// [AppErrorType.server], or [AppErrorType.authentication] and are treated as
/// application errors rather than automatic application crashes.
class DioErrorAdapter {
  DioErrorAdapter._();

  /// Captures a `DioException` (or duck-typed Dio error object) and reports it
  /// to [FlutterErrorGuard].
  ///
  /// Callers may pass explicit metadata ([statusCode], [dioErrorType],
  /// [requestUri], [method], [message], [stackTrace]) or let the adapter
  /// inspect standard `DioException` properties safely.
  static AppErrorDetails? capture(
    Object dioError, {
    StackTrace? stackTrace,
    int? statusCode,
    String? dioErrorType,
    Uri? requestUri,
    String? method,
    String? message,
  }) {
    final resolvedStatusCode = statusCode ?? _readStatusCode(dioError);
    final resolvedDioType = dioErrorType ?? _readDioType(dioError);
    final resolvedUri = requestUri ?? _readRequestUri(dioError);
    final resolvedMethod = method ?? _readMethod(dioError);
    final resolvedMessage = message ?? _readMessage(dioError);
    final resolvedStack = stackTrace ?? _readStackTrace(dioError);

    final classifiedType = resolvedStatusCode != null
        ? NetworkErrorHelper.classifyStatusCode(resolvedStatusCode)
        : AppErrorType.network;

    final formattedMessage = NetworkErrorHelper.formatMessage(
      statusCode: resolvedStatusCode,
      fallbackLabel: resolvedDioType,
      uri: resolvedUri,
      method: resolvedMethod,
      message: resolvedMessage,
      defaultMessage: 'Dio request failed',
    );

    return FlutterErrorGuard.reportError(
      dioError,
      stackTrace: resolvedStack,
      type: classifiedType,
      severity: NetworkErrorHelper.severityForType(classifiedType),
      message: formattedMessage,
      source: ErrorSource.integration,
    );
  }

  static int? _readStatusCode(dynamic err) {
    try {
      final code = err.response?.statusCode;
      return code is int ? code : null;
    } catch (_) {
      return null;
    }
  }

  static String? _readDioType(dynamic err) {
    try {
      final type = err.type;
      return type?.toString();
    } catch (_) {
      return null;
    }
  }

  static Uri? _readRequestUri(dynamic err) {
    try {
      final uri = err.requestOptions?.uri;
      return uri is Uri ? uri : null;
    } catch (_) {
      return null;
    }
  }

  static String? _readMethod(dynamic err) {
    try {
      final method = err.requestOptions?.method;
      return method is String ? method : null;
    } catch (_) {
      return null;
    }
  }

  static String? _readMessage(dynamic err) {
    try {
      final msg = err.message;
      return msg is String ? msg : null;
    } catch (_) {
      return null;
    }
  }

  static StackTrace? _readStackTrace(dynamic err) {
    try {
      final trace = err.stackTrace;
      return trace is StackTrace ? trace : null;
    } catch (_) {
      return null;
    }
  }
}
