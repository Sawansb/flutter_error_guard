import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logging/error_logger.dart';
import '../logging/error_sanitizer.dart';
import '../models/app_error_details.dart';
import '../models/app_error_type.dart';
import '../models/error_severity.dart';
import '../models/error_source.dart';
import '../screens/error_screen_manager.dart';
import 'error_classifier.dart';
import 'error_deduplicator.dart';
import 'error_guard_config.dart';

/// Central orchestrator for normalizing, classifying, deduplicating, logging,
/// and dispatching errors.
class ErrorManager {
  ErrorGuardConfig _config;
  final ErrorClassifier _classifier;
  ErrorDeduplicator _deduplicator;
  ErrorLogger _logger;
  final ErrorScreenManager? _screenManager;
  final void Function(AppErrorDetails details)? _onBeforeScreenShow;

  bool _isHandlingError = false;
  int _handledCount = 0;
  AppErrorDetails? _lastError;

  /// Creates an [ErrorManager] with the provided configuration.
  ErrorManager({
    ErrorGuardConfig config = const ErrorGuardConfig(),
    ErrorClassifier? classifier,
    ErrorDeduplicator? deduplicator,
    ErrorLogger? logger,
    ErrorScreenManager? screenManager,
    void Function(AppErrorDetails details)? onBeforeScreenShow,
  }) : _config = config,
       _classifier = classifier ?? ErrorClassifier(),
       _deduplicator = deduplicator ?? _buildDeduplicator(config),
       _logger = logger ?? _buildLogger(config),
       _screenManager = screenManager,
       _onBeforeScreenShow = onBeforeScreenShow;

  /// Active configuration used by the manager.
  ErrorGuardConfig get config => _config;

  /// Updates the active configuration and refreshes deduplication and logging
  /// settings.
  void updateConfig(ErrorGuardConfig config) {
    final dedupChanged =
        _config.enableDeduplication != config.enableDeduplication ||
        _config.deduplicationWindow != config.deduplicationWindow ||
        _config.deduplicationStrategy != config.deduplicationStrategy;

    final loggerChanged =
        _config.enableLogging != config.enableLogging ||
        _config.maxLogSize != config.maxLogSize ||
        _config.enableDefaultSanitization != config.enableDefaultSanitization ||
        _config.sanitizer != config.sanitizer ||
        _config.onLog != config.onLog;

    _config = config;
    if (dedupChanged) {
      _deduplicator = _buildDeduplicator(config);
    }
    if (loggerChanged) {
      final previousLogs = _logger.getLogs();
      _logger = _buildLogger(config);
      if (config.enableLogging) {
        for (final entry in previousLogs) {
          _logger.log(entry);
        }
      }
    }
  }

  /// Number of non-duplicate error events processed by this manager instance.
  int get handledCount => _handledCount;

  /// Number of duplicate error events suppressed by deduplication.
  int get suppressedDuplicateCount => _deduplicator.suppressedCount;

  /// Most recently processed error, if any.
  AppErrorDetails? get lastError => _lastError;

  /// Returns an unmodifiable snapshot of stored in-memory error logs.
  List<AppErrorDetails> getLogs() => _logger.getLogs();

  /// Clears stored in-memory error logs.
  void clearLogs() => _logger.clear();

  /// Processes a raw error through normalization, classification, deduplication,
  /// logging, adapter reporting, and callbacks.
  ///
  /// Returns `null` if suppressed by re-entrancy protection or deduplication.
  AppErrorDetails? handleError(
    Object exception, {
    StackTrace? stackTrace,
    ErrorSource source = ErrorSource.manual,
    AppErrorType? explicitType,
    ErrorSeverity? explicitSeverity,
    String? message,
    String? library,
    String? contextDescription,
  }) {
    return _runGuarded(
      exception,
      () => _classifier.classify(
        exception: exception,
        stackTrace: stackTrace,
        source: source,
        explicitType: explicitType,
        explicitSeverity: explicitSeverity,
        message: message,
        library: library,
        contextDescription: contextDescription,
      ),
    );
  }

