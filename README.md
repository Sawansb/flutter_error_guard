# flutter_error_guard

Centralized error detection, classification, deduplication, privacy-aware logging, and UI recovery for Flutter applications—with zero mandatory third-party dependencies.

## 1. Package Overview

`flutter_error_guard` provides a unified, layered error-handling pipeline for Flutter applications:

- Captures Flutter framework errors (`FlutterError.onError`).
- Replaces broken widget subtrees with safe local fallback UI (`ErrorWidget.builder`).
- Captures uncaught root-isolate asynchronous errors (`PlatformDispatcher.instance.onError`).
- Provides opt-in startup zone wrapping (`FlutterErrorGuard.runZoned`).
- Monitors explicitly registered child isolates (`monitorIsolate`, `spawnMonitoredIsolate`).
- Normalizes and classifies errors into structured `AppErrorDetails`.
- Suppresses rapid duplicate events via configurable deduplication.
- Presents a light/dark `DefaultErrorScreen` or a custom `errorBuilder` overlay with explicit recovery actions (`ErrorGuardActions`).
- Logs sanitized errors in memory (`getLogs`, `clearLogs`) and dispatches non-blocking telemetry through optional modular adapters (`DioErrorAdapter`, `HttpErrorAdapter`, `CrashlyticsErrorAdapter`, `SentryErrorAdapter`, `CallbackErrorAdapter`).

## 2. Problem Statement

Flutter applications can encounter unexpected runtime exceptions—such as widget build failures, layout/rendering assertions, null-check operator errors, uncaught `Future` or `Timer` exceptions, and child isolate failures—that leave end users staring at a grey `RenderErrorBox` or broken screen without explanation or recovery options.

Wiring every error hook separately across `FlutterError.onError`, `ErrorWidget.builder`, `PlatformDispatcher.instance.onError`, `runZonedGuarded`, and `Isolate.addErrorListener`, while avoiding duplicate reports, infinite fallback loops, and accidental production stack-trace leaks, requires significant boilerplate. `flutter_error_guard` consolidates those layers behind one clean, extensible API.

## 3. Installation

```bash
flutter pub add flutter_error_guard
```

Or add it to your `pubspec.yaml`:

```yaml
dependencies:
  flutter_error_guard: ^0.2.0
```

## 4. Quick Start

```dart
import 'package:flutter/material.dart';
import 'package:flutter_error_guard/flutter_error_guard.dart';

void main() {
  FlutterErrorGuard.initialize(
    config: ErrorGuardConfig(
      showErrorScreen: true,
      enableLogging: true,
      actions: ErrorGuardActions(
        onRetry: () {
          // Developer-defined state reset or data reload logic
        },
        onGoHome: () {
          // Developer-defined navigation logic
        },
      ),
      onError: (AppErrorDetails error) {
        debugPrint('Captured [${error.type.name}]: ${error.summary}');
      },
    ),
    child: const MyApp(),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(
        body: Center(child: Text('Protected App')),
      ),
    );
  }
}
```

## 5. Configuration

Configure behavior through `ErrorGuardConfig`:

```dart
final config = ErrorGuardConfig(
  showErrorScreen: true,
  presentationMode: ErrorPresentationMode.unhandledUiOnly,
  fullScreenErrorTypes: defaultFullScreenErrorTypes,
  shouldShowFullScreen: null,
  actions: ErrorGuardActions(
    onRetry: () {},
    onGoHome: () {},
    onContactSupport: (error) {},
    maxRetryAttempts: 3,
    retryCooldown: const Duration(milliseconds: 400),
  ),
  enableLogging: true,
  maxLogSize: 100,
  enableDefaultSanitization: true,
  sanitizer: null,
  onLog: null,
  reportingAdapters: const [],
  enableDebugLogs: false,
  showStackTrace: false,
  enableDeduplication: true,
  deduplicationWindow: const Duration(seconds: 2),
  deduplicationStrategy: DeduplicationStrategy.fingerprintAndWindow,
  chainPreviousHandler: true,
  errorBuilder: null,
  widgetErrorBuilder: null,
  onError: null,
);
```

