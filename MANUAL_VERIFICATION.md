# Manual Verification Checklist

Automated `flutter test` suites run in debug/VM test bindings and cannot fully verify AOT release-mode behavior, native platform boundaries, or physical-device rendering. Use this checklist with the `example/` application before cutting a release.

## 1. Debug vs. Release Build Verification

Run the example app in both modes on an Android emulator/device and/or iOS simulator/device:

```bash
cd example
flutter run --debug
flutter run --release
```

### Checklist Items

- [ ] **Local Widget Fallback (Release Mode)**:
  - Keep *"Full-Screen Mode for Widget Errors"* **OFF**.
  - Tap **2. Widget Build Exception**.
  - Verify `DefaultWidgetErrorFallback` renders `"Unable to display widget"` (not the raw Flutter grey `RenderErrorBox`) and remaining buttons stay interactive.
  - Verify internal exception stack traces are hidden in `--release` when `showStackTrace` is `false`.
- [ ] **Rendering / Layout Error**:
  - Tap **3. Rendering / Layout Error**.
  - Verify debug console / status card logs `rendering` category without crashing the app process.
- [ ] **Null Check Operator Error**:
  - Tap **1. Null Check Error**.
  - Verify full-screen recovery screen opens and status logs `nullCheck`.
- [ ] **Uncaught Async & Timer Exceptions (Release Mode)**:
  - Tap **4. Uncaught Async Exception** and **5. Timer Callback Exception** in `--release`.
  - Verify `ZoneErrorHandler` / `AsyncErrorHandler` captures both and presents the recovery screen without terminating the app.
- [ ] **Child Isolate Exception (AOT Release Mode)**:
  - Tap **6. Child Isolate Exception** in `--release`.
  - Verify `RemoteIsolateException` is forwarded with `isolate` category and recovery UI appears.
- [ ] **Fallback Screen Recursion Safety**:
  - Tap **9. Fallback Screen Recursion Test**.
  - Verify the broken custom fallback screen does not loop or freeze the UI and safely falls back to `DefaultErrorScreen`.
- [ ] **Production Stack Trace Privacy**:
  - Build a release binary with `showStackTrace: false` (default).
  - Trigger an error and confirm **Technical Details** and raw stack traces are **not** visible to end users.
- [ ] **Light & Dark System Theme**:
  - Toggle device appearance between Light and Dark mode and confirm `DefaultErrorScreen` adapts cleanly with legible contrast.
- [ ] **Web Platform Smoke Check (`flutter run -d chrome`)**:
  - Verify the example app compiles and launches on Flutter Web without `dart:isolate` / `dart:io` compile errors.
  - Verify tapping **6. Child Isolate Exception** degrades gracefully via `isIsolateMonitoringSupported == false`.

## 2. Known Non-Capturable Scenarios (Expected Boundaries)

Verify during evaluation that documentation accurately states these are outside Dart/Flutter recovery scope:

- Native Android (JNI/Kotlin/Java) or iOS (Swift/Obj-C) uncaught exceptions.
- C/C++ FFI segfaults or `abort()` calls.
- OS out-of-memory (OOM) process termination.
- Isolates spawned directly without `monitorIsolate` / `spawnMonitoredIsolate`.
