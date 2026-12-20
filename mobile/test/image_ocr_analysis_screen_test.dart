import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vertexdoxs/features/ai_assistant/screens/image_ocr_analysis_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows a retryable error when the selected image is missing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: ImageOcrAnalysisScreen(imagePath: '/missing/ocr-image.png'),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Retry OCR'),
      200,
      scrollable: find.byType(Scrollable),
    );

    expect(find.text('Retry OCR'), findsOneWidget);
    expect(find.textContaining('no longer available'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disables cloud summarization when OCR finds no text', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: ImageOcrAnalysisScreen(imagePath: '/missing/ocr-image.png'),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();

    final summarizeButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Summarize'),
    );
    expect(summarizeButton.onPressed, isNull);
    expect(find.textContaining('is not sent to cloud AI'), findsOneWidget);
  });
}
