import 'dart:collection';

import '../models/app_error_details.dart';
import 'error_sanitizer.dart';

/// Callback signature invoked whenever an error is recorded by [ErrorLogger].
typedef ErrorLogCallback = void Function(AppErrorDetails error);

/// Bounded in-memory error log store with optional sanitization and callback hook.
class ErrorLogger {
  /// Maximum number of [AppErrorDetails] entries retained in memory.
  final int maxLogSize;

  /// Whether logging is active. When `false`, [log] becomes a no-op.
  final bool enabled;

  /// Whether default credential redaction is applied before storing entries.
  final bool enableDefaultSanitization;

  /// Optional custom sanitizer applied after default redaction.
  final ErrorSanitizerCallback? sanitizer;

  /// Optional callback invoked when an entry is recorded.
  final ErrorLogCallback? onLog;

  final ListQueue<AppErrorDetails> _entries = ListQueue<AppErrorDetails>();

  /// Creates an [ErrorLogger].
  ErrorLogger({
    this.maxLogSize = 100,
    this.enabled = true,
    this.enableDefaultSanitization = true,
    this.sanitizer,
    this.onLog,
  });

  /// Number of entries currently stored in memory.
  int get length => _entries.length;

  /// Returns an unmodifiable chronological snapshot of recorded errors.
  List<AppErrorDetails> getLogs() =>
      List<AppErrorDetails>.unmodifiable(_entries);

  /// Records [details] if logging is enabled and [maxLogSize] is positive.
  ///
  /// Returns the stored (possibly sanitized) [AppErrorDetails], or `null` if
  /// logging is disabled.
  AppErrorDetails? log(AppErrorDetails details) {
    if (!enabled || maxLogSize <= 0) {
      return null;
    }

    final entry = ErrorSanitizer.apply(
      details,
      enableDefault: enableDefaultSanitization,
      customSanitizer: sanitizer,
    );

    while (_entries.length >= maxLogSize) {
      _entries.removeFirst();
    }
    _entries.addLast(entry);

    final callback = onLog;
    if (callback != null) {
      try {
        callback(entry);
      } catch (_) {
        // Never allow a custom log listener to break error handling.
      }
    }

    return entry;
  }

  /// Removes all recorded error entries from memory.
  void clear() {
    _entries.clear();
  }
}