Choose when automatic recovery UI renders using `presentationMode`:
- `ErrorPresentationMode.unhandledUiOnly` (default): Replaces broken widget subtrees via `ErrorWidget.builder` (fixing grey screens) while keeping background async, network, and hardware errors silent.
- `ErrorPresentationMode.fullScreenOnWidgetError`: Presents `DefaultErrorScreen` automatically on unhandled widget/rendering/null-check UI crashes while keeping background async errors silent.
- `ErrorPresentationMode.fullScreenOnAllEligible`: Presents `DefaultErrorScreen` for all categories in `fullScreenErrorTypes`.

## 6. Default Error Screen

When a full-screen error is presented and no custom `errorBuilder` is set, `ErrorOverlay` renders `DefaultErrorScreen`:

- Displays a calm, non-fatal light/dark card built on `package:flutter/widgets.dart` with `"Something went wrong"` and `"This part of the app hit a small hiccup. Your data is safe — you can try again or head back home."`
- Renders configured action buttons (`Try Again`, `Go to Home`, `Contact Support`, or `Dismiss`).
- Never renders command-line stack traces or raw internal exception dumps to end users (when `showStackTrace: true`, only a subtle `Reference: <error.id>` pill is shown).

## 7. Custom Error Screen

Provide `errorBuilder` on `ErrorGuardConfig` to render your own recovery UI:

```dart
ErrorGuardConfig(
  showErrorScreen: true,
  errorBuilder: (context, error, stackTrace) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Error ${error.id}: ${error.type.name}'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: FlutterErrorGuard.dismissErrorScreen,
              child: const Text('Dismiss'),
            ),
          ],
        ),
      ),
    );
  },
);
```

If `errorBuilder` throws synchronously or returns a widget that throws while building, `ErrorOverlay` breaks the loop and falls back to `DefaultErrorScreen` (and if needed, a bare dependency-free emergency screen).

## 8. Local Widget Fallback

`ErrorWidget.builder` replaces **only** the failed widget subtree so healthy sibling widgets remain usable:

```dart
ErrorGuardConfig(
  widgetErrorBuilder: (FlutterErrorDetails details) {
    return const Padding(
      padding: EdgeInsets.all(8),
      child: Text('This section could not be displayed.'),
    );
  },
);
```

If `widgetErrorBuilder` is omitted, `DefaultWidgetErrorFallback` renders a compact, self-contained placeholder that works without `MaterialApp`, `Theme`, `MediaQuery`, or `Directionality` ancestors and adapts safely to tight constraints. Recursive failures inside `widgetErrorBuilder` or its returned widget are intercepted and replaced with a bare `ErrorWidget` leaf node.

## 9. Full-Screen Error Handling

`FlutterErrorGuard.initialize(child: ...)` wraps your app in `ErrorGuardScope`. If you prefer calling `runApp` yourself (for example inside `MaterialApp.builder`), wrap with `FlutterErrorGuard.wrap`:

```dart
MaterialApp(
  builder: (context, child) {
    return FlutterErrorGuard.wrap(
      child: child ?? const SizedBox.shrink(),
    );
  },
  home: const HomePage(),
);
```

Control which error categories trigger full-screen presentation using `fullScreenErrorTypes` or `shouldShowFullScreen`:

```dart
ErrorGuardConfig(
  fullScreenErrorTypes: {
    ...defaultFullScreenErrorTypes,
    AppErrorType.widgetBuild,
  },
  // Or use a custom predicate:
  shouldShowFullScreen: (error) => error.severity == ErrorSeverity.critical,
);
```

You can also present or dismiss the overlay manually:

```dart
final details = FlutterErrorGuard.reportError(
  StateError('Session expired'),
  type: AppErrorType.authentication,
);
if (details != null) {
  FlutterErrorGuard.showErrorScreen(details);
}

// Later after recovery:
FlutterErrorGuard.dismissErrorScreen();
```

