import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vertexdoxs/features/ai_assistant/models/ai_message_model.dart';
import 'package:vertexdoxs/features/ai_assistant/providers/ai_assistant_provider.dart';
import 'package:vertexdoxs/features/ai_assistant/screens/ai_chat_screen.dart';
import 'package:vertexdoxs/features/ai_assistant/services/ollama_api_service.dart';
import 'package:vertexdoxs/features/ai_assistant/widgets/chat_bubble.dart';
import 'package:vertexdoxs/features/auth/providers/auth_provider.dart';
import 'package:vertexdoxs/features/documents/providers/document_provider.dart';
import 'package:vertexdoxs/features/subscription/providers/subscription_provider.dart';

class MockAiAssistantProvider extends AiAssistantProvider {
  @override
  Future<void> loadConversations() async {}

  @override
  Future<void> loadUsage() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('VertexAI Provider Unit Tests', () {
    test('provider choices use the VertexAI service and cloud status', () {
      expect(AiProviderType.ollama.displayName, 'VertexAI');
      expect(AiProviderType.ollama.isLocal, isFalse);

      expect(AiProviderType.gemini.displayName, 'VertexAI');
      expect(AiProviderType.gemini.isLocal, isFalse);

      expect(AiProviderType.openai.displayName, 'VertexAI');
      expect(AiProviderType.openai.isLocal, isFalse);
    });

    test('AiMessageModel supports thinking, toolCall, convertedFilePath and isStreaming', () {
      final msg = AiMessageModel(
        id: 'msg-ollama-1',
        conversationId: 'conv-ollama',
        sender: 'ASSISTANT',
        content: 'Here is your converted Word document.',
        thinking: '1. User asked for PDF to Word.\n2. Checking attachment.\n3. Calling pdf_to_word.',
        toolCall: {
          'toolId': 'pdf_to_word',
          'label': 'Convert PDF to Word (DOCX)',
          'requiresFile': true,
        },
        convertedFilePath: '/vault/sample.docx',
        isStreaming: false,
        modelName: 'qwen3:1.7b',
        createdAt: DateTime.now(),
      );

      expect(msg.isAssistant, isTrue);
      expect(msg.thinking, contains('pdf_to_word'));
      expect(msg.toolCall?['toolId'], 'pdf_to_word');
      expect(msg.convertedFilePath, '/vault/sample.docx');
      expect(msg.isStreaming, isFalse);

      final streamingCopy = msg.copyWith(
        isStreaming: true,
        content: 'Generating...',
      );
      expect(streamingCopy.isStreaming, isTrue);
      expect(streamingCopy.content, 'Generating...');
      expect(streamingCopy.thinking, msg.thinking);
    });

    test(
      'OllamaStreamEvent data structure correctly represents SSE chunks',
      () {
        final tokenEvent = OllamaStreamEvent(content: 'Hello, ', isDone: false);
        expect(tokenEvent.content, 'Hello, ');
        expect(tokenEvent.isDone, isFalse);

        final thinkingEvent = OllamaStreamEvent(
          thinking: 'Analyzing context...',
          isDone: false,
        );
        expect(thinkingEvent.thinking, 'Analyzing context...');
        expect(thinkingEvent.content, '');

        final doneEvent = OllamaStreamEvent(
          content: 'world!',
          isDone: true,
          tokensUsed: 42,
        );
        expect(doneEvent.isDone, isTrue);
        expect(doneEvent.tokensUsed, 42);

        final errorEvent = OllamaStreamEvent(
          error: 'Connection refused',
          isDone: true,
        );
        expect(errorEvent.error, 'Connection refused');
      },
    );

    test('AiAssistantProvider defaults to Gemini-backed VertexAI without streaming', () {
      final provider = AiAssistantProvider();
      expect(provider.selectedProvider, AiProviderType.gemini);
      expect(provider.activeModelName, 'VertexAI');
      expect(provider.isLocalAi, isFalse);
      expect(provider.useStreaming, isFalse);
      expect(provider.remainingQuota, 20);
      expect(provider.dailyMessageLimit, 20);
    });

    test(
      'AiAssistantProvider switches providers and streaming options smoothly',
      () {
        final provider = AiAssistantProvider();

        provider.setSelectedProvider(AiProviderType.gemini);
        expect(provider.selectedProvider, AiProviderType.gemini);
        expect(provider.activeModelName, 'VertexAI');
        expect(provider.isLocalAi, isFalse);

        provider.setSelectedProvider(AiProviderType.openai);
        expect(provider.selectedProvider, AiProviderType.openai);
        expect(provider.activeModelName, 'VertexAI');
        expect(provider.isLocalAi, isFalse);

        provider.setUseStreaming(false);
        expect(provider.useStreaming, isFalse);

        provider.setSelectedProvider(AiProviderType.ollama);
        expect(provider.selectedProvider, AiProviderType.gemini);
        expect(provider.activeModelName, 'VertexAI');
        expect(provider.isLocalAi, isFalse);
      },
    );
  });

