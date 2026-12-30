import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/chatbot_models.dart';

/// User-scoped local persistence for Chatbot prompts, image history, and
/// conversation metadata. Never uploads private files to cloud storage.
class ChatbotStorageService {
  static String _scope(String? userId) {
    final trimmed = userId?.trim() ?? '';
    return trimmed.isEmpty ? 'guest' : trimmed;
  }

  static String _promptsKey(String? userId) =>
      'chatbot_prompts_${_scope(userId)}';
  static String _imagesKey(String? userId) =>
      'chatbot_images_${_scope(userId)}';
  static String _titlesKey(String? userId) =>
      'chatbot_conv_titles_${_scope(userId)}';

  static List<ChatbotPromptItem> defaultPrompts() {
    final now = DateTime(2026, 12, 1);
    return [
      ChatbotPromptItem(
        id: 'default_summarize',
        title: 'Summarize Document',
        prompt: 'Summarize the key points, decisions, and action items in this document.',
        category: 'Documents',
        isFavorite: true,
        createdAt: now,
      ),
      ChatbotPromptItem(
        id: 'default_ocr_extract',
        title: 'Extract Structured Fields',
        prompt: 'Extract names, dates, totals, and reference numbers from this text clearly.',
        category: 'Images',
        isFavorite: true,
        createdAt: now,
      ),
      ChatbotPromptItem(
        id: 'default_translate_tamil',
        title: 'Translate to Tamil',
        prompt: 'Translate the following content accurately into Tamil.',
        category: 'Translation',
        isFavorite: false,
        createdAt: now,
      ),
      ChatbotPromptItem(
        id: 'default_action_items',
        title: 'Create Action Checklist',
        prompt: 'Turn this document into a prioritized checklist with owners and deadlines.',
        category: 'Summary',
        isFavorite: false,
        createdAt: now,
      ),
    ];
  }

  static Future<List<ChatbotPromptItem>> loadPrompts(String? userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_promptsKey(userId));
    if (raw == null || raw.isEmpty) {
      final seeded = defaultPrompts();
      await savePrompts(userId, seeded);
      return seeded;
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ChatbotPromptItem.fromJson)
          .toList();
    } catch (_) {
      return defaultPrompts();
    }
  }

  static Future<void> savePrompts(
    String? userId,
    List<ChatbotPromptItem> prompts,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _promptsKey(userId),
      jsonEncode(prompts.map((p) => p.toJson()).toList()),
    );
  }

  static Future<List<ChatbotImageRecord>> loadImageHistory(
    String? userId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_imagesKey(userId));
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ChatbotImageRecord.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveImageHistory(
    String? userId,
    List<ChatbotImageRecord> records,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _imagesKey(userId),
      jsonEncode(records.map((r) => r.toJson()).toList()),
    );
  }

  static Future<Map<String, String>> loadCustomTitles(String? userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_titlesKey(userId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveCustomTitles(
    String? userId,
    Map<String, String> titles,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_titlesKey(userId), jsonEncode(titles));
  }

  static Future<void> clearAllForUser(String? userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_promptsKey(userId));
    await prefs.remove(_imagesKey(userId));
    await prefs.remove(_titlesKey(userId));
  }
}