## 10. Supported Error Categories

Errors are normalized into `AppErrorDetails` with `AppErrorType`, `ErrorSeverity` (`low`, `medium`, `high`, `critical`), and `ErrorSource`:

| `AppErrorType` | Typical Origin |
| --- | --- |
| `widgetBuild` | Widget `build()` exceptions via `FlutterError.onError` / `ErrorWidget.builder` |
| `rendering` | Layout, painting, and render-object errors (`rendering library`) |
| `nullCheck` | Best-effort detection of Dart null-check operator `TypeError` failures |
| `asynchronous` | Uncaught errors via `PlatformDispatcher.instance.onError` or guarded `Zone` |
| `isolate` | Errors forwarded from monitored child isolates |
| `network` | `TimeoutException`, `SocketException`/`HttpException`, and client/4xx HTTP errors |
| `server` | HTTP 5xx responses reported via `DioErrorAdapter` / `HttpErrorAdapter` |
| `authentication` | HTTP 401/403 responses or explicitly tagged auth errors |
| `custom` | Developer-reported errors via `FlutterErrorGuard.reportError` |
| `unknown` | Unclassified errors |

## 11. Zone Integration

Start a guarded zone **before** binding initialization and `runApp()` so Flutter's zone check stays consistent:

```dart
void main() {
  FlutterErrorGuard.runZoned(
    () {
      FlutterErrorGuard.initialize(
        config: const ErrorGuardConfig(enableLogging: true),
        child: const MyApp(),
      );
    },
    onZoneError: (error, stackTrace) {
      // Optional zone-level hook
    },
  );
}
```

Do not wrap individual widgets or post-binding callbacks in `runZonedGuarded`, as Flutter validates that `WidgetsFlutterBinding.ensureInitialized()` and `runApp()` execute in the same zone.

## 12. Isolate Integration

Independently spawned Dart isolates do not inherit root-isolate error handlers. Explicitly monitor child isolates using `spawnMonitoredIsolate` or `monitorIsolate`:

```dart
void workerEntry(String payload) {
  throw StateError('Worker failed: $payload');
}

Future<void> runWorker() async {
  if (!FlutterErrorGuard.isIsolateMonitoringSupported) {
    return; // Unsupported on Flutter Web
  }

  final monitored = await FlutterErrorGuard.spawnMonitoredIsolate<String>(
    workerEntry,
    'task-42',
    debugName: 'worker_42',
  );

  // Later, if cancelling manually before isolate exit:
  await monitored.subscription.cancel();
}
```

## 13. Custom Error Reporting

Implement `ErrorReportingAdapter` or use the built-in zero-dependency adapters:

```dart
ErrorGuardConfig(
  reportingAdapters: [
    CallbackErrorAdapter(
      name: 'custom-backend',
      filter: (error) => error.severity != ErrorSeverity.low,
      onReport: (error) async {
        // Send sanitized error payload to your endpoint
      },
    ),
    CrashlyticsErrorAdapter(
      onRecordError: (error, stack, {reason, fatal = false}) {
        // Forward to FirebaseCrashlytics.instance.recordError(...)
      },
    ),
    SentryErrorAdapter(
      onCaptureException: (error, stack, {details}) {
        // Forward to Sentry.captureException(...)
      },
    ),
  ],
);
```

For Dio or `http` clients:

```dart
// Inside a Dio InterceptorsWrapper.onError:
DioErrorAdapter.capture(dioException);

// Or for standard HTTP responses/exceptions:
HttpErrorAdapter.captureStatusCode(
  503,
  uri: Uri.parse('https://api.example.com/items'),
  method: 'GET',
);
```

## 14. Recovery Callbacks

Recovery actions must be explicitly configured by your application. `flutter_error_guard` never automatically re-runs failed widget builds or arbitrary operations.

