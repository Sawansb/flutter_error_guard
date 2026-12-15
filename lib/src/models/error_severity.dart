/// Impact severity assigned to a captured [AppErrorDetails] event.
enum ErrorSeverity {
  /// Minor or non-blocking issue (for example a recoverable local warning).
  low,

  /// Moderate issue affecting part of a screen or operation.
  medium,

  /// Significant error impacting widget rendering or an active user flow.
  high,

  /// Severe uncaught application or isolate error requiring immediate recovery.
  critical,
}
