import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vertexdoxs/features/ai_assistant/models/ai_conversation_model.dart';
import 'package:vertexdoxs/features/ai_assistant/models/chatbot_models.dart';
import 'package:vertexdoxs/features/ai_assistant/providers/ai_assistant_provider.dart';
import 'package:vertexdoxs/features/ai_assistant/screens/chatbot_document_chat_screen.dart';
import 'package:vertexdoxs/features/ai_assistant/screens/chatbot_image_screens.dart';
import 'package:vertexdoxs/features/ai_assistant/screens/chatbot_management_screens.dart';
import 'package:vertexdoxs/features/ai_assistant/screens/vertex_ai_dashboard_screen.dart';
import 'package:vertexdoxs/features/ai_assistant/services/chatbot_storage_service.dart';

class _TestChatbotProvider extends AiAssistantProvider {
  List<AiConversationModel> _fakeConversations = [];

  void seedConversations(List<AiConversationModel> items) {
    _fakeConversations = items;
    notifyListeners();
  }

  @override
  List<AiConversationModel> get conversations => _fakeConversations;

  @override
  List<AiConversationModel> searchConversations(
    String query, {
    String filter = 'all',
  }) {
    final q = query.trim().toLowerCase();
    return _fakeConversations.where((conv) {
      if (filter == 'documents' &&
          conv.documentId == null &&
          (conv.documentTitle == null || conv.documentTitle!.isEmpty)) {
        return false;
      }
      if (filter == 'images') {
        final t = displayTitleFor(conv).toLowerCase();
        if (!t.contains('image') && !t.contains('ocr')) return false;
      }
      if (q.isEmpty) return true;
      return displayTitleFor(conv).toLowerCase().contains(q) ||
          (conv.documentTitle ?? '').toLowerCase().contains(q);
    }).toList();
  }

  @override
  Future<void> loadConversations() async {}

  @override
  Future<void> loadUsage() async {}
}

