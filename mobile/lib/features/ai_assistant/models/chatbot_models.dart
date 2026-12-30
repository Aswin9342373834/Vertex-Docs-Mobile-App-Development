import 'dart:typed_data';

/// Saved prompt or favorite template for JM Vertex Docs Chatbot.
class ChatbotPromptItem {
  final String id;
  final String title;
  final String prompt;
  final String category;
  final bool isFavorite;
  final DateTime createdAt;

  const ChatbotPromptItem({
    required this.id,
    required this.title,
    required this.prompt,
    this.category = 'General',
    this.isFavorite = false,
    required this.createdAt,
  });

  ChatbotPromptItem copyWith({
    String? id,
    String? title,
    String? prompt,
    String? category,
    bool? isFavorite,
    DateTime? createdAt,
  }) {
    return ChatbotPromptItem(
      id: id ?? this.id,
      title: title ?? this.title,
      prompt: prompt ?? this.prompt,
      category: category ?? this.category,
      isFavorite: isFavorite ?? this.isFavorite,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'prompt': prompt,
    'category': category,
    'isFavorite': isFavorite,
    'createdAt': createdAt.toIso8601String(),
  };

  factory ChatbotPromptItem.fromJson(Map<String, dynamic> json) {
    return ChatbotPromptItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Saved Prompt',
      prompt: json['prompt'] as String? ?? '',
      category: json['category'] as String? ?? 'General',
      isFavorite: json['isFavorite'] as bool? ?? false,
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// Source type for persisted chatbot image records.
enum ChatbotImageSource { gallery, camera, edited, generated }

/// Metadata record for images uploaded, captured, OCR-analyzed, edited, or generated.
class ChatbotImageRecord {
  final String id;
  final String filePath;
  final String fileName;
  final ChatbotImageSource source;
  final String? prompt;
  final String? ocrText;
  final int sizeBytes;
  final DateTime createdAt;

  const ChatbotImageRecord({
    required this.id,
    required this.filePath,
    required this.fileName,
    required this.source,
    this.prompt,
    this.ocrText,
    this.sizeBytes = 0,
    required this.createdAt,
  });

  ChatbotImageRecord copyWith({
    String? id,
    String? filePath,
    String? fileName,
    ChatbotImageSource? source,
    String? prompt,
    String? ocrText,
    int? sizeBytes,
    DateTime? createdAt,
  }) {
    return ChatbotImageRecord(
      id: id ?? this.id,
      filePath: filePath ?? this.filePath,
      fileName: fileName ?? this.fileName,
      source: source ?? this.source,
      prompt: prompt ?? this.prompt,
      ocrText: ocrText ?? this.ocrText,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'filePath': filePath,
    'fileName': fileName,
    'source': source.name,
    'prompt': prompt,
    'ocrText': ocrText,
    'sizeBytes': sizeBytes,
    'createdAt': createdAt.toIso8601String(),
  };

  factory ChatbotImageRecord.fromJson(Map<String, dynamic> json) {
    return ChatbotImageRecord(
      id: json['id'] as String? ?? '',
      filePath: json['filePath'] as String? ?? '',
      fileName: json['fileName'] as String? ?? 'image.png',
      source: ChatbotImageSource.values.firstWhere(
        (s) => s.name == json['source'],
        orElse: () => ChatbotImageSource.gallery,
      ),
      prompt: json['prompt'] as String?,
      ocrText: json['ocrText'] as String?,
      sizeBytes: json['sizeBytes'] as int? ?? 0,
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// Result returned from a real backend AI image generation call.
class ChatbotGeneratedImageResult {
  final String prompt;
  final String style;
  final String aspectRatio;
  final Uint8List imageBytes;
  final String filePath;
  final String providerName;
  final DateTime createdAt;

  const ChatbotGeneratedImageResult({
    required this.prompt,
    required this.style,
    required this.aspectRatio,
    required this.imageBytes,
    required this.filePath,
    required this.providerName,
    required this.createdAt,
  });
}
