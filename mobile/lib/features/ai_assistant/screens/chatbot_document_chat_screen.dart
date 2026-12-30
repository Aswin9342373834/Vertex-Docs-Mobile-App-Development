import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/navigation/universal_document_opener.dart';
import '../../../core/theme/ai_agent_theme.dart';
import '../../../shared/widgets/smart_share_export_sheet.dart';
import '../providers/ai_assistant_provider.dart';
import 'ai_chat_screen.dart';

/// Screen 4: Document Analysis Chat (PDF, DOCX, TXT).
class ChatbotDocumentChatScreen extends StatefulWidget {
  final File? initialFile;

  const ChatbotDocumentChatScreen({super.key, this.initialFile});

  @override
  State<ChatbotDocumentChatScreen> createState() =>
      _ChatbotDocumentChatScreenState();
}

class _ChatbotDocumentChatScreenState extends State<ChatbotDocumentChatScreen> {
  File? _selectedFile;
  int _fileSizeBytes = 0;
  final TextEditingController _questionController = TextEditingController();
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    if (widget.initialFile != null) {
      _setFile(widget.initialFile!);
    }
  }

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _setFile(File file) async {
    final size = await file.exists() ? await file.length() : 0;
    if (!mounted) return;
    setState(() {
      _selectedFile = file;
      _fileSizeBytes = size;
      _statusMessage = null;
    });
  }

  Future<void> _pickDocument() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'docx', 'doc', 'txt'],
    );
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || path.isEmpty) return;
    await _setFile(File(path));
  }

  String _basename(String filePath) {
    final parts = filePath.split(RegExp(r'[/\\]'));
    return parts.isEmpty ? filePath : parts.last;
  }

  String _extension(String filePath) {
    final name = _basename(filePath);
    final idx = name.lastIndexOf('.');
    return idx == -1 ? '' : name.substring(idx);
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return '0 KB';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String _mimeForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case '.pdf':
        return 'application/pdf';
      case '.docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case '.doc':
        return 'application/msword';
      default:
        return 'text/plain';
    }
  }

  void _openAnalysisInChat(String prompt) {
    final file = _selectedFile;
    if (file == null) {
      setState(() {
        _statusMessage = 'Please select a PDF, DOCX, or TXT document first.';
      });
      return;
    }

    final fileName = _basename(file.path);
    final ext = _extension(file.path);
    final provider = context.read<AiAssistantProvider>();
    provider.attachDocument(
      title: fileName,
      isLocal: true,
      localPath: file.path,
      sizeBytes: _fileSizeBytes,
      mimeType: _mimeForExtension(ext),
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AiChatScreen(
          initialDocumentTitle: fileName,
          initialIsLocal: true,
          initialLocalPath: file.path,
          initialPrompt: prompt,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final file = _selectedFile;
    final fileName = file != null ? _basename(file.path) : null;
    final ext = file != null
        ? _extension(file.path).replaceFirst('.', '').toUpperCase()
        : '';

    return Scaffold(
      backgroundColor: AiAgentTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AiAgentTheme.black,
        foregroundColor: Colors.white,
        title: const Text('Document Analysis Chat'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AiAgentTheme.heroGradient,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Analyze PDF, DOCX & TXT with AI',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Select a document to summarize, extract key details, or ask contextual questions.',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _pickDocument,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AiAgentTheme.neonGreen,
                    foregroundColor: AiAgentTheme.black,
                  ),
                  icon: const Icon(Icons.upload_file_rounded),
                  label: Text(
                    file == null ? 'Select Document' : 'Change Document',
                  ),
                ),
              ],
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade300),
              ),
              child: Text(
                _statusMessage!,
                style: TextStyle(color: Colors.orange.shade900),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (file != null)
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
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AiAgentTheme.deepGreen,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          ext.isEmpty ? 'DOC' : ext,
                          style: const TextStyle(
                            color: AiAgentTheme.neonGreen,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fileName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              _formatSize(_fileSizeBytes),
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => UniversalDocumentOpener.openFile(
                          context,
                          file: file,
                          title: fileName,
                        ),
                        icon: const Icon(Icons.visibility_outlined, size: 18),
                        label: const Text('Open Viewer'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => SmartShareExportSheet.show(
                          context,
                          file: file,
                          title: fileName,
                        ),
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: const Text('Share / Export'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          const Text(
            'Quick Document Actions',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(Icons.summarize_outlined, size: 18),
                label: const Text('Summarize Document'),
                onPressed: () => _openAnalysisInChat(
                  'Provide a clear structured summary of this document.',
                ),
              ),
              ActionChip(
                avatar: const Icon(Icons.list_alt_rounded, size: 18),
                label: const Text('Extract Key Points'),
                onPressed: () => _openAnalysisInChat(
                  'Extract the key dates, names, obligations, and action items.',
                ),
              ),
              ActionChip(
                avatar: const Icon(Icons.quiz_outlined, size: 18),
                label: const Text('Generate Q&A'),
                onPressed: () => _openAnalysisInChat(
                  'Create 5 important questions and answers based on this document.',
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _questionController,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Ask a specific question about this document',
              hintText: 'e.g., What are the payment terms or deadlines?',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () {
              final q = _questionController.text.trim();
              _openAnalysisInChat(
                q.isEmpty
                    ? 'Analyze this document and highlight the most important details.'
                    : q,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AiAgentTheme.deepGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: const Icon(Icons.chat_rounded),
            label: const Text('Start Document Chat'),
          ),
        ],
      ),
    );
  }
}
