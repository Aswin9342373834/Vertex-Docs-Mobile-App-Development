import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:vertexdoxs/features/pdf_intelligence/models/ocr_models.dart';
import 'package:vertexdoxs/features/pdf_intelligence/services/ocr_service.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('recognizes known printed English from a real PNG image', (
    tester,
  ) async {
    final imageFile = await _renderTextImage('VERTEX DOCS OCR TEST 9042');
    addTearDown(() async {
      await imageFile.parent.delete(recursive: true);
      OcrService.dispose();
    });

    final extractedText = await OcrService.extractTextFromImage(imageFile);
    final normalizedText = extractedText.toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );

    expect(normalizedText, contains('VERTEXDOCSOCRTEST9042'));
  });

  testWidgets('returns no recognized text for a genuine blank PNG', (
    tester,
  ) async {
    final imageFile = await _renderTextImage('');
    addTearDown(() async {
      await imageFile.parent.delete(recursive: true);
      OcrService.dispose();
    });

    expect(await OcrService.extractTextFromImage(imageFile), isEmpty);
  });

  testWidgets(
    'rejects Tamil image OCR without sending the image to a service',
    (tester) async {
      final imageFile = await _renderTextImage('வணக்கம் VERTEX DOCS');
      addTearDown(() async {
        await imageFile.parent.delete(recursive: true);
        OcrService.dispose();
      });

      await expectLater(
        OcrService.extractTextFromImage(imageFile, language: OcrLanguage.tamil),
        throwsA(
          isA<ImageOcrException>().having(
            (error) => error.message,
            'message',
            contains('not available'),
          ),
        ),
      );
    },
  );
}

Future<File> _renderTextImage(String text) async {
  const width = 1600;
  const height = 300;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(
    recorder,
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
  );
  canvas.drawColor(Colors.white, BlendMode.src);

  if (text.isNotEmpty) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.black,
          fontSize: 84,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width - 80);
    painter.paint(canvas, const Offset(40, 100));
  }

  final image = await recorder.endRecording().toImage(width, height);
  final pngData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (pngData == null) {
    throw StateError('Could not render the OCR test image.');
  }

  final directory = await Directory.systemTemp.createTemp('device_image_ocr_');
  final file = File('${directory.path}/ocr-test.png');
  await file.writeAsBytes(
    Uint8List.view(
      pngData.buffer,
      pngData.offsetInBytes,
      pngData.lengthInBytes,
    ),
  );
  return file;
}
