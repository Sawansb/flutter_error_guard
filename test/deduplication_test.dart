import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_error_guard/src/core/error_deduplicator.dart';
import 'package:flutter_test/flutter_test.dart';

AppErrorDetails _makeDetails({
  required String id,
  required Object exception,
  AppErrorType type = AppErrorType.custom,
  StackTrace? stackTrace,
  String? message,
}) {
  return AppErrorDetails(
    id: id,
    type: type,
    exception: exception,
    timestamp: DateTime.utc(2026, 1, 1),
    severity: ErrorSeverity.medium,
    stackTrace: stackTrace,
    message: message,
  );
}

void main() {
  group('ErrorDeduplicator', () {
    test('suppresses identical exception instance within window', () {
      var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
      final deduplicator = ErrorDeduplicator(
        window: const Duration(seconds: 2),
        clock: () => now,
      );

      final sharedError = StateError('Shared instance');
      final first = _makeDetails(
        id: '1',
        exception: sharedError,
        stackTrace: StackTrace.fromString('#0 foo (file.dart:10)'),
      );
      final second = _makeDetails(
        id: '2',
        exception: sharedError,
        stackTrace: StackTrace.fromString('#0 bar (file.dart:20)'),
      );

      expect(deduplicator.shouldSuppress(first), isFalse);
      expect(deduplicator.shouldSuppress(second), isTrue);
      expect(deduplicator.suppressedCount, 1);

      // Advance past window -> same exception is accepted again.
      now = now.add(const Duration(seconds: 3));
      expect(deduplicator.shouldSuppress(second), isFalse);
    });

    test(
      'suppresses matching fingerprint within window but allows distinct errors',
      () {
        final now = DateTime.utc(2026, 1, 1, 12, 0, 0);
        final deduplicator = ErrorDeduplicator(
          window: const Duration(seconds: 2),
          clock: () => now,
        );

        final stackA = StackTrace.fromString('#0 buildA (a.dart:10)');
        final stackB = StackTrace.fromString('#0 buildB (b.dart:25)');

        final event1 = _makeDetails(
          id: '1',
          exception: Exception('Failure A'),
          stackTrace: stackA,
        );
        final duplicateFingerprint = _makeDetails(
          id: '2',
          exception: Exception('Failure A'),
          stackTrace: stackA,
        );
        final differentMessage = _makeDetails(
          id: '3',
          exception: Exception('Failure B'),
          stackTrace: stackA,
        );
        final differentFrame = _makeDetails(
          id: '4',
          exception: Exception('Failure A'),
          stackTrace: stackB,
        );

        expect(deduplicator.shouldSuppress(event1), isFalse);
        expect(deduplicator.shouldSuppress(duplicateFingerprint), isTrue);
        expect(deduplicator.shouldSuppress(differentMessage), isFalse);
        expect(deduplicator.shouldSuppress(differentFrame), isFalse);
        expect(deduplicator.suppressedCount, 1);
      },
    );

    test(
      'identicalInstanceOnly strategy allows separate instances with same message',
      () {
        final deduplicator = ErrorDeduplicator(
          strategy: DeduplicationStrategy.identicalInstanceOnly,
        );
        final stack = StackTrace.fromString('#0 same (same.dart:1)');

        final shared = Exception('Same');
        expect(
          deduplicator.shouldSuppress(
            _makeDetails(id: '1', exception: shared, stackTrace: stack),
          ),
          isFalse,
        );
        expect(
          deduplicator.shouldSuppress(
            _makeDetails(id: '2', exception: shared, stackTrace: stack),
          ),
          isTrue,
        );
        expect(
          deduplicator.shouldSuppress(
            _makeDetails(
              id: '3',
              exception: Exception('Same'),
              stackTrace: stack,
            ),
          ),
          isFalse,
        );
      },
    );

    test('bounds tracked entries to maxTrackedEntries', () {
      final deduplicator = ErrorDeduplicator(maxTrackedEntries: 2);

      for (var i = 0; i < 5; i++) {
        expect(
          deduplicator.shouldSuppress(
            _makeDetails(id: '$i', exception: Exception('Err $i')),
          ),
          isFalse,
        );
      }

      // Oldest entry ('Err 0') was evicted when capacity (2) was exceeded.
      expect(
        deduplicator.shouldSuppress(
          _makeDetails(id: 'repeat0', exception: Exception('Err 0')),
        ),
        isFalse,
      );
    });
  });

  group('FlutterErrorGuard deduplication integration', () {
    tearDown(() {
      FlutterErrorGuard.dispose();
    });

    test('suppresses rapid duplicate reportError calls when enabled', () {
      final captured = <AppErrorDetails>[];
      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          enableDeduplication: true,
          chainPreviousHandler: false,
          onError: captured.add,
        ),
      );

      final stack = StackTrace.fromString('#0 submit (form.dart:42)');
      final first = FlutterErrorGuard.reportError(
        Exception('Duplicate click'),
        stackTrace: stack,
      );
      final second = FlutterErrorGuard.reportError(
        Exception('Duplicate click'),
        stackTrace: stack,
      );
      final distinct = FlutterErrorGuard.reportError(
        Exception('Different error'),
        stackTrace: stack,
      );

      expect(first, isNotNull);
      expect(second, isNull);
      expect(distinct, isNotNull);
      expect(captured, hasLength(2));
      expect(FlutterErrorGuard.handledErrorCount, 2);
      expect(FlutterErrorGuard.suppressedDuplicateCount, 1);
    });

    test('processes all errors when enableDeduplication is false', () {
      final captured = <AppErrorDetails>[];
      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          enableDeduplication: false,
          chainPreviousHandler: false,
          onError: captured.add,
        ),
      );

      final shared = StateError('Repeated error');
      FlutterErrorGuard.reportError(shared);
      FlutterErrorGuard.reportError(shared);

      expect(captured, hasLength(2));
      expect(FlutterErrorGuard.suppressedDuplicateCount, 0);
    });
  });
}
