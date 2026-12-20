import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../../../core/services/tool_activity_tracker.dart';
import '../models/ocr_models.dart';
import 'intelligent_ocr_engine.dart';
import 'language_detection_service.dart';

/// On-device OCR text extraction and intelligent PDF recognition system.
class OcrService {
  static final Map<TextRecognitionScript, TextRecognizer> _recognizers = {};

  static TextRecognizer _recognizerFor(TextRecognitionScript script) {
    return _recognizers.putIfAbsent(
      script,
      () => TextRecognizer(script: script),
    );
  }

  static TextRecognitionScript _scriptFor(OcrLanguage language) {
    switch (language.script) {
      case 'devanagari':
        return TextRecognitionScript.devanagiri;
      case 'chinese':
        return TextRecognitionScript.chinese;
      case 'japanese':
        return TextRecognitionScript.japanese;
      case 'korean':
        return TextRecognitionScript.korean;
      default:
        return TextRecognitionScript.latin;
    }
  }

  static Future<void> _validateImage(
    File imageFile, {
    required OcrLanguage language,
  }) async {
    if (!await imageFile.exists()) {
      throw const ImageOcrException(
        'The selected image is no longer available. Choose it again and retry.',
      );
    }
    if (await imageFile.length() == 0) {
      throw const ImageOcrException(
        'The selected image is empty or unreadable. Choose another image.',
      );
    }
    if (!language.hasOnDeviceModel) {
      throw ImageOcrException(
        'On-device OCR for ${language.name} is not available in Google ML Kit. '
        'The image was not uploaded; choose English/Latin text or another '
        'supported script.',
      );
    }
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      throw const ImageOcrException(
        'On-device image OCR is available on Android and iOS only.',
      );
    }
  }

  static Future<RecognizedText> _recognizeImage(
    File imageFile, {
    required OcrLanguage language,
  }) async {
    await _validateImage(imageFile, language: language);
    try {
      final inputImage = InputImage.fromFile(imageFile);
      return await _recognizerFor(_scriptFor(language))
          .processImage(inputImage);
    } on ImageOcrException {
      rethrow;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[OcrService] On-device image recognition failed: $e');
      }
      throw const ImageOcrException(
        'On-device OCR could not read this image. Check that it is a valid, '
        'clear image and that the device OCR model is available, then retry.',
      );
    }
  }

  /// Extracts full text from an image locally; image bytes are never sent to AI.
  static Future<String> extractTextFromImage(
    File imageFile, {
    OcrLanguage language = OcrLanguage.english,
  }) async {
    final recognizedText = await _recognizeImage(imageFile, language: language);
    return recognizedText.text.trim();
  }

  /// Extracts structured blocks of text with lines and confidence.
  static Future<List<String>> extractParagraphs(
    File imageFile, {
    OcrLanguage language = OcrLanguage.english,
  }) async {
    final recognizedText = await _recognizeImage(imageFile, language: language);
    return recognizedText.blocks
        .map((block) => block.text.trim())
        .where((text) => text.isNotEmpty)
        .toList();
  }

  /// Analyzes a PDF document for scan density, rotation, quality, and recommendations.
  static Future<DocumentAnalysisResult> analyzeDocument(File pdfFile) {
    return IntelligentOcrEngine.analyzeDocument(pdfFile);
  }

  /// Automatically detects single or mixed languages from a PDF document.
  static Future<LanguageDetectionResult> autoDetectLanguage(File pdfFile) {
    return IntelligentOcrEngine.autoDetectLanguage(pdfFile);
  }

  /// Detects languages directly from text samples.
  static LanguageDetectionResult detectFromText(String sample) {
    return LanguageDetectionService.detectFromText(sample);
  }

  /// Executes full OCR processing and produces real searchable PDF, TXT, and DOCX files.
  static Future<OcrProcessingResult> processOcr({
    required File pdfFile,
    required OcrMode mode,
    required List<OcrLanguage> languages,
    required OcrAdvancedOptions options,
    Function(OcrStage stage, double progress, int currentPage, int totalPages)?
    onProgress,
  }) {
    return ToolActivityTracker.trackOperation(
      toolId: 'ocr-pdf',
      toolName: 'OCR PDF',
      metadata: {
        'mode': mode.name,
        'languages': languages.map((l) => l.name).toList(),
      },
      action: () => IntelligentOcrEngine.processOcr(
        pdfFile: pdfFile,
        mode: mode,
        languages: languages,
        options: options,
        onProgress: onProgress,
      ),
    );
  }

  /// Disposes underlying ML Kit resources when no longer needed.
  static void dispose() {
    for (final recognizer in _recognizers.values) {
      unawaited(recognizer.close());
    }
    _recognizers.clear();
  }
}

class ImageOcrException implements Exception {
  final String message;

  const ImageOcrException(this.message);

  @override
  String toString() => message;
}
