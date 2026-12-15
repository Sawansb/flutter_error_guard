import 'package:flutter/material.dart';
import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_test/flutter_test.dart';

class _ThrowingWidget extends StatelessWidget {
  final Object error;

  const _ThrowingWidget({required this.error});

  @override
  Widget build(BuildContext context) {
    throw error;
  }
}

class _ThrowingFallbackWidget extends StatelessWidget {
  const _ThrowingFallbackWidget();

  @override
  Widget build(BuildContext context) {
    throw StateError('Fallback widget itself threw');
  }
}

void main() {
  group('WidgetErrorHandler & DefaultWidgetErrorFallback', () {
    testWidgets(
      'replaces failing widget with DefaultWidgetErrorFallback while keeping siblings alive',
      (tester) async {
        final originalOnError = FlutterError.onError;
        final captured = <AppErrorDetails>[];

        FlutterError.onError = (_) {};
        FlutterErrorGuard.initialize(
          config: ErrorGuardConfig(
            chainPreviousHandler: false,
            onError: captured.add,
          ),
        );

        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    const Text('Healthy sibling'),
                    _ThrowingWidget(error: StateError('Broken child')),
                  ],
                ),
              ),
            ),
          );

          expect(find.text('Healthy sibling'), findsOneWidget);
          expect(find.byType(DefaultWidgetErrorFallback), findsOneWidget);
          expect(find.text('Unable to display widget'), findsOneWidget);
          expect(captured, hasLength(1));
          expect(captured.first.type, AppErrorType.widgetBuild);
        } finally {
          FlutterErrorGuard.dispose();
          FlutterError.onError = originalOnError;
        }
      },
    );

    testWidgets('uses custom widgetErrorBuilder when provided', (tester) async {
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (_) {};
      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          chainPreviousHandler: false,
          widgetErrorBuilder: (details) {
            return const Text('Custom local fallback');
          },
        ),
      );

      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: _ThrowingWidget(error: Exception('Oops'))),
          ),
        );

        expect(find.text('Custom local fallback'), findsOneWidget);
      } finally {
        FlutterErrorGuard.dispose();
        FlutterError.onError = originalOnError;
      }
    });

    testWidgets(
      'prevents infinite loop when widgetErrorBuilder throws synchronously',
      (tester) async {
        final originalOnError = FlutterError.onError;
        final captured = <AppErrorDetails>[];
        FlutterError.onError = (_) {};
        FlutterErrorGuard.initialize(
          config: ErrorGuardConfig(
            chainPreviousHandler: false,
            onError: captured.add,
            widgetErrorBuilder: (details) {
              throw StateError('Synchronous builder failure');
            },
          ),
        );

        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: _ThrowingWidget(error: Exception('Primary widget error')),
              ),
            ),
          );

          expect(find.byType(DefaultWidgetErrorFallback), findsOneWidget);
          expect(captured.length, 2);
          expect(captured[1].source, ErrorSource.widgetBuilder);
        } finally {
          FlutterErrorGuard.dispose();
          FlutterError.onError = originalOnError;
        }
      },
    );

    testWidgets(
      'prevents infinite loop when widget returned by widgetErrorBuilder throws during build',
      (tester) async {
        final originalOnError = FlutterError.onError;
        FlutterError.onError = (_) {};
        FlutterErrorGuard.initialize(
          config: ErrorGuardConfig(
            chainPreviousHandler: false,
            widgetErrorBuilder: (details) => const _ThrowingFallbackWidget(),
          ),
        );

        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: _ThrowingWidget(error: Exception('Primary widget error')),
              ),
            ),
          );

          expect(find.byType(ErrorWidget), findsOneWidget);
        } finally {
          FlutterErrorGuard.dispose();
          FlutterError.onError = originalOnError;
        }
      },
    );

    testWidgets(
      'DefaultWidgetErrorFallback handles tight 40x40 and unbounded constraints without overflow',
      (tester) async {
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                SizedBox(
                  width: 40,
                  height: 40,
                  child: DefaultWidgetErrorFallback(),
                ),
                DefaultWidgetErrorFallback(showDetails: false),
              ],
            ),
          ),
        );

        expect(find.byType(DefaultWidgetErrorFallback), findsNWidgets(2));
        expect(find.text('!'), findsOneWidget);
        expect(find.text('Unable to display widget'), findsOneWidget);
      },
    );
  });
}
