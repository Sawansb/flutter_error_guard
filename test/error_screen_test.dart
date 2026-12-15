import 'package:flutter/material.dart';
import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_test/flutter_test.dart';

class _ThrowingCustomScreen extends StatelessWidget {
  const _ThrowingCustomScreen();

  @override
  Widget build(BuildContext context) {
    throw StateError('Exception inside custom error screen build');
  }
}

Future<void> _withErrorGuard(
  ErrorGuardConfig config,
  Future<void> Function() body, {
  bool suppressFrameworkFailures = false,
}) async {
  final originalOnError = FlutterError.onError;
  if (suppressFrameworkFailures) {
    FlutterError.onError = (_) {};
  }
  FlutterErrorGuard.initialize(config: config);
  try {
    await body();
  } finally {
    FlutterErrorGuard.dispose();
    if (suppressFrameworkFailures) {
      FlutterError.onError = originalOnError;
    }
  }
}

void main() {
  group('ErrorScreenManager, ErrorOverlay & DefaultErrorScreen', () {
    testWidgets(
      'displays DefaultErrorScreen full-screen for eligible errors and supports Try Again & Go to Home',
      (tester) async {
        var retried = false;
        var wentHome = false;

        await _withErrorGuard(
          ErrorGuardConfig(
            showErrorScreen: true,
            chainPreviousHandler: false,
            actions: ErrorGuardActions(
              onRetry: () {
                retried = true;
              },
              onGoHome: () {
                wentHome = true;
              },
            ),
          ),
          () async {
            await tester.pumpWidget(
              FlutterErrorGuard.wrap(
                child: const MaterialApp(
                  home: Scaffold(body: Text('Healthy Home')),
                ),
              ),
            );

            expect(find.text('Healthy Home'), findsOneWidget);
            expect(find.byType(DefaultErrorScreen), findsNothing);

            FlutterErrorGuard.reportError(
              StateError('Fatal async error'),
              type: AppErrorType.asynchronous,
            );
            await tester.pump();

            expect(FlutterErrorGuard.isErrorScreenVisible, isTrue);
            expect(find.byType(DefaultErrorScreen), findsOneWidget);
            expect(find.text('Something went wrong'), findsOneWidget);
            expect(find.text('Try Again'), findsOneWidget);
            expect(find.text('Go to Home'), findsOneWidget);

            await tester.tap(find.text('Try Again'));
            await tester.pump();

            expect(retried, isTrue);
            expect(FlutterErrorGuard.isErrorScreenVisible, isFalse);
            expect(find.byType(DefaultErrorScreen), findsNothing);
            expect(find.text('Healthy Home'), findsOneWidget);

            FlutterErrorGuard.reportError(
              StateError('Second async error'),
              type: AppErrorType.server,
            );
            await tester.pump();
            expect(find.byType(DefaultErrorScreen), findsOneWidget);

            await tester.tap(find.text('Go to Home'));
            await tester.pump();

            expect(wentHome, isTrue);
            expect(FlutterErrorGuard.isErrorScreenVisible, isFalse);
          },
        );
      },
    );

    testWidgets('respects showErrorScreen = false', (tester) async {
      await _withErrorGuard(
        const ErrorGuardConfig(
          showErrorScreen: false,
          chainPreviousHandler: false,
        ),
        () async {
          await tester.pumpWidget(
            FlutterErrorGuard.wrap(
              child: const MaterialApp(
                home: Scaffold(body: Text('App Content')),
              ),
            ),
          );

          FlutterErrorGuard.reportError(
            StateError('Unhandled server error'),
            type: AppErrorType.server,
          );
          await tester.pump();

          expect(FlutterErrorGuard.isErrorScreenVisible, isFalse);
          expect(find.byType(DefaultErrorScreen), findsNothing);
          expect(find.text('App Content'), findsOneWidget);
        },
      );
    });

    testWidgets(
      'respects fullScreenErrorTypes so network error does not crash screen by default',
      (tester) async {
        await _withErrorGuard(
          const ErrorGuardConfig(
            showErrorScreen: true,
            chainPreviousHandler: false,
          ),
          () async {
            await tester.pumpWidget(
              FlutterErrorGuard.wrap(
                child: const MaterialApp(
                  home: Scaffold(body: Text('Feed Page')),
                ),
              ),
            );

            FlutterErrorGuard.reportError(
              Exception('Socket timeout'),
              type: AppErrorType.network,
            );
            await tester.pump();

            expect(FlutterErrorGuard.isErrorScreenVisible, isFalse);
            expect(find.byType(DefaultErrorScreen), findsNothing);
          },
        );
      },
    );

    testWidgets('renders custom errorBuilder when configured', (tester) async {
      await _withErrorGuard(
        ErrorGuardConfig(
          showErrorScreen: true,
          chainPreviousHandler: false,
          errorBuilder: (context, error, stackTrace) {
            return Material(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Custom Screen: ${error.type.name}'),
                    TextButton(
                      onPressed: FlutterErrorGuard.dismissErrorScreen,
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        () async {
          await tester.pumpWidget(
            FlutterErrorGuard.wrap(
              child: const MaterialApp(home: Scaffold(body: Text('Home'))),
            ),
          );

          FlutterErrorGuard.reportError(
            StateError('Auth expired'),
            type: AppErrorType.authentication,
          );
          await tester.pump();

          expect(find.text('Custom Screen: authentication'), findsOneWidget);

          await tester.tap(find.text('Close'));
          await tester.pump();
          expect(FlutterErrorGuard.isErrorScreenVisible, isFalse);
        },
      );
    });

    testWidgets(
      'falls back to DefaultErrorScreen when custom errorBuilder throws synchronously',
      (tester) async {
        await _withErrorGuard(
          ErrorGuardConfig(
            showErrorScreen: true,
            chainPreviousHandler: false,
            errorBuilder: (context, error, stackTrace) {
              throw StateError('Synchronous custom screen throw');
            },
          ),
          () async {
            await tester.pumpWidget(
              FlutterErrorGuard.wrap(
                child: const MaterialApp(home: Scaffold(body: Text('Home'))),
              ),
            );

            FlutterErrorGuard.reportError(
              StateError('Original error'),
              type: AppErrorType.asynchronous,
            );
            await tester.pump();

            expect(find.byType(DefaultErrorScreen), findsOneWidget);
            expect(find.text('Something went wrong'), findsOneWidget);
          },
        );
      },
    );

    testWidgets(
      'prevents infinite loop when widget returned by errorBuilder throws during build',
      (tester) async {
        await _withErrorGuard(
          ErrorGuardConfig(
            showErrorScreen: true,
            chainPreviousHandler: false,
            errorBuilder: (context, error, stackTrace) {
              return const _ThrowingCustomScreen();
            },
          ),
          suppressFrameworkFailures: true,
          () async {
            await tester.pumpWidget(
              FlutterErrorGuard.wrap(
                child: const MaterialApp(home: Scaffold(body: Text('Home'))),
              ),
            );

            FlutterErrorGuard.reportError(
              StateError('Original error'),
              type: AppErrorType.asynchronous,
            );
            await tester.pump();
            await tester.pump();

            expect(find.byType(DefaultErrorScreen), findsOneWidget);
            expect(find.text('Something went wrong'), findsOneWidget);
          },
        );
      },
    );

    testWidgets(
      'falls back cleanly from broken errorBuilder child even when deduplication is enabled',
      (tester) async {
        await _withErrorGuard(
          ErrorGuardConfig(
            showErrorScreen: true,
            enableDeduplication: true,
            chainPreviousHandler: false,
            errorBuilder: (context, error, stackTrace) {
              return const _ThrowingCustomScreen();
            },
          ),
          suppressFrameworkFailures: true,
          () async {
            await tester.pumpWidget(
              FlutterErrorGuard.wrap(
                child: const MaterialApp(home: Scaffold(body: Text('Home'))),
              ),
            );

            // First trigger establishes the exception fingerprint in deduplicator.
            FlutterErrorGuard.reportError(
              StateError('Exception inside custom error screen build'),
              type: AppErrorType.asynchronous,
            );
            await tester.pump();
            await tester.pump();

            expect(find.byType(DefaultErrorScreen), findsOneWidget);
            expect(find.text('Something went wrong'), findsOneWidget);
          },
        );
      },
    );

    testWidgets(
      'DefaultErrorScreen respects dark theme and toggles technical details only when showDetails is true',
      (tester) async {
        final error = AppErrorDetails(
          id: 'err_dark_1',
          type: AppErrorType.unknown,
          exception: StateError('Secret internal exception'),
          stackTrace: StackTrace.fromString('#0 secretFrame (secret.dart:99)'),
          timestamp: DateTime.utc(2026, 1, 1),
          severity: ErrorSeverity.critical,
          message: 'Secret internal exception',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: DefaultErrorScreen(error: error, showDetails: false),
          ),
        );

        expect(find.text('Something went wrong'), findsOneWidget);
        expect(find.text('Technical Details'), findsNothing);
        expect(find.textContaining('Secret internal exception'), findsNothing);

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: DefaultErrorScreen(error: error, showDetails: true),
          ),
        );

        expect(find.text('Technical Details'), findsOneWidget);
        expect(find.textContaining('secretFrame'), findsNothing);

        await tester.tap(find.text('Technical Details'));
        await tester.pump();

        expect(find.textContaining('err_dark_1'), findsOneWidget);
        expect(find.textContaining('secretFrame'), findsOneWidget);
      },
    );

    testWidgets('ErrorGuardScope works safely when placed above MaterialApp', (
      tester,
    ) async {
      await _withErrorGuard(
        const ErrorGuardConfig(
          showErrorScreen: true,
          chainPreviousHandler: false,
        ),
        () async {
          await tester.pumpWidget(
            FlutterErrorGuard.wrap(
              child: const MaterialApp(home: Scaffold(body: Text('Root App'))),
            ),
          );

          FlutterErrorGuard.reportError(
            StateError('Root-level error'),
            type: AppErrorType.asynchronous,
          );
          await tester.pump();

          expect(find.byType(DefaultErrorScreen), findsOneWidget);
          expect(find.text('Something went wrong'), findsOneWidget);
          expect(find.text('Dismiss'), findsOneWidget);

          await tester.tap(find.text('Dismiss'));
          await tester.pump();

          expect(find.byType(DefaultErrorScreen), findsNothing);
          expect(find.text('Root App'), findsOneWidget);
        },
      );
    });
  });
}
