import 'package:flutter/material.dart';
import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_error_guard/src/core/error_manager.dart';
import 'package:flutter_test/flutter_test.dart';

AppErrorDetails _sampleError({String id = 'err_1'}) {
  return AppErrorDetails(
    id: id,
    type: AppErrorType.asynchronous,
    exception: StateError('Boom'),
    timestamp: DateTime.utc(2026, 1, 1),
    severity: ErrorSeverity.high,
  );
}

void main() {
  group('ErrorRecovery', () {
    test(
      'returns notConfigured when no retry or reset callback is provided',
      () async {
        var dismissed = false;
        final recovery = ErrorRecovery(
          manager: ErrorManager(),
          onDismissRequested: () => dismissed = true,
        );

        final status = await recovery.retry(
          _sampleError(),
          const ErrorGuardActions(),
        );

        expect(status, RecoveryAttemptStatus.notConfigured);
        expect(dismissed, isFalse);
        expect(recovery.retryAttempts, 0);
      },
    );

    test(
      'executes onResetState then onRetry and dismisses when successful',
      () async {
        final order = <String>[];
        var dismissed = false;

        final recovery = ErrorRecovery(
          manager: ErrorManager(),
          onDismissRequested: () => dismissed = true,
        );

        final status = await recovery.retry(
          _sampleError(),
          ErrorGuardActions(
            onResetState: (error) {
              order.add('reset:${error.id}');
            },
            onRetry: () {
              order.add('retry');
            },
            dismissOnSuccess: true,
          ),
        );

        expect(status, RecoveryAttemptStatus.succeeded);
        expect(order, ['reset:err_1', 'retry']);
        expect(dismissed, isTrue);
      },
    );

    test('does not dismiss when dismissOnSuccess is false', () async {
      var dismissed = false;
      final recovery = ErrorRecovery(
        manager: ErrorManager(),
        onDismissRequested: () => dismissed = true,
      );

      final status = await recovery.retry(
        _sampleError(),
        ErrorGuardActions(onRetry: () {}, dismissOnSuccess: false),
      );

      expect(status, RecoveryAttemptStatus.succeeded);
      expect(dismissed, isFalse);
    });

    test(
      'enforces maxRetryAttempts and retryCooldown to prevent loops',
      () async {
        var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
        var attempts = 0;

        final recovery = ErrorRecovery(
          manager: ErrorManager(
            config: const ErrorGuardConfig(enableDeduplication: false),
          ),
          onDismissRequested: () {},
          clock: () => now,
        );

        final actions = ErrorGuardActions(
          maxRetryAttempts: 2,
          retryCooldown: const Duration(milliseconds: 500),
          onRetry: () {
            attempts += 1;
            throw StateError('Still failing');
          },
        );

        final error = _sampleError();

        // First attempt fails.
        expect(
          await recovery.retry(error, actions),
          RecoveryAttemptStatus.failed,
        );
        expect(attempts, 1);

        // Immediate second attempt is blocked by cooldown.
        expect(
          await recovery.retry(error, actions),
          RecoveryAttemptStatus.rateLimited,
        );
        expect(attempts, 1);

        // Advance past cooldown -> second attempt runs and fails.
        now = now.add(const Duration(seconds: 1));
        expect(
          await recovery.retry(error, actions),
          RecoveryAttemptStatus.failed,
        );
        expect(attempts, 2);
        expect(recovery.canRetry(actions), isFalse);

        // Third attempt is blocked by maxRetryAttempts.
        now = now.add(const Duration(seconds: 1));
        expect(
          await recovery.retry(error, actions),
          RecoveryAttemptStatus.rateLimited,
        );
        expect(attempts, 2);
      },
    );

    test(
      'goHome invokes onGoHome and dismisses safely even if callback throws',
      () {
        var dismissed = false;
        var homeCalls = 0;
        final manager = ErrorManager();

        final recovery = ErrorRecovery(
          manager: manager,
          onDismissRequested: () => dismissed = true,
        );

        recovery.goHome(
          null,
          ErrorGuardActions(
            onGoHome: () {
              homeCalls += 1;
              throw StateError('Navigation error');
            },
          ),
        );

        expect(homeCalls, 1);
        expect(dismissed, isTrue);
        expect(manager.handledCount, 1);
      },
    );

    testWidgets('goHome navigates using navigatorKey and homeRouteName', (
      tester,
    ) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      var dismissed = false;

      final recovery = ErrorRecovery(
        manager: ErrorManager(),
        onDismissRequested: () => dismissed = true,
      );

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          initialRoute: '/broken',
          routes: {
            '/': (_) => const Scaffold(body: Text('Home Screen')),
            '/broken': (_) => const Scaffold(body: Text('Broken Screen')),
          },
        ),
      );

      expect(find.text('Broken Screen'), findsOneWidget);

      recovery.goHome(
        null,
        ErrorGuardActions(navigatorKey: navigatorKey, homeRouteName: '/'),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home Screen'), findsOneWidget);
      expect(dismissed, isTrue);
    });

    test(
      'enforces maxRetryAttempts even when onRetry throws a null-check error',
      () async {
        var attempts = 0;
        FlutterErrorGuard.initialize(
          config: ErrorGuardConfig(
            showErrorScreen: true,
            presentationMode: ErrorPresentationMode.fullScreenOnAllEligible,
            enableDeduplication: false,
            chainPreviousHandler: false,
            actions: ErrorGuardActions(
              maxRetryAttempts: 2,
              retryCooldown: Duration.zero,
              onRetry: () {
                attempts += 1;
                String? missing;
                // Intentional null-check failure inside retry callback.
                // ignore: dead_code
                missing!.isEmpty;
              },
            ),
          ),
        );
        addTearDown(FlutterErrorGuard.dispose);

        final initial = FlutterErrorGuard.reportError(
          StateError('Initial failure'),
          type: AppErrorType.asynchronous,
        )!;

        final recovery = FlutterErrorGuard.recoveryManager;
        final actions = FlutterErrorGuard.config.actions;

        expect(
          await recovery.retry(initial, actions),
          RecoveryAttemptStatus.failed,
        );
        expect(
          await recovery.retry(initial, actions),
          RecoveryAttemptStatus.failed,
        );
        expect(
          await recovery.retry(initial, actions),
          RecoveryAttemptStatus.rateLimited,
        );
        expect(attempts, 2);
        expect(FlutterErrorGuard.currentScreenError?.id, initial.id);
      },
    );
  });
}
