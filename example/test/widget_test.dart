import 'package:flutter/material.dart';
import 'package:flutter_error_guard/flutter_error_guard.dart';
import 'package:flutter_error_guard_example/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Example app demonstrates local fallback, custom error screen, network capture, and fallback recursion safety',
    (tester) async {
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

        expect(find.text('Flutter Error Guard Demo'), findsOneWidget);
        expect(find.text('Category: none'), findsOneWidget);

        Future<void> tapButton(String label) async {
          final finder = find.text(label);
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pump();
        }

        // 7. Trigger custom application error (captured without full-screen).
        await tapButton('7. Custom App Error');
        expect(find.text('Category: custom'), findsOneWidget);
        expect(find.text('Error Screen Displayed: No'), findsOneWidget);

        // 8. Trigger simulated network error (504 -> server).
        await tapButton('8. Simulated Network Error');
        expect(find.text('Category: server'), findsOneWidget);
        expect(find.text('Error Screen Displayed: Yes'), findsOneWidget);
        expect(find.byType(DefaultErrorScreen), findsOneWidget);

        await tester.tap(find.text('Try Again'));
        await tester.pump();
        expect(find.byType(DefaultErrorScreen), findsNothing);

        // 2. Local widget build fallback keeps home screen alive.
        await tapButton('2. Widget Build Exception');
        await tester.pump();
        expect(find.byType(DefaultWidgetErrorFallback), findsOneWidget);
        expect(find.text('Category: widgetBuild'), findsOneWidget);

        // 9. Exception inside fallback screen falls back safely to DefaultErrorScreen.
        await tapButton('9. Fallback Screen Recursion Test');
        await tester.pump();
        expect(find.byType(DefaultErrorScreen), findsOneWidget);
        expect(find.text('Something went wrong'), findsOneWidget);
      } finally {
        FlutterErrorGuard.dispose();
        FlutterError.onError = originalOnError;
      }
    },
  );
}
