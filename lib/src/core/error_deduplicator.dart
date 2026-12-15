import '../models/app_error_details.dart';

/// Strategy used to identify and suppress duplicate error events.
enum DeduplicationStrategy {
  /// Suppresses an error if the exact same exception instance or an error
  /// with the same type, runtime type, summary, and top stack frame occurred
  /// within the configured deduplication window.
  fingerprintAndWindow,

  /// Suppresses an error only if the exact same exception instance (`identical`)
  /// is reported again within the configured deduplication window.
  identicalInstanceOnly,

  /// Disables deduplication so every error event is processed.
  none,
}

/// Suppresses rapid duplicate error events while preserving distinct errors.
class ErrorDeduplicator {
  /// Duration within which matching errors are considered duplicates.
  final Duration window;

  /// Active deduplication matching strategy.
  final DeduplicationStrategy strategy;

  /// Maximum number of recent instances/fingerprints retained in memory.
  final int maxTrackedEntries;
  final DateTime Function() _now;

  final List<_TrackedInstance> _recentInstances = [];
  final Map<String, DateTime> _recentFingerprints = {};
  int _suppressedCount = 0;

  /// Creates an [ErrorDeduplicator].
  ErrorDeduplicator({
    this.window = const Duration(seconds: 2),
    this.strategy = DeduplicationStrategy.fingerprintAndWindow,
    this.maxTrackedEntries = 100,
    DateTime Function()? clock,
  }) : _now = clock ?? (() => DateTime.now().toUtc());

  /// Total number of duplicate events suppressed since creation or [reset].
  int get suppressedCount => _suppressedCount;

  /// Returns `true` if [details] should be treated as a duplicate and suppressed.
  ///
  /// Non-duplicate events are recorded so subsequent matching events within
  /// [window] will be identified as duplicates.
  bool shouldSuppress(AppErrorDetails details) {
    if (strategy == DeduplicationStrategy.none || window <= Duration.zero) {
      return false;
    }

    final currentTime = _now();
    _pruneExpired(currentTime);

    // Check exact object identity first (covers cross-layer double reporting
    // of the exact same thrown object).
    for (final tracked in _recentInstances) {
      if (identical(tracked.exception, details.exception)) {
        _suppressedCount += 1;
        return true;
      }
    }

    if (strategy == DeduplicationStrategy.fingerprintAndWindow) {
      final fingerprint = _buildFingerprint(details);
      final previousTime = _recentFingerprints[fingerprint];
      if (previousTime != null &&
          currentTime.difference(previousTime) < window) {
        _suppressedCount += 1;
        return true;
      }

      _recordFingerprint(fingerprint, currentTime);
    }

    _recordInstance(details.exception, currentTime);
    return false;
  }

  /// Clears all tracked error records and resets [suppressedCount].
  void reset() {
    _recentInstances.clear();
    _recentFingerprints.clear();
    _suppressedCount = 0;
  }

  void _pruneExpired(DateTime currentTime) {
    _recentInstances.removeWhere(
      (entry) => currentTime.difference(entry.recordedAt) >= window,
    );
    _recentFingerprints.removeWhere(
      (_, recordedAt) => currentTime.difference(recordedAt) >= window,
    );
  }

  void _recordInstance(Object exception, DateTime recordedAt) {
    if (_recentInstances.length >= maxTrackedEntries) {
      _recentInstances.removeAt(0);
    }
    _recentInstances.add(_TrackedInstance(exception, recordedAt));
  }

  void _recordFingerprint(String fingerprint, DateTime recordedAt) {
    if (_recentFingerprints.length >= maxTrackedEntries &&
        !_recentFingerprints.containsKey(fingerprint)) {
      _recentFingerprints.remove(_recentFingerprints.keys.first);
    }
    _recentFingerprints[fingerprint] = recordedAt;
  }

  static String _buildFingerprint(AppErrorDetails details) {
    final topFrame = _extractTopFrame(details.stackTrace);
    return '${details.type.name}|'
        '${details.exception.runtimeType}|'
        '${details.summary}|'
        '$topFrame';
  }

  static String _extractTopFrame(StackTrace? stackTrace) {
    if (stackTrace == null) {
      return '';
    }
    try {
      final lines = stackTrace.toString().split('\n');
      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.isNotEmpty) {
          return trimmed;
        }
      }
    } catch (_) {
      return '';
    }
    return '';
  }
}

class _TrackedInstance {
  final Object exception;
  final DateTime recordedAt;

  const _TrackedInstance(this.exception, this.recordedAt);
}
