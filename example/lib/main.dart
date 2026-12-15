import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_error_guard/flutter_error_guard.dart';

void _isolateCrashEntry(String message) {
  throw StateError(message);
}

void main() {
  FlutterErrorGuard.runZoned(() {
    final controller = ErrorDemoController();
    FlutterErrorGuard.initialize(
      config: controller.buildConfig(),
      child: ErrorGuardExampleApp(controller: controller),
    );
  });
}

/// Manages demo toggles and live diagnostic status for the example app.
class ErrorDemoController extends ChangeNotifier {
  final bool chainPreviousHandler;

  ErrorDemoController({this.chainPreviousHandler = true});

  bool useCustomErrorScreen = false;
  bool preferFullScreenForWidgetErrors = false;
  bool showBrokenWidget = false;
  bool showOverflowLayout = false;
  bool simulateBrokenFallbackScreen = false;
  bool lastErrorTriggeredScreen = false;
  String handlingStatus = 'Ready — no errors triggered yet';
  AppErrorDetails? lastCapturedError;

  ErrorGuardConfig buildConfig() {
    final fullScreenTypes = <AppErrorType>{
      ...defaultFullScreenErrorTypes,
      if (preferFullScreenForWidgetErrors) ...{
        AppErrorType.widgetBuild,
        AppErrorType.rendering,
      },
    };

    return ErrorGuardConfig(
      showErrorScreen: true,
      presentationMode: ErrorPresentationMode.fullScreenOnAllEligible,
      enableLogging: true,
      enableDebugLogs: true,
      showStackTrace: true,
      enableDeduplication: false,
      chainPreviousHandler: chainPreviousHandler,
      fullScreenErrorTypes: fullScreenTypes,
      actions: ErrorGuardActions(
        onRetry: _resetBrokenDemos,
        onGoHome: _resetBrokenDemos,
        onContactSupport: (error) {
          handlingStatus = 'Support invoked for ${error.id}';
          notifyListeners();
        },
      ),
      errorBuilder: (useCustomErrorScreen || simulateBrokenFallbackScreen)
          ? (context, error, stackTrace) {
              if (simulateBrokenFallbackScreen) {
                simulateBrokenFallbackScreen = false;
                return const _BrokenFallbackScreen();
              }
              return _CustomBrandedErrorScreen(
                error: error,
                onRetry: () {
                  _resetBrokenDemos();
                  FlutterErrorGuard.dismissErrorScreen();
                },
                onDismiss: FlutterErrorGuard.dismissErrorScreen,
              );
            }
          : null,
      onError: _onErrorCaptured,
    );
  }

  void applyConfig() {
    FlutterErrorGuard.initialize(config: buildConfig());
    notifyListeners();
  }

  void _onErrorCaptured(AppErrorDetails error) {
    lastCapturedError = error;
    final currentConfig = buildConfig();
    final willShowScreen =
        currentConfig.showErrorScreen &&
        currentConfig.fullScreenErrorTypes.contains(error.type);
    lastErrorTriggeredScreen = willShowScreen;
    handlingStatus = willShowScreen
        ? 'Captured & presenting full-screen UI'
        : 'Captured & handled (${error.type.name})';
    _notifySafely();
  }

  void _notifySafely() {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      notifyListeners();
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      notifyListeners();
    });
  }

  void _resetBrokenDemos() {
    showBrokenWidget = false;
    showOverflowLayout = false;
    simulateBrokenFallbackScreen = false;
    handlingStatus = 'Recovered via explicit developer action';
    applyConfig();
  }

  void resetAll() {
    FlutterErrorGuard.dismissErrorScreen();
    FlutterErrorGuard.clearLogs();
    showBrokenWidget = false;
    showOverflowLayout = false;
    simulateBrokenFallbackScreen = false;
    lastCapturedError = null;
    lastErrorTriggeredScreen = false;
    handlingStatus = 'State & logs cleared';
    applyConfig();
  }
}

class ErrorGuardExampleApp extends StatelessWidget {
  final ErrorDemoController controller;

  const ErrorGuardExampleApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Error Guard Demo',
      themeMode: ThemeMode.system,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.indigo,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: DemoHomePage(controller: controller),
    );
  }
}

class DemoHomePage extends StatelessWidget {
  final ErrorDemoController controller;

  const DemoHomePage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final error = controller.lastCapturedError;
        final logs = FlutterErrorGuard.getLogs();

