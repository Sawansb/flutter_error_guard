import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_error_guard_example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('End-to-end verification of all error guard scenarios', (
    tester,
  ) async {
    final originalOnError = FlutterError.onError;
    final controller = ErrorDemoController(chainPreviousHandler: false);
    FlutterError.onError = (_) {};
    FlutterErrorGuard.initialize(config: controller.buildConfig());

    try {
      await tester.pumpWidget(
        FlutterErrorGuard.wrap(
          child: ErrorGuardExampleApp(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> tapButton(String label) async {
        final finder = find.text(label);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      // 1. Null Check Error -> DefaultErrorScreen + Try Again recovery
      await tapButton('1. Null Check Error');
      expect(find.text('Category: nullCheck'), findsOneWidget);
      expect(find.byType(DefaultErrorScreen), findsOneWidget);
      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();
      expect(find.byType(DefaultErrorScreen), findsNothing);

      // 2. Widget Build Exception -> Local fallback keeps home alive
      await tapButton('2. Widget Build Exception');
      await tester.ensureVisible(
        find.byType(DefaultWidgetErrorFallback, skipOffstage: false),
      );
      await tester.pumpAndSettle();
      expect(find.text('Category: widgetBuild'), findsOneWidget);
      expect(find.byType(DefaultWidgetErrorFallback), findsOneWidget);

      // 3. Rendering / Layout Error
      await tapButton('3. Rendering / Layout Error');
      expect(find.text('Category: rendering'), findsOneWidget);

      // Clear broken widgets before next checks
      await tester.tap(find.byIcon(Icons.cleaning_services_outlined));
      await tester.pumpAndSettle();

      // 6. Real Android Child Isolate Exception
      await tapButton('6. Child Isolate Exception');
      for (var i = 0; i < 30; i++) {
        if (find.text('Category: isolate').evaluate().isNotEmpty) {
          break;
        }
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(find.text('Category: isolate'), findsOneWidget);
      expect(find.byType(DefaultErrorScreen), findsOneWidget);
      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();

      // 7. Custom App Error
      await tapButton('7. Custom App Error');
      expect(find.text('Category: custom'), findsOneWidget);
      expect(find.text('Error Screen Displayed: No'), findsOneWidget);

      // 8. Simulated Network Error (504 -> server)
      await tapButton('8. Simulated Network Error');
      expect(find.text('Category: server'), findsOneWidget);
      expect(find.byType(DefaultErrorScreen), findsOneWidget);
      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();

      // 9. Fallback Screen Recursion Test -> falls back safely to DefaultErrorScreen
      await tapButton('9. Fallback Screen Recursion Test');
      expect(find.byType(DefaultErrorScreen), findsOneWidget);
      expect(find.text('Something went wrong'), findsOneWidget);
      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();

      // 4 & 5. Explicit Zone async + Timer error capture
      final zoneErrors = <AppErrorDetails>[];
      FlutterErrorGuard.initialize(
        config: controller.buildConfig().copyWith(
          onError: zoneErrors.add,
          showErrorScreen: false,
        ),
      );

      final asyncDone = Completer<void>();
      final timerDone = Completer<void>();
      FlutterErrorGuard.runZoned(
        () {
          unawaited(Future<void>.error(StateError('Emulator async error')));
          Timer(const Duration(milliseconds: 20), () {
            throw RangeError('Emulator timer error');
          });
        },
        onZoneError: (error, _) {
          if (error is StateError && !asyncDone.isCompleted) {
            asyncDone.complete();
          } else if (error is RangeError && !timerDone.isCompleted) {
            timerDone.complete();
          }
        },
      );

      await Future.wait([
        asyncDone.future.timeout(const Duration(seconds: 5)),
        timerDone.future.timeout(const Duration(seconds: 5)),
      ]);
      expect(zoneErrors.where((e) => e.source == ErrorSource.zone).length, 2);
    } finally {
      FlutterErrorGuard.dispose();
      FlutterError.onError = originalOnError;
    }
  });
}
