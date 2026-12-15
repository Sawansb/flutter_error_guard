import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FrameworkErrorHandler & FlutterErrorGuard', () {
    late FlutterExceptionHandler? originalOnError;
    late ErrorWidgetBuilder originalErrorWidgetBuilder;

    setUp(() {
      originalOnError = FlutterError.onError;
      originalErrorWidgetBuilder = ErrorWidget.builder;
    });

    tearDown(() {
      FlutterErrorGuard.dispose();
      FlutterError.onError = originalOnError;
      ErrorWidget.builder = originalErrorWidgetBuilder;
    });

    test('captures FlutterErrorDetails and invokes onError callback', () {
      final captured = <AppErrorDetails>[];
      var chainedCalls = 0;

      FlutterError.onError = (_) {
        chainedCalls += 1;
      };

      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          chainPreviousHandler: true,
          onError: captured.add,
        ),
      );

      final stack = StackTrace.current;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: StateError('framework boom'),
          stack: stack,
          library: 'widgets library',
          context: ErrorDescription('while building SampleWidget'),
        ),
      );

      expect(captured, hasLength(1));
      expect(captured.first.type, AppErrorType.widgetBuild);
      expect(captured.first.exception, isA<StateError>());
      expect(captured.first.stackTrace, same(stack));
      expect(captured.first.source, ErrorSource.framework);
      expect(chainedCalls, 1);
    });

    test('respects chainPreviousHandler = false', () {
      var chainedCalls = 0;
      FlutterError.onError = (_) {
        chainedCalls += 1;
      };

      final captured = <AppErrorDetails>[];
      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          chainPreviousHandler: false,
          onError: captured.add,
        ),
      );

      FlutterError.reportError(
        FlutterErrorDetails(
          exception: Exception('suppressed chain'),
          library: 'gestures library',
        ),
      );

      expect(captured, hasLength(1));
      expect(chainedCalls, 0);
    });

    test(
      'does not install duplicate handlers when initialize is called twice',
      () {
        var chainedCalls = 0;
        FlutterError.onError = (_) {
          chainedCalls += 1;
        };

        final firstCapture = <AppErrorDetails>[];
        final secondCapture = <AppErrorDetails>[];

        FlutterErrorGuard.initialize(
          config: ErrorGuardConfig(
            chainPreviousHandler: true,
            onError: firstCapture.add,
          ),
        );

        FlutterErrorGuard.initialize(
          config: ErrorGuardConfig(
            chainPreviousHandler: true,
            onError: secondCapture.add,
          ),
        );

        FlutterError.reportError(
          FlutterErrorDetails(exception: Exception('single event')),
        );

        expect(firstCapture, isEmpty);
        expect(secondCapture, hasLength(1));
        expect(chainedCalls, 1);
        expect(FlutterErrorGuard.handledErrorCount, 1);
      },
    );

    test(
      'dispose restores original FlutterError.onError and ErrorWidget.builder',
      () {
        void sentinelHandler(FlutterErrorDetails details) {}
        FlutterError.onError = sentinelHandler;

        FlutterErrorGuard.initialize();
        expect(FlutterError.onError, isNot(equals(sentinelHandler)));
        expect(FlutterErrorGuard.isInitialized, isTrue);

        FlutterErrorGuard.dispose();
        expect(FlutterError.onError, equals(sentinelHandler));
        expect(ErrorWidget.builder, equals(originalErrorWidgetBuilder));
        expect(FlutterErrorGuard.isInitialized, isFalse);
      },
    );

    test('prevents infinite recursion when onError callback throws', () {
      var invocations = 0;
      FlutterError.onError = (_) {};

      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          chainPreviousHandler: false,
          onError: (details) {
            invocations += 1;
            // Calling reportError inside onError must not infinitely recurse.
            FlutterErrorGuard.reportError(StateError('nested error'));
            throw StateError('callback failed');
          },
        ),
      );

      expect(
        () => FlutterErrorGuard.reportError(Exception('outer error')),
        returnsNormally,
      );
      expect(invocations, 1);
      expect(FlutterErrorGuard.handledErrorCount, 1);
    });
  });
}
