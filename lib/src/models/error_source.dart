/// Capture layer from which an error originated.
enum ErrorSource {
  /// Captured via `FlutterError.onError`.
  framework,

  /// Captured via `ErrorWidget.builder`.
  widgetBuilder,

  /// Captured via `PlatformDispatcher.instance.onError`.
  platformDispatcher,

  /// Captured via an explicit guarded [Zone].
  zone,

  /// Forwarded from a monitored child isolate.
  isolate,

  /// Explicitly reported via `FlutterErrorGuard.reportError`.
  manual,

  /// Reported via an optional third-party integration adapter.
  integration,
}