  /// Processes a [FlutterErrorDetails] payload from Flutter framework hooks.
  AppErrorDetails? handleFlutterError(
    FlutterErrorDetails flutterDetails, {
    ErrorSource source = ErrorSource.framework,
  }) {
    return _runGuarded(
      flutterDetails.exception,
      () => _classifier.classifyFlutterError(flutterDetails, source: source),
    );
  }

  AppErrorDetails? _runGuarded(
    Object rawException,
    AppErrorDetails Function() classify,
  ) {
    if (_screenManager?.isBuildingScreen == true) {
      _screenManager?.markCustomScreenFailed();
    }

    if (_isHandlingError) {
      if (_config.enableDebugLogs) {
        debugPrint(
          '[flutter_error_guard] Suppressed recursive error during handling: '
          '${rawException.runtimeType}',
        );
      }
      return null;
    }

    _isHandlingError = true;
    try {
      return _dispatch(classify());
    } finally {
      _isHandlingError = false;
    }
  }

  AppErrorDetails? _dispatch(AppErrorDetails details) {
    if (_config.enableDeduplication && _deduplicator.shouldSuppress(details)) {
      if (_config.enableDebugLogs) {
        debugPrint(
          '[flutter_error_guard] Suppressed duplicate ${details.type.name}: '
          '${details.summary}',
        );
      }
      return null;
    }

    _handledCount += 1;
    _lastError = details;

    final loggedEntry = _logger.log(details);
    final sanitizedForReporting = loggedEntry ?? _sanitizeForAdapters(details);

    if (_config.enableDebugLogs) {
      debugPrint(
        '[flutter_error_guard] [${details.id}] '
        '${details.type.name} (${details.severity.name}): '
        '${sanitizedForReporting.summary}',
      );
    }

    final callback = _config.onError;
    if (callback != null) {
      try {
        callback(details);
      } catch (callbackError) {
        if (_config.enableDebugLogs) {
          debugPrint(
            '[flutter_error_guard] Exception inside onError callback: '
            '${callbackError.runtimeType}',
          );
        }
      }
    }

    _dispatchAdaptersAsync(sanitizedForReporting);

    final screenManager = _screenManager;
    if (screenManager != null &&
        !screenManager.isBuildingScreen &&
        screenManager.shouldPresentFullScreen(details, _config)) {
      _onBeforeScreenShow?.call(details);
      screenManager.show(details);
    }

    return details;
  }

  AppErrorDetails _sanitizeForAdapters(AppErrorDetails details) {
    return ErrorSanitizer.apply(
      details,
      enableDefault: _config.enableDefaultSanitization,
      customSanitizer: _config.sanitizer,
    );
  }

  void _dispatchAdaptersAsync(AppErrorDetails sanitizedDetails) {
    final adapters = _config.reportingAdapters;
    if (adapters.isEmpty) {
      return;
    }

    for (final adapter in List.of(adapters)) {
      unawaited(
        Future<void>.microtask(() async {
          if (!adapter.shouldReport(sanitizedDetails)) {
            return;
          }
          await adapter.report(sanitizedDetails);
        }).catchError((Object adapterError) {
          if (_config.enableDebugLogs) {
            debugPrint(
              '[flutter_error_guard] Adapter "${adapter.name}" failed: '
              '${adapterError.runtimeType}',
            );
          }
        }),
      );
    }
  }

  /// Clears runtime statistics, stored logs, and resets internal classifier
  /// and deduplicator state.
  void reset() {
    _isHandlingError = false;
    _handledCount = 0;
    _lastError = null;
    _classifier.resetCounter();
    _deduplicator.reset();
    _logger.clear();
  }

  static ErrorDeduplicator _buildDeduplicator(ErrorGuardConfig config) {
    return ErrorDeduplicator(
      window: config.deduplicationWindow,
      strategy: config.enableDeduplication
          ? config.deduplicationStrategy
          : DeduplicationStrategy.none,
    );
  }

  static ErrorLogger _buildLogger(ErrorGuardConfig config) {
    return ErrorLogger(
      maxLogSize: config.maxLogSize,
      enabled: config.enableLogging,
      enableDefaultSanitization: config.enableDefaultSanitization,
      sanitizer: config.sanitizer,
      onLog: config.onLog,
    );
  }
}
