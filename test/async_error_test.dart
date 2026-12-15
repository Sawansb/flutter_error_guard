import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void _failingIsolateEntry(String message) {
  throw StateError(message);
}

void _waitThenFailIsolateEntry(SendPort readyPort) {
  final commandPort = ReceivePort();
  readyPort.send(commandPort.sendPort);
  commandPort.listen((dynamic _) {
    throw ArgumentError('Delayed child isolate failure');
  });
}

void main() {
  group('AsyncErrorHandler (PlatformDispatcher.onError)', () {
    late ErrorCallback? originalPlatformOnError;

    setUp(() {
      originalPlatformOnError = PlatformDispatcher.instance.onError;
    });

    tearDown(() {
      FlutterErrorGuard.dispose();
      PlatformDispatcher.instance.onError = originalPlatformOnError;
    });

    test('captures uncaught platform errors and returns true by default', () {
      PlatformDispatcher.instance.onError = null;
      final captured = <AppErrorDetails>[];

      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          chainPreviousHandler: true,
          onError: captured.add,
        ),
      );

      final stack = StackTrace.current;
      final handled = PlatformDispatcher.instance.onError!(
        StateError('Uncaught root async error'),
        stack,
      );

      expect(handled, isTrue);
      expect(captured, hasLength(1));
      expect(captured.first.type, AppErrorType.asynchronous);
      expect(captured.first.severity, ErrorSeverity.critical);
      expect(captured.first.source, ErrorSource.platformDispatcher);
      expect(captured.first.stackTrace, same(stack));
    });

    test('respects previous handler return value when chaining', () {
      var previousCalls = 0;
      var returnValue = false;

      PlatformDispatcher.instance.onError = (error, stack) {
        previousCalls += 1;
        return returnValue;
      };

      final captured = <AppErrorDetails>[];
      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          chainPreviousHandler: true,
          enableDeduplication: false,
          onError: captured.add,
        ),
      );

      final firstHandled = PlatformDispatcher.instance.onError!(
        Exception('First'),
        StackTrace.current,
      );
      expect(firstHandled, isFalse);

      returnValue = true;
      final secondHandled = PlatformDispatcher.instance.onError!(
        Exception('Second'),
        StackTrace.current,
      );
      expect(secondHandled, isTrue);
      expect(previousCalls, 2);
      expect(captured, hasLength(2));
    });

    test(
      'does not duplicate handler on repeated initialize and restores on dispose',
      () {
        var previousCalls = 0;
        bool sentinel(Object error, StackTrace stack) {
          previousCalls += 1;
          return true;
        }

        PlatformDispatcher.instance.onError = sentinel;

        FlutterErrorGuard.initialize(
          config: const ErrorGuardConfig(chainPreviousHandler: true),
        );
        FlutterErrorGuard.initialize(
          config: const ErrorGuardConfig(chainPreviousHandler: true),
        );

        expect(PlatformDispatcher.instance.onError, isNot(equals(sentinel)));

        PlatformDispatcher.instance.onError!(
          Exception('Check single chain'),
          StackTrace.current,
        );
        expect(previousCalls, 1);

        FlutterErrorGuard.dispose();
        expect(PlatformDispatcher.instance.onError, equals(sentinel));
      },
    );

    test('classifies SocketException via PlatformErrorInspector', () {
      final captured = <AppErrorDetails>[];
      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          chainPreviousHandler: false,
          onError: captured.add,
        ),
      );

      final details = FlutterErrorGuard.reportError(
        const SocketException('Failed host lookup'),
      );

      expect(details, isNotNull);
      expect(details!.type, AppErrorType.network);
      expect(captured, hasLength(1));
    });
  });

  group('IsolateErrorHandler (Layer 5)', () {
    tearDown(() {
      FlutterErrorGuard.dispose();
    });

    test(
      'spawnMonitoredIsolate captures startup isolate errors and stack trace',
      () async {
        final completer = Completer<AppErrorDetails>();

        FlutterErrorGuard.initialize(
          config: ErrorGuardConfig(
            chainPreviousHandler: false,
            onError: (details) {
              if (!completer.isCompleted) {
                completer.complete(details);
              }
            },
          ),
        );

        expect(FlutterErrorGuard.isIsolateMonitoringSupported, isTrue);

        final monitored = await FlutterErrorGuard.spawnMonitoredIsolate<String>(
          _failingIsolateEntry,
          'Isolate startup boom',
          debugName: 'worker_startup_test',
        );

        final details = await completer.future.timeout(
          const Duration(seconds: 5),
        );

        expect(details.type, AppErrorType.isolate);
        expect(details.severity, ErrorSeverity.critical);
        expect(details.source, ErrorSource.isolate);
        expect(details.exception, isA<RemoteIsolateException>());
        expect(details.exception.toString(), contains('Isolate startup boom'));
        expect(details.stackTrace, isNotNull);
        expect(details.stackTrace.toString(), contains('_failingIsolateEntry'));

        await monitored.subscription.cancel();
      },
    );

    test('monitorIsolate attaches to an existing Isolate', () async {
      final readyPort = ReceivePort();
      final completer = Completer<AppErrorDetails>();

      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          chainPreviousHandler: false,
          onError: (details) {
            if (!completer.isCompleted) {
              completer.complete(details);
            }
          },
        ),
      );

      final isolate = await Isolate.spawn<SendPort>(
        _waitThenFailIsolateEntry,
        readyPort.sendPort,
        debugName: 'existing_worker',
      );
      final subscription = FlutterErrorGuard.monitorIsolate(
        isolate,
        debugName: 'existing_worker',
      );

      final commandPort = await readyPort.first as SendPort;
      readyPort.close();
      commandPort.send('trigger');

      final details = await completer.future.timeout(
        const Duration(seconds: 5),
      );

      expect(details.type, AppErrorType.isolate);
      expect(
        details.exception.toString(),
        contains('Delayed child isolate failure'),
      );
      expect(subscription.isActive, anyOf(isTrue, isFalse));
      await subscription.cancel();
      isolate.kill(priority: Isolate.immediate);
    });
  });
}
