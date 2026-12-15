import 'dart:async';

import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeDioResponse {
  final int? statusCode;
  const _FakeDioResponse(this.statusCode);
}

class _FakeDioRequestOptions {
  final Uri uri;
  final String method;
  const _FakeDioRequestOptions({required this.uri, required this.method});
}

class _FakeDioException implements Exception {
  final _FakeDioResponse? response;
  final String type;
  final _FakeDioRequestOptions? requestOptions;
  final String? message;
  final StackTrace stackTrace;

  _FakeDioException({
    this.response,
    required this.type,
    this.requestOptions,
    this.message,
    StackTrace? stackTrace,
  }) : stackTrace = stackTrace ?? StackTrace.current;
}

class _FailingAdapter extends ErrorReportingAdapter {
  @override
  String get name => 'failing';

  @override
  Future<void> report(AppErrorDetails error) async {
    throw StateError('Telemetry backend offline');
  }
}

void main() {
  group('ErrorLogger & ErrorSanitizer', () {
    tearDown(() {
      FlutterErrorGuard.dispose();
    });

    test('records logs up to maxLogSize and clears on clearLogs', () {
      FlutterErrorGuard.initialize(
        config: const ErrorGuardConfig(
          enableLogging: true,
          maxLogSize: 3,
          enableDeduplication: false,
          chainPreviousHandler: false,
        ),
      );

      for (var i = 1; i <= 5; i++) {
        FlutterErrorGuard.reportError(
          Exception('Error #$i'),
          message: 'Error #$i',
        );
      }

      final logs = FlutterErrorGuard.getLogs();
      expect(logs, hasLength(3));
      expect(logs.map((e) => e.message).toList(), [
        'Error #3',
        'Error #4',
        'Error #5',
      ]);
      expect(FlutterErrorGuard.logCount, 3);
      expect(() => logs.add(logs.first), throwsUnsupportedError);

      FlutterErrorGuard.clearLogs();
      expect(FlutterErrorGuard.getLogs(), isEmpty);
      expect(FlutterErrorGuard.logCount, 0);
    });

    test('does not record logs when enableLogging is false', () {
      FlutterErrorGuard.initialize(
        config: const ErrorGuardConfig(
          enableLogging: false,
          chainPreviousHandler: false,
        ),
      );

      FlutterErrorGuard.reportError(Exception('Ignored log'));

      expect(FlutterErrorGuard.getLogs(), isEmpty);
      expect(FlutterErrorGuard.handledErrorCount, 1);
    });

    test('redacts sensitive tokens and supports custom sanitizer & onLog', () {
      final logged = <AppErrorDetails>[];

      FlutterErrorGuard.initialize(
        config: ErrorGuardConfig(
          enableLogging: true,
          enableDefaultSanitization: true,
          chainPreviousHandler: false,
          sanitizer: (details) => details.copyWith(
            message: '${details.message} [custom-sanitized]',
          ),
          onLog: (details) {
            logged.add(details);
            throw StateError('Listener failed');
          },
        ),
      );

      FlutterErrorGuard.reportError(
        Exception('Auth failed'),
        message: 'Authorization: Bearer abc.def.ghi password=supersecret',
      );

      expect(logged, hasLength(1));
      final stored = FlutterErrorGuard.getLogs().single;
      expect(stored.message, isNot(contains('abc.def.ghi')));
      expect(stored.message, isNot(contains('supersecret')));
      expect(stored.message, contains('Bearer [REDACTED]'));
      expect(stored.message, contains('password=[REDACTED]'));
      expect(stored.message, endsWith('[custom-sanitized]'));
    });

    test('ErrorSanitizer.redactUri masks sensitive query parameters', () {
      final uri = Uri.parse(
        'https://api.example.com/v1/profile?token=secret123&page=2&api_key=xyz',
      );

      final redacted = ErrorSanitizer.redactUri(uri);
      expect(redacted, contains('page=2'));
      expect(redacted, isNot(contains('secret123')));
      expect(redacted, isNot(contains('xyz')));
      expect(redacted, contains('token=%5BREDACTED%5D'));
    });
  });

  group('ErrorReportingAdapters', () {
    tearDown(() {
      FlutterErrorGuard.dispose();
    });

    test(
      'dispatches sanitized errors asynchronously to Crashlytics, Sentry, and custom adapters',
      () async {
        final customCalls = <AppErrorDetails>[];
        String? crashlyticsReason;
        bool? crashlyticsFatal;
        Object? sentryException;

        FlutterErrorGuard.initialize(
          config: ErrorGuardConfig(
            chainPreviousHandler: false,
            enableDeduplication: false,
            reportingAdapters: [
              CallbackErrorAdapter(
                name: 'analytics',
                filter: (error) => error.severity != ErrorSeverity.low,
                onReport: customCalls.add,
              ),
              CrashlyticsErrorAdapter(
                onRecordError: (error, stack, {reason, fatal = false}) {
                  crashlyticsReason = reason;
                  crashlyticsFatal = fatal;
                },
              ),
              SentryErrorAdapter(
                onCaptureException: (error, stack, {details}) {
                  sentryException = error;
                },
              ),
              _FailingAdapter(),
            ],
          ),
        );

        final original = StateError('Critical backend error');
        FlutterErrorGuard.reportError(
          original,
          severity: ErrorSeverity.critical,
          message: 'Failed with token=my_secret_value',
        );

        // Adapters execute asynchronously without blocking reportError.
        expect(customCalls, isEmpty);

        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);

        expect(customCalls, hasLength(1));
        expect(customCalls.single.message, isNot(contains('my_secret_value')));
        expect(crashlyticsReason, contains('[REDACTED]'));
        expect(crashlyticsFatal, isTrue);
        expect(sentryException, same(original));
      },
    );
  });

  group('DioErrorAdapter & HttpErrorAdapter', () {
    tearDown(() {
      FlutterErrorGuard.dispose();
    });

    test(
      'DioErrorAdapter classifies status codes, timeouts, and redacts URI query params',
      () {
        FlutterErrorGuard.initialize(
          config: const ErrorGuardConfig(
            enableDeduplication: false,
            chainPreviousHandler: false,
            showErrorScreen: false,
          ),
        );

        final authErr = DioErrorAdapter.capture(
          _FakeDioException(
            response: const _FakeDioResponse(401),
            type: 'DioExceptionType.badResponse',
            requestOptions: _FakeDioRequestOptions(
              uri: Uri.parse('https://api.test/me?access_token=topsecret'),
              method: 'get',
            ),
            message: 'Unauthorized',
          ),
        );
        expect(authErr?.type, AppErrorType.authentication);
        expect(authErr?.source, ErrorSource.integration);
        expect(authErr?.message, isNot(contains('topsecret')));
        expect(authErr?.message, contains('GET'));
        expect(authErr?.message, contains('HTTP 401'));

        final serverErr = DioErrorAdapter.capture(
          _FakeDioException(
            response: const _FakeDioResponse(503),
            type: 'DioExceptionType.badResponse',
            message: 'Service unavailable',
          ),
        );
        expect(serverErr?.type, AppErrorType.server);

        final timeoutErr = DioErrorAdapter.capture(
          _FakeDioException(
            type: 'DioExceptionType.connectionTimeout',
            message: 'Timed out after 10s',
          ),
        );
        expect(timeoutErr?.type, AppErrorType.network);
        expect(timeoutErr?.severity, ErrorSeverity.medium);
      },
    );

    test(
      'HttpErrorAdapter classifies status codes and transport exceptions',
      () {
        FlutterErrorGuard.initialize(
          config: const ErrorGuardConfig(
            enableDeduplication: false,
            chainPreviousHandler: false,
            showErrorScreen: false,
          ),
        );

        final forbidden = HttpErrorAdapter.captureStatusCode(
          403,
          uri: Uri.parse('https://api.test/admin?key=secret_key'),
          method: 'post',
        );
        expect(forbidden?.type, AppErrorType.authentication);
        expect(forbidden?.message, isNot(contains('secret_key')));

        final badGateway = HttpErrorAdapter.captureStatusCode(502);
        expect(badGateway?.type, AppErrorType.server);

        final clientFailure = HttpErrorAdapter.captureException(
          TimeoutException('Connection timed out'),
          uri: Uri.parse('https://api.test/items'),
          method: 'get',
        );
        expect(clientFailure?.type, AppErrorType.network);
        expect(clientFailure?.source, ErrorSource.integration);
      },
    );
  });
}