```dart
ErrorGuardActions(
  onResetState: (error) async {
    await appState.resetTransientErrorState();
  },
  onRetry: () async {
    await dataRepository.reload();
  },
  onGoHome: () {
    navigatorKey.currentState?.pushNamedAndRemoveUntil('/', (_) => false);
  },
  onContactSupport: (error) {
    // Open support form with error.id
  },
  maxRetryAttempts: 3,
  retryCooldown: const Duration(milliseconds: 400),
  dismissOnSuccess: true,
);
```

## 15. Logging

`ErrorLogger` stores sanitized error snapshots in a bounded FIFO buffer (`maxLogSize`, default `100`):

```dart
final List<AppErrorDetails> recentErrors = FlutterErrorGuard.getLogs();
FlutterErrorGuard.clearLogs();
```

By default, `ErrorSanitizer` redacts `Bearer` tokens, `password`/`secret`/`token`/`api_key` key-value pairs, and sensitive URI query parameters. Provide `sanitizer` on `ErrorGuardConfig` for domain-specific redaction, or set `enableLogging: false` to disable in-memory storage.

## 16. Limitations

`flutter_error_guard` **does not promise 100% error coverage**. Specifically:

1. **Native crashes**: C/C++/FFI aborts, Android JNI/Java/Kotlin crashes, iOS Swift/Objective-C crashes, and OS out-of-memory kills cannot be caught by Dart or Flutter handlers.
2. **Unmonitored isolates**: Isolates spawned via raw `Isolate.spawn` or `compute` without `monitorIsolate` / `spawnMonitoredIsolate` are not tracked automatically.
3. **Web platform**: `dart:isolate` is unavailable on Web (`isIsolateMonitoringSupported` returns `false`).
4. **Null-check classification**: Dart throws a private `_TypeError` rather than a dedicated public `NullCheckError` class; obfuscated or non-standard messages may classify as `unknown`, `widgetBuild`, or `asynchronous`.
5. **`ErrorWidget.builder` scope**: Local widget fallback only replaces the failed subtree; if a critical root widget above `MaterialApp` fails continuously, full-screen `ErrorGuardScope` recovery is required.
6. **Recovery guarantees**: Recovery callbacks can only restore application state that your own `onRetry`, `onResetState`, and `onGoHome` logic knows how to reset.

## 17. Troubleshooting

- **`Zone mismatch` warning at startup**: Ensure `FlutterErrorGuard.runZoned` wraps both `FlutterErrorGuard.initialize` (and `WidgetsFlutterBinding.ensureInitialized()`) and `runApp()`.
- **Widget tests fail with `ErrorWidget.builder was changed by the test`**: Call `FlutterErrorGuard.dispose()` inside a `try / finally` block within `testWidgets` (before `testWidgets` exits) so `FlutterError.onError` and `ErrorWidget.builder` are restored prior to `flutter_test` post-test assertions.
- **Full-screen error screen does not appear**: Verify `ErrorGuardScope` (via `initialize(child: ...)` or `FlutterErrorGuard.wrap(...)`) is present in your widget tree, `showErrorScreen` is `true`, and the error's `AppErrorType` is included in `fullScreenErrorTypes` (or matched by `shouldShowFullScreen`).

## 18. Example Application

See [example/lib/main.dart](https://github.com/Sawansb/flutter_error_guard/blob/main/example/lib/main.dart) for an interactive demonstration containing:

- A pinned live status panel displaying error category, error ID, message, handling status, screen presentation status, and stored log count.
- Switches between `DefaultErrorScreen` vs custom branded error screen, and local widget fallback vs full-screen widget-error mode.
- Buttons triggering all 9 scenarios: null check error, widget build exception, rendering/layout overflow, uncaught async exception, timer callback exception, child isolate exception, custom app error, simulated network error, and fallback-screen recursion testing.

Run the example app:

```bash
cd example
flutter run
```

## 19. Contributing

Contributions are welcome! Please ensure all changes pass formatting, static analysis, and automated tests before opening a pull request:

```bash
dart format .
flutter analyze
flutter test
cd example && flutter analyze && flutter test
```

## 20. License

Released under the [MIT License](https://github.com/Sawansb/flutter_error_guard/blob/main/LICENSE).
