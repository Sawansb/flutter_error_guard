import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_error_guard/src/core/error_classifier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ErrorClassifier', () {
    late ErrorClassifier classifier;

    setUp(() {
      classifier = ErrorClassifier();
    });

    test('classifies widget build errors using library and context', () {
      final stack = StackTrace.current;
      final details = FlutterErrorDetails(
        exception: StateError('Failed during build'),
        stack: stack,
        library: 'widgets library',
        context: ErrorDescription('while building TestWidget'),
      );

      final result = classifier.classifyFlutterError(details);

      expect(result.type, AppErrorType.widgetBuild);
      expect(result.severity, ErrorSeverity.high);
      expect(result.exception, isA<StateError>());
      expect(result.stackTrace, same(stack));
      expect(result.library, 'widgets library');
      expect(result.source, ErrorSource.framework);
      expect(result.id, isNotEmpty);
    });

    test('classifies rendering errors from rendering library', () {
      final details = FlutterErrorDetails(
        exception: FlutterError('A RenderFlex overflowed by 42 pixels.'),
        library: 'rendering library',
        context: ErrorDescription('during layout'),
      );

      final result = classifier.classifyFlutterError(details);

      expect(result.type, AppErrorType.rendering);
      expect(result.severity, ErrorSeverity.high);
    });

    test('identifies genuine null check operator TypeError', () {
      late Object capturedError;
      late StackTrace capturedStack;

      try {
        String? missing;
        // Intentionally trigger Dart's null-check operator failure.
        // ignore: dead_code
        missing!.isEmpty;
      } catch (e, st) {
        capturedError = e;
        capturedStack = st;
      }

      final result = classifier.classify(
        exception: capturedError,
        stackTrace: capturedStack,
        source: ErrorSource.framework,
      );

      expect(result.type, AppErrorType.nullCheck);
      expect(result.severity, ErrorSeverity.high);
      expect(result.stackTrace, same(capturedStack));
    });

    test(
      'does not misclassify non-TypeError exceptions mentioning null check',
      () {
        final result = classifier.classify(
          exception: Exception('Null check operator used on a null value'),
          source: ErrorSource.manual,
        );

        expect(result.type, isNot(AppErrorType.nullCheck));
        expect(result.type, AppErrorType.custom);
      },
    );

    test('does not misclassify unrelated TypeError as nullCheck', () {
      late Object typeError;
      try {
        final dynamic value = 123;
        // ignore: unused_local_variable
        final String cast = value as String;
      } catch (e) {
        typeError = e;
      }

      final result = classifier.classify(
        exception: typeError,
        source: ErrorSource.framework,
      );

      expect(result.type, isNot(AppErrorType.nullCheck));
    });

    test('classifies TimeoutException as network error', () {
      final result = classifier.classify(
        exception: TimeoutException('Request timed out'),
        source: ErrorSource.manual,
      );

      expect(result.type, AppErrorType.network);
      expect(result.severity, ErrorSeverity.medium);
    });

    test('generates unique IDs across consecutive errors', () {
      final first = classifier.classify(exception: Exception('one'));
      final second = classifier.classify(exception: Exception('two'));
      final third = classifier.classify(exception: Exception('three'));

      expect({first.id, second.id, third.id}, hasLength(3));
    });

    test('respects explicit type and severity overrides', () {
      final original = FormatException('bad payload');
      final result = classifier.classify(
        exception: original,
        explicitType: AppErrorType.server,
        explicitSeverity: ErrorSeverity.critical,
        message: 'HTTP 502 from backend',
      );

      expect(result.type, AppErrorType.server);
      expect(result.severity, ErrorSeverity.critical);
      expect(result.message, 'HTTP 502 from backend');
      expect(result.exception, same(original));
    });
  });
}
