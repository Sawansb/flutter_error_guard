import 'package:flutter/foundation.dart';

import 'app_error_type.dart';
import 'error_severity.dart';
import 'error_source.dart';

/// Normalized representation of an error captured by `flutter_error_guard`.
@immutable
class AppErrorDetails {
  /// Unique identifier generated for this error occurrence.
  final String id;

  /// Classified category of the error.
  final AppErrorType type;

  /// Original thrown exception or error object.
  final Object exception;

  /// Stack trace associated with [exception], if available.
  final StackTrace? stackTrace;

  /// UTC timestamp recorded when the error was normalized.
  final DateTime timestamp;

  /// Severity assigned during classification.
  final ErrorSeverity severity;

  /// Optional human-readable or developer-supplied summary message.
  final String? message;

  /// Capture layer that originated this error event.
  final ErrorSource source;

  /// Optional Flutter library name (for example from `FlutterErrorDetails`).
  final String? library;

  /// Optional framework context description (for example `during build`).
  final String? contextDescription;

  /// Creates an immutable [AppErrorDetails] instance.
  const AppErrorDetails({
    required this.id,
    required this.type,
    required this.exception,
    required this.timestamp,
    required this.severity,
    this.stackTrace,
    this.message,
    this.source = ErrorSource.manual,
    this.library,
    this.contextDescription,
  });

  /// Returns a copy of this instance with the specified fields replaced.
  AppErrorDetails copyWith({
    String? id,
    AppErrorType? type,
    Object? exception,
    StackTrace? stackTrace,
    DateTime? timestamp,
    ErrorSeverity? severity,
    String? message,
    ErrorSource? source,
    String? library,
    String? contextDescription,
  }) {
    return AppErrorDetails(
      id: id ?? this.id,
      type: type ?? this.type,
      exception: exception ?? this.exception,
      stackTrace: stackTrace ?? this.stackTrace,
      timestamp: timestamp ?? this.timestamp,
      severity: severity ?? this.severity,
      message: message ?? this.message,
      source: source ?? this.source,
      library: library ?? this.library,
      contextDescription: contextDescription ?? this.contextDescription,
    );
  }

  /// Safe single-line summary suitable for diagnostics without leaking stack traces.
  String get summary {
    final raw = message ?? _safeExceptionString(exception);
    return raw.split('\n').first.trim();
  }

  static String _safeExceptionString(Object error) {
    try {
      return error.toString();
    } catch (_) {
      return error.runtimeType.toString();
    }
  }

  @override
  String toString() {
    return 'AppErrorDetails(id: $id, type: $type, severity: $severity, '
        'source: $source, message: ${message ?? _safeExceptionString(exception)})';
  }
}