Widget _wrapWithProvider(_TestChatbotProvider provider, Widget child) {
  return ChangeNotifierProvider<AiAssistantProvider>.value(
    value: provider,
    child: MaterialApp(home: child),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ChatbotStorageService user isolation', () {
    test(
      'isolates prompts, image history, and custom titles per user',
      () async {
        await ChatbotStorageService.savePrompts('user_a', [
          ChatbotPromptItem(
            id: 'p1',
            title: 'User A Prompt',
            prompt: 'Summarize A',
            createdAt: DateTime(2026, 12, 1),
          ),
        ]);
        await ChatbotStorageService.saveImageHistory('user_a', [
          ChatbotImageRecord(
            id: 'img_1',
            filePath: '/tmp/a.png',
            fileName: 'a.png',
            source: ChatbotImageSource.gallery,
            createdAt: DateTime(2026, 12, 1),
          ),
        ]);
        await ChatbotStorageService.saveCustomTitles('user_a', {
          'c1': 'Title A',
        });

        final promptsA = await ChatbotStorageService.loadPrompts('user_a');
        final promptsB = await ChatbotStorageService.loadPrompts('user_b');
        final imagesA = await ChatbotStorageService.loadImageHistory('user_a');
        final imagesB = await ChatbotStorageService.loadImageHistory('user_b');
        final titlesA = await ChatbotStorageService.loadCustomTitles('user_a');
        final titlesB = await ChatbotStorageService.loadCustomTitles('user_b');

        expect(promptsA.any((p) => p.title == 'User A Prompt'), isTrue);
        expect(promptsB.any((p) => p.title == 'User A Prompt'), isFalse);
        expect(imagesA.length, 1);
        expect(imagesB, isEmpty);
        expect(titlesA['c1'], 'Title A');
        expect(titlesB, isEmpty);

        await ChatbotStorageService.clearAllForUser('user_a');
        expect(await ChatbotStorageService.loadImageHistory('user_a'), isEmpty);
      },
    );
  });

  group('AiAssistantProvider chatbot state', () {
    test(
      'manages attached images, prompts, and honest image gen validation',
      () async {
        final provider = _TestChatbotProvider();
        await provider.setActiveUserId('u_100');

        provider.attachImages(['/tmp/1.jpg', '/tmp/1.jpg', '/tmp/2.jpg']);
        expect(provider.attachedImagePaths, ['/tmp/1.jpg', '/tmp/2.jpg']);
        provider.removeAttachedImage('/tmp/1.jpg');
        expect(provider.attachedImagePaths, ['/tmp/2.jpg']);
        provider.clearAttachedImages();
        expect(provider.attachedImagePaths, isEmpty);

        final initialCount = provider.savedPrompts.length;
        await provider.addPrompt(
          title: 'Legal Check',
          prompt: 'Check clauses',
          category: 'Documents',
          isFavorite: true,
        );
        expect(provider.savedPrompts.length, initialCount + 1);
        final addedId = provider.savedPrompts.first.id;
        await provider.togglePromptFavorite(addedId);
        expect(provider.savedPrompts.first.isFavorite, isFalse);
        await provider.deletePrompt(addedId);
        expect(provider.savedPrompts.length, initialCount);

        final emptyResult = await provider.generateAiImage(prompt: '   ');
        expect(emptyResult, isNull);
        expect(provider.imageGenerationError, isNotNull);
      },
    );
  });

  group('Chatbot 14-Screen UI widgets', () {
    testWidgets('renders Document Analysis Chat screen cleanly', (
      tester,
    ) async {
      final provider = _TestChatbotProvider();
      await tester.pumpWidget(
        _wrapWithProvider(provider, const ChatbotDocumentChatScreen()),
      );
      expect(find.text('Document Analysis Chat'), findsOneWidget);
      expect(find.text('Select Document'), findsOneWidget);
      expect(find.text('Summarize Document'), findsOneWidget);
    });

    testWidgets('renders Image Upload, Generation, and History screens', (
      tester,
    ) async {
      final provider = _TestChatbotProvider();
      await provider.setActiveUserId('u_ui');

      await tester.pumpWidget(
        _wrapWithProvider(provider, const ChatbotImageUploadScreen()),
      );
      expect(find.text('Image Upload & Capture'), findsOneWidget);
      expect(find.text('Gallery'), findsOneWidget);
      expect(find.text('Camera'), findsOneWidget);

      await tester.pumpWidget(
        _wrapWithProvider(provider, const ChatbotImageGenerationScreen()),
      );
      expect(find.text('AI Image Generation'), findsOneWidget);
      expect(find.text('Generate Image'), findsOneWidget);

      await tester.pumpWidget(
        _wrapWithProvider(provider, const ChatbotImageHistoryScreen()),
      );
      expect(find.text('Image History Library'), findsOneWidget);
    });

    testWidgets('renders Chat History, Saved Prompts, and Settings & Privacy', (
      tester,
    ) async {
      final provider = _TestChatbotProvider();
      await provider.setActiveUserId('u_mgmt');
      provider.seedConversations([
        AiConversationModel(
          id: 'c1',
          title: 'Contract Review',
          documentId: 'd1',
          documentTitle: 'contract.pdf',
          createdAt: DateTime(2026, 12, 1),
          updatedAt: DateTime(2026, 12, 1),
        ),
        AiConversationModel(
          id: 'c2',
          title: 'OCR Image Scan',
          createdAt: DateTime(2026, 12, 1),
          updatedAt: DateTime(2026, 12, 1),
        ),
      ]);

      await tester.pumpWidget(
        _wrapWithProvider(provider, const ChatbotHistoryScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Contract Review'), findsOneWidget);
      expect(find.text('OCR Image Scan'), findsOneWidget);

      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      expect(find.text('Contract Review'), findsOneWidget);
      expect(find.text('OCR Image Scan'), findsNothing);

      await tester.pumpWidget(
        _wrapWithProvider(provider, const ChatbotSavedPromptsScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saved Prompts & Favorites'), findsOneWidget);
      expect(find.text('Summarize Document'), findsOneWidget);

      await tester.pumpWidget(
        _wrapWithProvider(provider, const ChatbotSettingsPrivacyScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chatbot Settings & Privacy'), findsOneWidget);
      expect(find.text('Clear Local Chatbot Cache'), findsOneWidget);
    });

    testWidgets('Dashboard shows Chatbot Workspace shortcuts', (tester) async {
      final provider = _TestChatbotProvider();
      await tester.pumpWidget(
        _wrapWithProvider(
          provider,
          const VertexAiDashboardScreen(animateHero: false),
        ),
      );
      expect(find.text('Chatbot Workspace'), findsOneWidget);
      expect(find.text('Doc Chat'), findsOneWidget);
      expect(find.text('Image & OCR'), findsOneWidget);
      expect(find.text('Generate Image'), findsOneWidget);
    });

    testWidgets(
      'Image Preview screen shows actions for missing or valid file',
      (tester) async {
        final provider = _TestChatbotProvider();
        await tester.pumpWidget(
          _wrapWithProvider(
            provider,
            ChatbotImagePreviewScreen(
              imageFile: File('/nonexistent/sample.png'),
              title: 'sample.png',
            ),
          ),
        );
        expect(find.text('sample.png'), findsOneWidget);
        expect(find.text('OCR'), findsOneWidget);
        expect(find.text('Edit'), findsOneWidget);
        expect(find.text('Save'), findsOneWidget);
        expect(find.text('Share'), findsOneWidget);
      },
    );
  });
}