  group('Ollama Chat UI & Conversion Widgets Tests', () {
    testWidgets('ChatBubble displays thinking process expandable tile', (
      tester,
    ) async {
      final messageWithThinking = AiMessageModel(
        id: 'think-msg',
        conversationId: 'c1',
        sender: 'ASSISTANT',
        content: 'I analyzed the financial table on page 4.',
        thinking: 'The user wants quarterly revenue summary.\nScanning row 14 for EBITDA.',
        modelName: 'qwen3:1.7b',
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ChatBubble(message: messageWithThinking)),
        ),
      );

      expect(find.text('Thinking Process'), findsOneWidget);
      expect(find.byIcon(Icons.psychology_outlined), findsOneWidget);
      expect(
        find.text('I analyzed the financial table on page 4.'),
        findsOneWidget,
      );

      // Expand the thinking process
      await tester.tap(find.text('Thinking Process'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Scanning row 14 for EBITDA'), findsOneWidget);
    });

    testWidgets(
      'ChatBubble displays streaming indicator when token generation is active',
      (tester) async {
        final streamingMsg = AiMessageModel(
          id: 'stream-msg',
          conversationId: 'c1',
          sender: 'ASSISTANT',
          content: 'Currently reading your PDF file...',
          isStreaming: true,
          modelName: 'qwen3:1.7b',
          createdAt: DateTime.now(),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ChatBubble(message: streamingMsg)),
          ),
        );

        expect(find.text('Currently reading your PDF file...'), findsOneWidget);
        expect(find.text('Generating...'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      },
    );

    testWidgets(
      'ChatBubble displays Tool Call card with Convert Now action button',
      (tester) async {
        final toolMsg = AiMessageModel(
          id: 'tool-msg',
          conversationId: 'c1',
          sender: 'ASSISTANT',
          content: 'I can convert your document to Word format.',
          toolCall: {
            'toolId': 'pdf_to_word',
            'label': 'Convert PDF to Word (DOCX)',
            'requiresFile': true,
          },
          modelName: 'qwen3:1.7b',
          createdAt: DateTime.now(),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ChangeNotifierProvider<AiAssistantProvider>(
                create: (_) => MockAiAssistantProvider(),
                child: ChatBubble(message: toolMsg),
              ),
            ),
          ),
        );

        expect(find.text('Convert PDF to Word (DOCX)'), findsOneWidget);
        expect(find.text('Convert Now'), findsOneWidget);
        expect(find.byIcon(Icons.build_circle_rounded), findsOneWidget);
      },
    );

    testWidgets(
      'ChatBubble displays Converted File action card with View File and Share buttons',
      (tester) async {
        final tempDir = Directory.systemTemp.createTempSync(
          'converted_file_card_',
        );
        addTearDown(() => tempDir.deleteSync(recursive: true));
        final convertedFile = File(
          '${tempDir.path}${Platform.pathSeparator}converted_report.docx',
        );
        convertedFile.writeAsBytesSync([0x50, 0x4b, 0x03, 0x04]);
        final convertedMsg = AiMessageModel(
          id: 'conv-done-msg',
          conversationId: 'c1',
          sender: 'ASSISTANT',
          content: 'Conversion completed successfully!',
          convertedFilePath: convertedFile.path,
          modelName: 'qwen3:1.7b',
          createdAt: DateTime.now(),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ChatBubble(message: convertedMsg),
              ),
            ),
          ),
        );

        expect(find.text('converted_report.docx'), findsAtLeastNWidgets(1));
        expect(find.text('View File'), findsOneWidget);
        expect(find.text('Share'), findsOneWidget);
      },
    );

    testWidgets('AiChatScreen displays VertexAI status and quota in AppBar', (
      tester,
    ) async {
      final aiProvider = MockAiAssistantProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => DocumentProvider()),
            ChangeNotifierProvider(create: (_) => SubscriptionProvider()),
            ChangeNotifierProvider(create: (_) => AuthProvider()),
            ChangeNotifierProvider<AiAssistantProvider>.value(
              value: aiProvider,
            ),
          ],
          child: const MaterialApp(home: AiChatScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('VertexAI'), findsAtLeastNWidgets(1));
      expect(find.text('20 / 20 left'), findsOneWidget);
    });
  });
}
