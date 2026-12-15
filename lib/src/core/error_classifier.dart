import 'dart:async';

import 'package:flutter/foundation.dart';

import '../handlers/isolate_monitor_types.dart';
import '../models/app_error_details.dart';
import '../models/app_error_type.dart';
import '../models/error_severity.dart';
import '../models/error_source.dart';
import 'platform_error_inspector.dart';

/// Classifies raw exceptions and framework errors into normalized [AppErrorDetails].
class ErrorClassifier {
  int _sequenceCounter = 0;

  /// Normalizes and classifies a raw error event into [AppErrorDetails].
  AppErrorDetails classify({
    required Object exception,
    StackTrace? stackTrace,
    ErrorSource source = ErrorSource.manual,
    AppErrorType? explicitType,
    ErrorSeverity? explicitSeverity,
    String? message,
    String? library,
    String? contextDescription,
    DateTime? timestamp,
  }) {
    final resolvedType =
        explicitType ??
        _inferType(
          exception: exception,
          source: source,
          library: library,
          contextDescription: contextDescription,
        );

    final resolvedSeverity =
        explicitSeverity ??
        _inferSeverity(
          type: resolvedType,
          source: source,
          exception: exception,
        );

    final resolvedMessage = message ?? _extractMessage(exception);

    return AppErrorDetails(
      id: _nextId(),
      type: resolvedType,
      exception: exception,
      stackTrace: stackTrace,
      timestamp: (timestamp ?? DateTime.now()).toUtc(),
      severity: resolvedSeverity,
      message: resolvedMessage,
      source: source,
      library: library,
      contextDescription: contextDescription,
    );
  }

  /// Normalizes a [FlutterErrorDetails] instance from Flutter framework callbacks.
  AppErrorDetails classifyFlutterError(
    FlutterErrorDetails details, {
    ErrorSource source = ErrorSource.framework,
  }) {
    final contextDescription = details.context?.toDescription();
    final message = _extractFlutterErrorMessage(details);

    return classify(
      exception: details.exception,
      stackTrace: details.stack,
      source: source,
      message: message,
      library: details.library,
      contextDescription: contextDescription,
    );
  }

  String _nextId() {
    _sequenceCounter += 1;
    final micros = DateTime.now().toUtc().microsecondsSinceEpoch;
    return 'err_${micros}_$_sequenceCounter';
  }

  AppErrorType _inferType({
    required Object exception,
    required ErrorSource source,
    String? library,
    String? contextDescription,
  }) {
    // 1. Structured runtime types that map unambiguously or with strict guards.
    if (exception is RemoteIsolateException || source == ErrorSource.isolate) {
      return AppErrorType.isolate;
    }

    if (exception is TimeoutException ||
        PlatformErrorInspector.isPlatformNetworkException(exception)) {
      return AppErrorType.network;
    }

    if (exception is TypeError && _isNullCheckTypeError(exception)) {
      return AppErrorType.nullCheck;
    }

    // 2. Source & framework library evidence.
    final normalizedLibrary = library?.toLowerCase() ?? '';
    final normalizedContext = contextDescription?.toLowerCase() ?? '';

    if (normalizedLibrary.contains('rendering') ||
        normalizedLibrary.contains('painting') ||
        _isRenderingDiagnostic(exception, normalizedContext)) {
      return AppErrorType.rendering;
    }

    if (source == ErrorSource.widgetBuilder ||
        normalizedLibrary.contains('widgets') ||
        normalizedContext.contains('building')) {
      return AppErrorType.widgetBuild;
    }

    if (source == ErrorSource.zone ||
        source == ErrorSource.platformDispatcher) {
      return AppErrorType.asynchronous;
    }

    if (source == ErrorSource.manual) {
      return AppErrorType.custom;
    }

    if (source == ErrorSource.framework) {
      return AppErrorType.widgetBuild;
    }

    return AppErrorType.unknown;
  }

  ErrorSeverity _inferSeverity({
    required AppErrorType type,
    required ErrorSource source,
    required Object exception,
  }) {
    switch (type) {
      case AppErrorType.isolate:
        return ErrorSeverity.critical;
      case AppErrorType.nullCheck:
      case AppErrorType.widgetBuild:
      case AppErrorType.rendering:
        return ErrorSeverity.high;
      case AppErrorType.asynchronous:
        return source == ErrorSource.platformDispatcher
            ? ErrorSeverity.critical
            : ErrorSeverity.high;
      case AppErrorType.authentication:
      case AppErrorType.server:
        return ErrorSeverity.high;
      case AppErrorType.network:
      case AppErrorType.custom:
        return ErrorSeverity.medium;
      case AppErrorType.unknown:
        return exception is Error ? ErrorSeverity.high : ErrorSeverity.medium;
    }
  }

  /// Best-effort check for Dart's null-check operator `TypeError`.
  ///
  /// Dart represents `!` failures using a private `_TypeError` whose string
  /// starts with `Null check operator used on a null value`. We require
  /// `exception is TypeError` first so arbitrary `Exception` messages cannot
  /// falsely trigger [AppErrorType.nullCheck].
  bool _isNullCheckTypeError(TypeError error) {
    try {
      final text = error.toString();
      return text.contains('Null check operator used on a null value');
    } catch (_) {
      return false;
    }
  }

  bool _isRenderingDiagnostic(Object exception, String normalizedContext) {
    if (normalizedContext.contains('during layout') ||
        normalizedContext.contains('during paint') ||
        normalizedContext.contains('during performlayout') ||
        normalizedContext.contains('rendering')) {
      return true;
    }
    if (exception is FlutterError) {
      final summary = exception.message.toLowerCase();
      return summary.contains('renderflex') ||
          summary.contains('renderbox') ||
          summary.contains('boxconstraints') ||
          summary.contains('was not laid out');
    }
    return false;
  }

  String _extractMessage(Object exception) {
    try {
      if (exception is FlutterError) {
        return exception.message;
      }
      return exception.toString();
    } catch (_) {
      return exception.runtimeType.toString();
    }
  }

  String _extractFlutterErrorMessage(FlutterErrorDetails details) {
    try {
      final exception = details.exception;
      if (exception is FlutterError) {
        return exception.message;
      }
      final raw = details.exceptionAsString();
      if (raw.isNotEmpty) {
        return raw;
      }
      return exception.toString();
    } catch (_) {
      return details.exception.runtimeType.toString();
    }
  }

  /// Resets the internal ID sequence counter.
  void resetCounter() {
    _sequenceCounter = 0;
  }
}
