import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ZoneErrorHandler (FlutterErrorGuard.runZoned)', () {
    tearDown(() {
      FlutterErrorGuard.dispose();
    });

    test('returns body result when no error is thrown', () {
      final result = FlutterErrorGuard.runZoned<int>(
        () => 42,
        config: const ErrorGuardConfig(chainPreviousHandler: false),
      );

      expect(result, 42);
    });

    test('captures unawaited Future error inside guarded zone', () async {
      final completer = Completer<AppErrorDetails>();

      FlutterErrorGuard.runZoned<void>(
        () {
          unawaited(Future<void>.error(StateError('Unawaited future failure')));
        },
        config: ErrorGuardConfig(
          chainPreviousHandler: false,
          onError: (details) {
            if (!completer.isCompleted) {
              completer.complete(details);
            }
          },
        ),
      );

      final details = await completer.future.timeout(
        const Duration(seconds: 2),
      );
      expect(details.type, AppErrorType.asynchronous);
      expect(details.source, ErrorSource.zone);
      expect(details.exception, isA<StateError>());
    });

    test('captures Timer callback exception inside guarded zone', () async {
      final completer = Completer<AppErrorDetails>();

      FlutterErrorGuard.runZoned<void>(
        () {
          Timer(Duration.zero, () {
            throw RangeError('Timer callback boom');
          });
        },
        config: ErrorGuardConfig(
          chainPreviousHandler: false,
          onError: (details) {
            if (!completer.isCompleted) {
              completer.complete(details);
            }
          },
        ),
      );

      final details = await completer.future.timeout(
        const Duration(seconds: 2),
      );
      expect(details.type, AppErrorType.asynchronous);
      expect(details.source, ErrorSource.zone);
      expect(details.exception, isA<RangeError>());
    });

    test('invokes onZoneError safely even if onZoneError throws', () {
      final captured = <AppErrorDetails>[];
      var zoneCallbackCalls = 0;

      final result = FlutterErrorGuard.runZoned<String>(
        () => throw FormatException('Sync zone throw'),
        config: ErrorGuardConfig(
          chainPreviousHandler: false,
          onError: captured.add,
        ),
        onZoneError: (error, stack) {
          zoneCallbackCalls += 1;
          throw StateError('Secondary error inside onZoneError');
        },
      );

      expect(result, isNull);
      expect(zoneCallbackCalls, 1);
      expect(captured, hasLength(1));
      expect(captured.first.source, ErrorSource.zone);
    });

    test('runs body inside an active child Zone suitable for binding init', () {
      final rootZone = Zone.current;
      late Zone bodyZone;

      FlutterErrorGuard.runZoned<void>(() {
        bodyZone = Zone.current;
        WidgetsFlutterBinding.ensureInitialized();
      }, config: const ErrorGuardConfig(chainPreviousHandler: false));

      expect(bodyZone, isNot(same(rootZone)));
    });
  });
}