        return Scaffold(
          appBar: AppBar(
            title: const Text('Flutter Error Guard Demo'),
            actions: [
              IconButton(
                tooltip: 'Reset demos & clear logs',
                onPressed: controller.resetAll,
                icon: const Icon(Icons.cleaning_services_outlined),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: _StatusCard(
                  error: error,
                  status: controller.handlingStatus,
                  screenShown: controller.lastErrorTriggeredScreen,
                  logCount: logs.length,
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ModeControlsCard(controller: controller),
                      const SizedBox(height: 16),
                      if (controller.showBrokenWidget) ...[
                        const _BrokenBuildWidget(),
                        const SizedBox(height: 12),
                      ],
                      if (controller.showOverflowLayout) ...[
                        const _BrokenLayoutWidget(),
                        const SizedBox(height: 12),
                      ],
                      Text(
                        'Trigger Error Scenarios',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton(
                            onPressed: _triggerNullCheckError,
                            child: const Text('1. Null Check Error'),
                          ),
                          ElevatedButton(
                            onPressed: () {
                              controller.showBrokenWidget = true;
                              controller.applyConfig();
                            },
                            child: const Text('2. Widget Build Exception'),
                          ),
                          ElevatedButton(
                            onPressed: () {
                              controller.showOverflowLayout = true;
                              controller.applyConfig();
                            },
                            child: const Text('3. Rendering / Layout Error'),
                          ),
                          ElevatedButton(
                            onPressed: _triggerUncaughtAsyncError,
                            child: const Text('4. Uncaught Async Exception'),
                          ),
                          ElevatedButton(
                            onPressed: _triggerTimerException,
                            child: const Text('5. Timer Callback Exception'),
                          ),
                          ElevatedButton(
                            onPressed: () => _triggerIsolateException(context),
                            child: const Text('6. Child Isolate Exception'),
                          ),
                          ElevatedButton(
                            onPressed: _triggerCustomError,
                            child: const Text('7. Custom App Error'),
                          ),
                          ElevatedButton(
                            onPressed: _triggerNetworkError,
                            child: const Text('8. Simulated Network Error'),
                          ),
                          ElevatedButton(
                            onPressed: _triggerFallbackRecursionTest,
                            child: const Text(
                              '9. Fallback Screen Recursion Test',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _triggerNullCheckError() {
    try {
      String? missingValue;
      // Intentional null-check failure for demonstration.
      // ignore: dead_code
      missingValue!.isEmpty;
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'widgets library',
          context: ErrorDescription('during null-check demo'),
        ),
      );
    }
  }

  void _triggerUncaughtAsyncError() {
    unawaited(
      Future<void>.error(
        StateError('Simulated uncaught asynchronous Future error'),
      ),
    );
  }

  void _triggerTimerException() {
    Timer(Duration.zero, () {
      throw RangeError('Simulated Timer callback exception');
    });
  }

  Future<void> _triggerIsolateException(BuildContext context) async {
    if (!FlutterErrorGuard.isIsolateMonitoringSupported) {
      FlutterErrorGuard.reportError(
        UnsupportedError('Isolates are unavailable on Web'),
        type: AppErrorType.isolate,
        message: 'Isolate monitoring is unsupported on this platform',
      );
      return;
    }

    await FlutterErrorGuard.spawnMonitoredIsolate<String>(
      _isolateCrashEntry,
      'Simulated child isolate exception',
      debugName: 'demo_worker_isolate',
    );
  }

  void _triggerCustomError() {
    FlutterErrorGuard.reportError(
      StateError('Custom business-rule validation failure'),
      type: AppErrorType.custom,
      severity: ErrorSeverity.medium,
      message: 'User profile could not be saved locally',
    );
  }

  void _triggerNetworkError() {
    HttpErrorAdapter.captureStatusCode(
      504,
      uri: Uri.parse('https://api.example.com/orders?token=demo_secret_token'),
      method: 'GET',
      message: 'Gateway timeout while fetching orders',
    );
  }

  void _triggerFallbackRecursionTest() {
    controller.simulateBrokenFallbackScreen = true;
    controller.applyConfig();
    FlutterErrorGuard.reportError(
      StateError('Primary error triggering broken fallback screen'),
      type: AppErrorType.asynchronous,
      severity: ErrorSeverity.critical,
    );
  }
}

class _StatusCard extends StatelessWidget {
  final AppErrorDetails? error;
  final String status;
  final bool screenShown;
  final int logCount;

  const _StatusCard({
    required this.error,
    required this.status,
    required this.screenShown,
    required this.logCount,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Last Captured Error Status',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text('Category: ${error?.type.name ?? 'none'}'),
            Text('Error ID: ${error?.id ?? '—'}'),
            Text('Message: ${error?.summary ?? '—'}'),
            Text('Handling Status: $status'),
            Text('Error Screen Displayed: ${screenShown ? 'Yes' : 'No'}'),
            Text('Stored Logs: $logCount'),
          ],
        ),
      ),
    );
  }
}

class _ModeControlsCard extends StatelessWidget {
  final ErrorDemoController controller;

  const _ModeControlsCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          SwitchListTile(
            title: const Text('Use Custom Error Screen'),
            subtitle: const Text(
              'Toggle between DefaultErrorScreen and custom UI',
            ),
            value: controller.useCustomErrorScreen,
            onChanged: (value) {
              controller.useCustomErrorScreen = value;
              controller.applyConfig();
            },
          ),
          const Divider(height: 1),
          SwitchListTile(
            title: const Text('Full-Screen Mode for Widget Errors'),
            subtitle: const Text(
              'Off = Local widget fallback • On = Full-screen error screen',
            ),
            value: controller.preferFullScreenForWidgetErrors,
            onChanged: (value) {
              controller.preferFullScreenForWidgetErrors = value;
              controller.applyConfig();
            },
          ),
        ],
      ),
    );
  }
}

class _BrokenBuildWidget extends StatelessWidget {
  const _BrokenBuildWidget();

  @override
  Widget build(BuildContext context) {
    throw StateError('Simulated widget build exception');
  }
}

class _BrokenLayoutWidget extends StatelessWidget {
  const _BrokenLayoutWidget();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 100,
        child: Row(
          children: const [
            SizedBox(
              width: 240,
              child: Text('Intentional RenderFlex overflow demonstration'),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrokenFallbackScreen extends StatelessWidget {
  const _BrokenFallbackScreen();

  @override
  Widget build(BuildContext context) {
    throw StateError('Simulated exception inside custom fallback screen');
  }
}

class _CustomBrandedErrorScreen extends StatelessWidget {
  final AppErrorDetails error;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  const _CustomBrandedErrorScreen({
    required this.error,
    required this.onRetry,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101828),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.shield_outlined,
                  color: Colors.amber,
                  size: 56,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Custom Branded Recovery Screen',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${error.type.name} • ${error.id}',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('Recover & Continue'),
                ),
                TextButton(onPressed: onDismiss, child: const Text('Dismiss')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
