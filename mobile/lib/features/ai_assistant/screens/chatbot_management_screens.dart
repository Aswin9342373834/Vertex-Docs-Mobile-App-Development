import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/ai_agent_theme.dart';
import '../../legal/widgets/cloud_ai_consent_dialog.dart';
import '../models/ai_conversation_model.dart';
import '../providers/ai_assistant_provider.dart';
import 'ai_chat_screen.dart';

/// Screen 12: Chat History and Management.
class ChatbotHistoryScreen extends StatefulWidget {
  const ChatbotHistoryScreen({super.key});

  @override
  State<ChatbotHistoryScreen> createState() => _ChatbotHistoryScreenState();
}

class _ChatbotHistoryScreenState extends State<ChatbotHistoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AiAssistantProvider>().loadConversations();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _renameConversation(
    AiAssistantProvider provider,
    AiConversationModel conv,
  ) async {
    final controller = TextEditingController(
      text: provider.displayTitleFor(conv),
    );
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Conversation'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Title'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updated != null && updated.trim().isNotEmpty) {
      await provider.renameConversation(conv.id, updated);
    }
  }

  Future<void> _confirmDelete(
    AiAssistantProvider provider,
    AiConversationModel conv,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Conversation?'),
        content: Text(
          'Delete "${provider.displayTitleFor(conv)}" permanently?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await provider.deleteConversation(conv.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AiAssistantProvider>(
      builder: (context, provider, _) {
        final results = provider.searchConversations(
          _searchController.text,
          filter: _filter,
        );
        return Scaffold(
          backgroundColor: AiAgentTheme.backgroundLight,
          appBar: AppBar(
            backgroundColor: AiAgentTheme.black,
            foregroundColor: Colors.white,
            title: const Text('Chat History & Management'),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search conversations...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _filter == 'all',
                      onSelected: (_) => setState(() => _filter = 'all'),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Documents'),
                      selected: _filter == 'documents',
                      onSelected: (_) => setState(() => _filter = 'documents'),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Images'),
                      selected: _filter == 'images',
                      onSelected: (_) => setState(() => _filter = 'images'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: provider.isLoading && results.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : results.isEmpty
                    ? const Center(
                        child: Text(
                          'No matching conversations found.',
                          style: TextStyle(color: Colors.black54),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final conv = results[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: AiAgentTheme.deepGreen,
                                foregroundColor: AiAgentTheme.neonGreen,
                                child: Icon(
                                  conv.documentId != null
                                      ? Icons.description_outlined
                                      : Icons.chat_bubble_outline,
                                ),
                              ),
                              title: Text(
                                provider.displayTitleFor(conv),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                (conv.messages.isNotEmpty
                                        ? conv.messages.last.content
                                        : null) ??
                                    conv.documentTitle ??
                                    'Tap to continue conversation',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: PopupMenuButton<String>(
                                onSelected: (action) {
                                  if (action == 'rename') {
                                    _renameConversation(provider, conv);
                                  } else if (action == 'delete') {
                                    _confirmDelete(provider, conv);
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'rename',
                                    child: Text('Rename'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete'),
                                  ),
                                ],
                              ),
                              onTap: () async {
                                await provider.selectConversation(conv.id);
                                if (!context.mounted) return;
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const AiChatScreen(),
                                  ),
                                );
                              },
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

/// Screen 13: Saved Prompts and Favorites.
class ChatbotSavedPromptsScreen extends StatefulWidget {
  const ChatbotSavedPromptsScreen({super.key});

  @override
  State<ChatbotSavedPromptsScreen> createState() =>
      _ChatbotSavedPromptsScreenState();
}

class _ChatbotSavedPromptsScreenState extends State<ChatbotSavedPromptsScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _favoritesOnly = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showAddPromptDialog(AiAssistantProvider provider) async {
    final titleController = TextEditingController();
    final promptController = TextEditingController();
    String category = 'General';
    bool isFavorite = true;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('New Saved Prompt'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: promptController,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Prompt Text'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  items: const ['General', 'Documents', 'Images', 'Summary']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => category = v);
                  },
                  decoration: const InputDecoration(labelText: 'Category'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: isFavorite,
                  onChanged: (v) =>
                      setDialogState(() => isFavorite = v ?? false),
                  title: const Text('Add to Favorites'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (created == true) {
      await provider.addPrompt(
        title: titleController.text,
        prompt: promptController.text,
        category: category,
        isFavorite: isFavorite,
      );
    }
    titleController.dispose();
    promptController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AiAssistantProvider>(
      builder: (context, provider, _) {
        final q = _searchController.text.trim().toLowerCase();
        final prompts = provider.savedPrompts.where((item) {
          if (_favoritesOnly && !item.isFavorite) return false;
          if (q.isEmpty) return true;
          return item.title.toLowerCase().contains(q) ||
              item.prompt.toLowerCase().contains(q) ||
              item.category.toLowerCase().contains(q);
        }).toList();

        return Scaffold(
          backgroundColor: AiAgentTheme.backgroundLight,
          appBar: AppBar(
            backgroundColor: AiAgentTheme.black,
            foregroundColor: Colors.white,
            title: const Text('Saved Prompts & Favorites'),
            actions: [
              IconButton(
                tooltip: 'Add Prompt',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _showAddPromptDialog(provider),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search prompts...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('Favorites Only'),
                      selected: _favoritesOnly,
                      onSelected: (v) => setState(() => _favoritesOnly = v),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: prompts.isEmpty
                    ? const Center(
                        child: Text(
                          'No saved prompts match your filter.',
                          style: TextStyle(color: Colors.black54),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: prompts.length,
                        itemBuilder: (context, index) {
                          final item = prompts[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              title: Text(
                                item.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${item.category} • ${item.prompt}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      item.isFavorite
                                          ? Icons.star_rounded
                                          : Icons.star_border_rounded,
                                      color: item.isFavorite
                                          ? Colors.amber
                                          : Colors.grey,
                                    ),
                                    onPressed: () =>
                                        provider.togglePromptFavorite(item.id),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () =>
                                        provider.deletePrompt(item.id),
                                  ),
                                ],
                              ),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      AiChatScreen(initialPrompt: item.prompt),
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

/// Screen 14: Chatbot Settings and Privacy.
class ChatbotSettingsPrivacyScreen extends StatelessWidget {
  const ChatbotSettingsPrivacyScreen({super.key});

  Future<void> _confirmClearCache(
    BuildContext context,
    AiAssistantProvider provider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Local Chatbot Cache?'),
        content: const Text(
          'This removes locally stored prompts, image history, and custom conversation titles for your account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear Cache'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await provider.clearLocalChatbotCache();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Local chatbot cache cleared')),
      );
    }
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
            title: const Text('Chatbot Settings & Privacy'),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'AI Provider',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 8),
              RadioGroup<AiProviderType>(
                groupValue: provider.selectedProvider,
                onChanged: (v) {
                  if (v != null) provider.setSelectedProvider(v);
                },
                child: Column(
                  children: AiProviderType.values
                      .map(
                        (type) => Card(
                          child: RadioListTile<AiProviderType>(
                            value: type,
                            title: Text(type.displayName),
                            subtitle: Text(
                              type.isLocal
                                  ? 'Runs locally via Ollama'
                                  : 'Cloud AI model (requires consent)',
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: SwitchListTile(
                  value: provider.useStreaming,
                  onChanged: provider.setUseStreaming,
                  title: const Text('Stream Responses'),
                  subtitle: const Text(
                    'Show tokens progressively while the AI replies',
                  ),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: const Text('Cloud AI Privacy Consent'),
                  subtitle: const Text(
                    'Review how document and prompt data is handled by cloud AI',
                  ),
                  onTap: () => CloudAiConsentDialog.show(
                    context,
                    documentTitle: 'JM Vertex Docs AI Assistant',
                  ),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.delete_sweep_outlined),
                  title: const Text('Clear Local Chatbot Cache'),
                  subtitle: const Text(
                    'Clears user-scoped saved prompts, image history, and custom titles',
                  ),
                  onTap: () => _confirmClearCache(context, provider),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
