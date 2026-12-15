/// Categorization of runtime errors captured by `flutter_error_guard`.
enum AppErrorType {
  /// Error thrown while building a widget subtree.
  widgetBuild,

  /// Error thrown during layout, painting, or render-object operations.
  rendering,

  /// Error identified as a null-check operator failure.
  ///
  /// Note: Dart does not expose a dedicated public `NullCheckError` type, so
  /// classification uses a best-effort inspection of [TypeError] details and
  /// may fall back to another category when obfuscated or non-standard.
  nullCheck,

  /// Unhandled asynchronous error (for example from a `Future` or `Timer`).
  asynchronous,

  /// Uncaught error forwarded from a monitored child isolate.
  isolate,

  /// Network connectivity, DNS, socket, or timeout failure.
  network,

  /// HTTP server or backend response failure (such as 5xx responses).
  server,

  /// Authentication or authorization failure.
  authentication,

  /// Error explicitly reported as a custom application error.
  custom,

  /// Error that could not be matched to a more specific category.
  unknown,
}
