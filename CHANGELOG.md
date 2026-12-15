## 0.1.0

* Initial Phase 1–3 capabilities:
  * Package configuration and modular `src/` layout.
  * Core error models (`AppErrorType`, `ErrorSeverity`, `ErrorSource`, `AppErrorDetails`).
  * Centralized `ErrorManager` and `ErrorClassifier` with unique error ID generation and platform-aware network error detection.
  * Layer 1 `FrameworkErrorHandler` (`FlutterError.onError` capture with handler chaining and clean restoration).
  * Layer 2 `WidgetErrorHandler` (`ErrorWidget.builder` local fallback integration with recursion guard).
  * Layer 3 `AsyncErrorHandler` (`PlatformDispatcher.instance.onError` capture preserving previous handler return values).
  * Layer 4 `ZoneErrorHandler` (`FlutterErrorGuard.runZoned` explicit zone integration).
  * Layer 5 `IsolateErrorHandler` (`monitorIsolate` and `spawnMonitoredIsolate` with Web-safe conditional imports).
  * Configurable `ErrorDeduplicator` (`DeduplicationStrategy`, `deduplicationWindow`, bounded entry cache).
  * Full-screen presentation (`ErrorScreenManager`, `ErrorGuardScope`, `ErrorOverlay`, `DefaultErrorScreen`) with light/dark theme support, `errorBuilder` recursion protection, and `showErrorScreen`/`dismissErrorScreen`.
  * Explicit recovery system (`ErrorGuardActions`, `ErrorRecovery`) with retry attempt limits and cooldown loop protection.
  * Bounded in-memory `ErrorLogger` (`getLogs`, `clearLogs`), built-in `ErrorSanitizer` redaction, and custom sanitizer/log callbacks.
  * Zero-dependency modular reporting adapters (`ErrorReportingAdapter`, `CallbackErrorAdapter`, `CrashlyticsErrorAdapter`, `SentryErrorAdapter`, `DioErrorAdapter`, `HttpErrorAdapter`).
  * Public `FlutterErrorGuard` and `ErrorGuardConfig` API.
