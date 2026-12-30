import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/ai_agent_theme.dart';
import '../../../shared/widgets/smart_share_export_sheet.dart';
import '../../legal/widgets/cloud_ai_consent_dialog.dart';
import '../../preview/screens/image_editor_screen.dart';
import '../models/chatbot_models.dart';
import '../providers/ai_assistant_provider.dart';
import 'ai_chat_screen.dart';

/// Screen 5: Image Upload / Camera / Gallery.
class ChatbotImageUploadScreen extends StatefulWidget {
  const ChatbotImageUploadScreen({super.key});

  @override
  State<ChatbotImageUploadScreen> createState() =>
      _ChatbotImageUploadScreenState();
}

class _ChatbotImageUploadScreenState extends State<ChatbotImageUploadScreen> {
  final ImagePicker _picker = ImagePicker();
  String? _statusMessage;

  Future<void> _pickFromGallery() async {
    try {
      final files = await _picker.pickMultiImage(imageQuality: 92);
      if (files.isEmpty || !mounted) return;
      final provider = context.read<AiAssistantProvider>();
      final paths = files
          .map((f) => f.path)
          .where((e) => e.isNotEmpty)
          .toList();
      provider.attachImages(paths);
      for (final f in files) {
        final file = File(f.path);
        final size = await file.exists() ? await file.length() : 0;
        await provider.recordImage(
          ChatbotImageRecord(
            id: 'gal_${DateTime.now().millisecondsSinceEpoch}_${f.name}',
            filePath: f.path,
            fileName: f.name,
            source: ChatbotImageSource.gallery,
            sizeBytes: size,
            createdAt: DateTime.now(),
          ),
        );
      }
      if (!mounted) return;
      setState(() => _statusMessage = 'Selected ${paths.length} image(s).');
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Could not open gallery: $e');
    }
  }

