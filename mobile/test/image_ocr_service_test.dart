import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vertexdoxs/features/pdf_intelligence/models/ocr_models.dart';
import 'package:vertexdoxs/features/pdf_intelligence/services/ocr_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('image_ocr_service_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
    OcrService.dispose();
  });

  test('reports a selected image that no longer exists', () async {
    final missingImage = File('${tempDir.path}/missing.png');

    await expectLater(
      OcrService.extractTextFromImage(missingImage),
      throwsA(
        isA<ImageOcrException>().having(
          (error) => error.message,
          'message',
          contains('no longer available'),
        ),
      ),
    );
  });

  test(
    'rejects an empty image instead of reporting a false OCR success',
    () async {
      final emptyImage = File('${tempDir.path}/empty.png');
      await emptyImage.writeAsBytes(const <int>[]);

      await expectLater(
        OcrService.extractTextFromImage(emptyImage),
        throwsA(
          isA<ImageOcrException>().having(
            (error) => error.message,
            'message',
            contains('empty or unreadable'),
          ),
        ),
      );
    },
  );

  test(
    'explicitly reports that scanned Tamil is unsupported offline',
    () async {
      final image = File('${tempDir.path}/image.png');
      await image.writeAsBytes(const <int>[0x01]);

      await expectLater(
        OcrService.extractTextFromImage(image, language: OcrLanguage.tamil),
        throwsA(
          isA<ImageOcrException>().having(
            (error) => error.message,
            'message',
            allOf(contains('Tamil'), contains('not available')),
          ),
        ),
      );
    },
  );
}