  Future<void> _captureFromCamera() async {
    try {
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (photo == null || !mounted) return;
      final provider = context.read<AiAssistantProvider>();
      provider.attachImages([photo.path]);
      final file = File(photo.path);
      final size = await file.exists() ? await file.length() : 0;
      await provider.recordImage(
        ChatbotImageRecord(
          id: 'cam_${DateTime.now().millisecondsSinceEpoch}',
          filePath: photo.path,
          fileName: photo.name,
          source: ChatbotImageSource.camera,
          sizeBytes: size,
          createdAt: DateTime.now(),
        ),
      );
      if (!mounted) return;
      setState(() => _statusMessage = 'Captured ${photo.name}.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Camera unavailable: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AiAssistantProvider>(
      builder: (context, provider, _) {
        final images = provider.attachedImagePaths;
        return Scaffold(
          backgroundColor: AiAgentTheme.backgroundLight,
          appBar: AppBar(
            backgroundColor: AiAgentTheme.black,
            foregroundColor: Colors.white,
            title: const Text('Image Upload & Capture'),
            actions: [
              if (images.isNotEmpty)
                TextButton(
                  onPressed: provider.clearAttachedImages,
                  child: const Text(
                    'Clear',
                    style: TextStyle(color: AiAgentTheme.neonGreen),
                  ),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _pickFromGallery,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AiAgentTheme.deepGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Gallery'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _captureFromCamera,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AiAgentTheme.black,
                        foregroundColor: AiAgentTheme.neonGreen,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Camera'),
                    ),
                  ),
                ],
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMessage!,
                  style: const TextStyle(color: Colors.black87, fontSize: 13),
                ),
              ],
              const SizedBox(height: 16),
              if (images.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AiAgentTheme.borderLight),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 44,
                        color: AiAgentTheme.deepGreen,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'No images selected yet',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Pick up to 5 images from gallery or camera to run OCR, edit, or analyze with AI.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54, fontSize: 13),
                      ),
                    ],
                  ),
                )
              else ...[
                Text(
                  'Selected Images (${images.length}/5)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 10),
                ...images.map((path) {
                  final file = File(path);
                  final name = file.uri.pathSegments.isNotEmpty
                      ? file.uri.pathSegments.last
                      : path;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: file.existsSync()
                                  ? Image.file(
                                      file,
                                      width: 56,
                                      height: 56,
                                      fit: BoxFit.cover,
                                    )
                                  : const Icon(Icons.broken_image, size: 40),
                            ),
                            title: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              path,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () =>
                                  provider.removeAttachedImage(path),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        ChatbotImageOcrScreen(imageFile: file),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.document_scanner_outlined,
                                  size: 16,
                                ),
                                label: const Text('OCR Text'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ImageEditorScreen(
                                      imageFile: file,
                                      title: name,
                                    ),
                                  ),
                                ),
                                icon: const Icon(Icons.edit_outlined, size: 16),
                                label: const Text('Edit'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatbotImagePreviewScreen(
                                      imageFile: file,
                                      title: name,
                                    ),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.fullscreen_rounded,
                                  size: 16,
                                ),
                                label: const Text('Preview'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Screen 6: Image Analysis with OCR.
class ChatbotImageOcrScreen extends StatefulWidget {
  final File imageFile;
  final ChatbotImageSource source;

  const ChatbotImageOcrScreen({
    super.key,
    required this.imageFile,
    this.source = ChatbotImageSource.gallery,
  });

  @override
  State<ChatbotImageOcrScreen> createState() => _ChatbotImageOcrScreenState();
}

class _ChatbotImageOcrScreenState extends State<ChatbotImageOcrScreen> {
  final TextEditingController _questionController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AiAssistantProvider>().analyzeImageOcr(
          widget.imageFile,
          source: widget.source,
        );
      }
    });
  }

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  void _sendOcrTextToChat(String ocrText, {String? prefixPrompt}) {
    final prompt = prefixPrompt != null
        ? '$prefixPrompt\n\nExtracted OCR Text:\n$ocrText'
        : ocrText;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AiChatScreen(initialPrompt: prompt)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fileName = widget.imageFile.uri.pathSegments.isNotEmpty
        ? widget.imageFile.uri.pathSegments.last
        : 'image';
    return Consumer<AiAssistantProvider>(
      builder: (context, provider, _) {
        final text = provider.lastOcrText ?? '';
        return Scaffold(
          backgroundColor: AiAgentTheme.backgroundLight,
          appBar: AppBar(
            backgroundColor: AiAgentTheme.black,
            foregroundColor: Colors.white,
            title: const Text('Image OCR Analysis'),
            actions: [
              IconButton(
                tooltip: 'Re-run OCR',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: provider.isRunningOcr
                    ? null
                    : () => provider.analyzeImageOcr(
                        widget.imageFile,
                        source: widget.source,
                      ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: widget.imageFile.existsSync()
                    ? Image.file(
                        widget.imageFile,
                        height: 200,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        height: 160,
                        color: Colors.black12,
                        alignment: Alignment.center,
                        child: Text(fileName),
                      ),
              ),
              const SizedBox(height: 14),
              if (provider.isRunningOcr)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Extracting text from image...'),
                      ],
                    ),
                  ),
                )
              else if (provider.lastOcrError != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(
                    'OCR failed: ${provider.lastOcrError}',
                    style: TextStyle(color: Colors.red.shade900),
                  ),
                )
              else ...[
                const Text(
                  'Extracted Text',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AiAgentTheme.borderLight),
                  ),
                  child: SelectableText(
                    text.isEmpty
                        ? 'No readable text was detected in this image.'
                        : text,
                    style: const TextStyle(height: 1.45),
                  ),
                ),
                if (text.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: text));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Extracted text copied'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copy Text'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _sendOcrTextToChat(
                          text,
                          prefixPrompt:
                              'Summarize and structure the following OCR text:',
                        ),
                        icon: const Icon(Icons.auto_awesome, size: 16),
                        label: const Text('Summarize with AI'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _questionController,
                    decoration: InputDecoration(
                      labelText: 'Ask AI about this extracted text',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.send_rounded),
                        onPressed: () {
                          final q = _questionController.text.trim();
                          _sendOcrTextToChat(
                            text,
                            prefixPrompt: q.isEmpty
                                ? 'Analyze this extracted text:'
                                : q,
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Screen 8: AI Image Generation.
class ChatbotImageGenerationScreen extends StatefulWidget {
  const ChatbotImageGenerationScreen({super.key});

  @override
  State<ChatbotImageGenerationScreen> createState() =>
      _ChatbotImageGenerationScreenState();
}

class _ChatbotImageGenerationScreenState
    extends State<ChatbotImageGenerationScreen> {
  final TextEditingController _promptController = TextEditingController();
  String _selectedStyle = 'Realistic';
  String _selectedAspect = '1:1';

  static const _styles = ['Realistic', 'Illustration', 'Technical', 'Minimal'];
  static const _ratios = ['1:1', '16:9', '9:16'];

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final provider = context.read<AiAssistantProvider>();
    if (!provider.isLocalAi) {
      final consented = await CloudAiConsentDialog.show(
        context,
        documentTitle: 'AI Image Generation Prompt',
      );
      if (!consented || !mounted) return;
    }

    final result = await provider.generateAiImage(
      prompt: _promptController.text,
      style: _selectedStyle,
      aspectRatio: _selectedAspect,
    );
    if (!mounted || result == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatbotGeneratedResultsScreen(result: result),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AiAssistantProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          backgroundColor: AiAgentTheme.backgroundLight,
          appBar: AppBar(
            backgroundColor: AiAgentTheme.black,
            foregroundColor: Colors.white,
            title: const Text('AI Image Generation'),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _promptController,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: 'Describe the image you want to generate',
                  hintText: 'e.g., Clean emerald and black architectural workspace diagram',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Style Preset',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _styles
                    .map(
                      (s) => ChoiceChip(
                        label: Text(s),
                        selected: _selectedStyle == s,
                        onSelected: (_) => setState(() => _selectedStyle = s),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 16),
              const Text(
                'Aspect Ratio',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _ratios
                    .map(
                      (r) => ChoiceChip(
                        label: Text(r),
                        selected: _selectedAspect == r,
                        onSelected: (_) => setState(() => _selectedAspect = r),
                      ),
                    )
                    .toList(),
              ),
              if (provider.imageGenerationError != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.error_outline, color: Colors.red.shade700),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          provider.imageGenerationError!,
                          style: TextStyle(color: Colors.red.shade900),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: provider.isGeneratingImage ? null : _generate,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AiAgentTheme.deepGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: provider.isGeneratingImage
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  provider.isGeneratingImage
                      ? 'Generating Image...'
                      : 'Generate Image',
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Screen 9: Generated Image Results.
class ChatbotGeneratedResultsScreen extends StatelessWidget {
  final ChatbotGeneratedImageResult result;

  const ChatbotGeneratedResultsScreen({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final file = File(result.filePath);
    return Scaffold(
      backgroundColor: AiAgentTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AiAgentTheme.black,
        foregroundColor: Colors.white,
        title: const Text('Generated Image Result'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(result.imageBytes, fit: BoxFit.contain),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AiAgentTheme.borderLight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.prompt,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Style: ${result.style} • Ratio: ${result.aspectRatio} • Provider: ${result.providerName}',
                  style: const TextStyle(color: Colors.black54, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatbotImagePreviewScreen(
                      imageFile: file,
                      title: 'Generated Image',
                    ),
                  ),
                ),
                icon: const Icon(Icons.fullscreen_rounded),
                label: const Text('Full Preview'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ImageEditorScreen(
                      imageFile: file,
                      title: 'Edit Generated Image',
                    ),
                  ),
                ),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit'),
              ),
              OutlinedButton.icon(
                onPressed: () => SmartShareExportSheet.show(
                  context,
                  file: file,
                  title: file.uri.pathSegments.isNotEmpty
                      ? file.uri.pathSegments.last
                      : 'generated.png',
                ),
                icon: const Icon(Icons.share_outlined),
                label: const Text('Share / Export'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Screen 10: Full Image Preview and Actions.
class ChatbotImagePreviewScreen extends StatelessWidget {
  final File imageFile;
  final String title;

  const ChatbotImagePreviewScreen({
    super.key,
    required this.imageFile,
    required this.title,
  });

  Future<void> _saveCopyToVault(BuildContext context) async {
    if (!await imageFile.exists()) return;
    final dir = await getApplicationDocumentsDirectory();
    final vaultDir = Directory('${dir.path}/local_vault');
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }
    final name = imageFile.uri.pathSegments.isNotEmpty
        ? imageFile.uri.pathSegments.last
        : 'image.png';
    final target = File('${vaultDir.path}/$name');
    await imageFile.copy(target.path);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Saved to Local Vault: $name')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AiAgentTheme.black,
      appBar: AppBar(
        backgroundColor: AiAgentTheme.black,
        foregroundColor: Colors.white,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Center(
        child: imageFile.existsSync()
            ? InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: Image.file(imageFile),
              )
            : const Text(
                'Image file not found on device.',
                style: TextStyle(color: Colors.white70),
              ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          color: AiAgentTheme.darkSurface,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatbotImageOcrScreen(imageFile: imageFile),
                  ),
                ),
                icon: const Icon(
                  Icons.document_scanner_outlined,
                  color: AiAgentTheme.neonGreen,
                ),
                label: const Text('OCR', style: TextStyle(color: Colors.white)),
              ),
              TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        ImageEditorScreen(imageFile: imageFile, title: title),
                  ),
                ),
                icon: const Icon(
                  Icons.edit_outlined,
                  color: AiAgentTheme.neonGreen,
                ),
                label: const Text(
                  'Edit',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              TextButton.icon(
                onPressed: () => _saveCopyToVault(context),
                icon: const Icon(
                  Icons.save_alt_rounded,
                  color: AiAgentTheme.neonGreen,
                ),
                label: const Text(
                  'Save',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              TextButton.icon(
                onPressed: () => SmartShareExportSheet.show(
                  context,
                  file: imageFile,
                  title: title,
                ),
                icon: const Icon(
                  Icons.share_outlined,
                  color: AiAgentTheme.neonGreen,
                ),
                label: const Text(
                  'Share',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Screen 11: Image History Library.
class ChatbotImageHistoryScreen extends StatefulWidget {
  const ChatbotImageHistoryScreen({super.key});

  @override
  State<ChatbotImageHistoryScreen> createState() =>
      _ChatbotImageHistoryScreenState();
}

class _ChatbotImageHistoryScreenState extends State<ChatbotImageHistoryScreen> {
  ChatbotImageSource? _filterSource;

  @override
  Widget build(BuildContext context) {
    return Consumer<AiAssistantProvider>(
      builder: (context, provider, _) {
        final items = _filterSource == null
            ? provider.imageHistory
            : provider.imageHistory
                  .where((r) => r.source == _filterSource)
                  .toList();

        return Scaffold(
          backgroundColor: AiAgentTheme.backgroundLight,
          appBar: AppBar(
            backgroundColor: AiAgentTheme.black,
            foregroundColor: Colors.white,
            title: const Text('Image History Library'),
          ),
          body: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _filterSource == null,
                      onSelected: (_) => setState(() => _filterSource = null),
                    ),
                    const SizedBox(width: 8),
                    ...ChatbotImageSource.values.map(
                      (src) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(src.name.toUpperCase()),
                          selected: _filterSource == src,
                          onSelected: (_) =>
                              setState(() => _filterSource = src),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const Center(
                        child: Text(
                          'No saved images in your library yet.',
                          style: TextStyle(color: Colors.black54),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final file = File(item.filePath);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: file.existsSync()
                                    ? Image.file(
                                        file,
                                        width: 52,
                                        height: 52,
                                        fit: BoxFit.cover,
                                      )
                                    : const Icon(
                                        Icons.image_outlined,
                                        size: 36,
                                      ),
                              ),
                              title: Text(
                                item.fileName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                item.ocrText != null && item.ocrText!.isNotEmpty
                                    ? 'OCR: ${item.ocrText}'
                                    : (item.prompt ?? item.source.name),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () =>
                                    provider.deleteImageRecord(item.id),
                              ),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatbotImagePreviewScreen(
                                    imageFile: file,
                                    title: item.fileName,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
