import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'app_widgets.dart';
import 'local_assistant.dart';
import 'backend_client.dart';

class AssistantPage extends StatefulWidget {
  const AssistantPage({
    required this.client,
    this.aiEnabled = true,
    this.ollamaUrl = 'http://127.0.0.1:11434',
    this.aiModel = 'qwen3:4b',
    this.aiProvider = 'ollama',
    this.groqKey = '',
    this.transport,
    required this.onDataChanged,
    this.onConfigureAI,
    super.key,
  });

  final BackendClient client;
  final bool aiEnabled;
  final String ollamaUrl;
  final String aiModel;
  final String aiProvider;
  final String groqKey;
  final http.Client? transport;
  final VoidCallback onDataChanged;
  final VoidCallback? onConfigureAI;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final _question = TextEditingController();
  final _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _working = false;

  @override
  void dispose() {
    _question.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _ask([String? promptOverride]) async {
    final question = promptOverride ?? _question.text.trim();
    if (question.isEmpty || _working) return;
    _question.clear();
    setState(() {
      _working = true;
      _messages.add(_ChatMessage(question, fromAssistant: false));
    });
    try {
      final assistant = LocalAssistant(
        backend: widget.client,
        ollamaUrl: widget.ollamaUrl,
        model: widget.aiModel,
        provider: widget.aiProvider,
        groqKey: widget.groqKey,
        transport: widget.transport,
      );
      final result = await assistant.ask(
        question,
        history: _messages
            .take(_messages.length - 1)
            .map(
              (message) => {
                'role': message.fromAssistant ? 'assistant' : 'user',
                'content': message.text,
              },
            )
            .toList(),
      );
      if (mounted && result['resolved_model'] != widget.aiModel) {
        setState(
          () => _messages.add(
            _ChatMessage(
              'Using installed model ${result['resolved_model']} because ${widget.aiModel} is unavailable.',
              fromAssistant: true,
            ),
          ),
        );
      }
      final actions = (result['actions'] as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      if (!mounted) return;
      if (actions.isNotEmpty) {
        final approved = await _confirmActions(
          actions,
          result['message']?.toString() ?? '',
        );
        if (approved == true) {
          var saved = 0;
          try {
            for (final action in actions) {
              await assistant.apply(action);
              saved++;
              widget.onDataChanged();
            }
          } catch (error) {
            if (mounted) {
              setState(
                () => _messages.add(
                  _ChatMessage(
                    'Saved $saved of ${actions.length} changes. Remaining changes were not applied. $error',
                    fromAssistant: true,
                  ),
                ),
              );
            }
            return;
          }
          if (mounted) {
            setState(
              () => _messages.add(
                _ChatMessage(
                  'Saved $saved change(s) and refreshed the affected pages.',
                  fromAssistant: true,
                ),
              ),
            );
          }
        } else if (mounted) {
          setState(
            () => _messages.add(
              const _ChatMessage('No changes were made.', fromAssistant: true),
            ),
          );
        }
      } else if (mounted) {
        setState(
          () => _messages.add(
            _ChatMessage(result['message'] as String, fromAssistant: true),
          ),
        );
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _messages.add(
            _ChatMessage(
              'I could not answer that: $error',
              fromAssistant: true,
            ),
          );
        });
      }
    } finally {
      if (mounted) setState(() => _working = false);
      _scrollToEnd();
    }
  }

  Future<bool?> _confirmActions(
    List<Map<String, dynamic>> actions,
    String summary,
  ) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Review AI changes'),
        content: SizedBox(
          width: 520,
          height: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text(
                'Nothing is saved until you approve these proposed changes.',
                style: TextStyle(color: appMuted),
              ),
              if (summary.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(summary),
              ],
              const SizedBox(height: 14),
              for (final action in actions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_actionOperation(action)} ${action['resource']}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          _actionDescription(action),
                          style: const TextStyle(color: appMuted, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apply changes'),
          ),
        ],
      ),
    );
  }

  String _actionOperation(Map<String, dynamic> action) =>
      action['operation']?.toString() ?? 'create';

  String _actionDescription(Map<String, dynamic> action) {
    final values = action['values'] as Map;
    final details = values.entries
        .map((entry) => '${entry.key}: ${entry.value}')
        .join(' | ');
    return [
      if (action['id'] != null) 'Record ${action['id']}',
      if (details.isNotEmpty) details,
    ].join(' | ');
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Widget _statusOverview() {
    final online = widget.aiEnabled;
    final statusColor = online ? appGreen : appMuted;
    return Panel(
      child: Wrap(
        spacing: sp24,
        runSpacing: sp12,
        children: [
          _StatusItem(
            label: 'AI',
            value: online ? 'On' : 'Off',
            color: statusColor,
          ),
          _StatusItem(
            label: widget.aiProvider == 'groq' ? 'GroqCloud' : 'Ollama',
            value: online ? 'Configured' : 'Not started',
            color: statusColor,
          ),
          _StatusItem(label: 'Model', value: widget.aiModel, color: appCyan),
          const _StatusItem(
            label: 'Backend',
            value: 'Connected',
            color: appGreen,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                kPagePaddingH,
                kPagePaddingV,
                kPagePaddingH,
                14,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI Space',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.aiEnabled
                              ? 'Local orchestrator active'
                              : 'AI processing is disabled',
                          style: const TextStyle(color: appMuted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  if (widget.aiEnabled) ...[
                    const StatusBadge(label: 'Connected', color: appGreen),
                    const SizedBox(width: 12),
                  ],
                  FilledButton.tonalIcon(
                    onPressed: widget.onConfigureAI,
                    icon: const Icon(Icons.settings_outlined, size: 16),
                    label: const Text('Configure'),
                  ),
                ],
              ),
            ),
            const Divider(color: appBorder, height: 1),
            Expanded(
              child: !widget.aiEnabled
                  ? ListView(
                      padding: const EdgeInsets.fromLTRB(
                        kPagePaddingH,
                        sp16,
                        kPagePaddingH,
                        sp16,
                      ),
                      children: [
                        _statusOverview(),
                        const SizedBox(height: sp12),
                        EmptyState(
                          icon: Icons.cloud_off_rounded,
                          title: 'AI Disabled',
                          message: 'AI is off by choice. Configure local services whenever you want assistance.',
                          actionLabel: 'Configure AI',
                          onAction: widget.onConfigureAI,
                        ),
                      ],
                    )
                  : _messages.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.fromLTRB(
                        kPagePaddingH,
                        sp16,
                        kPagePaddingH,
                        sp16,
                      ),
                      children: [
                        _statusOverview(),
                        const SizedBox(height: sp12),
                        Panel(
                          padding: 24,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.auto_awesome,
                                color: appPurple,
                                size: 28,
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Think out loud.',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Ask about your tasks, or use the quick action chips below.',
                                style: TextStyle(color: appMuted, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(
                        kPagePaddingH,
                        8,
                        kPagePaddingH,
                        16,
                      ),
                      itemCount: _messages.length + (_working ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _messages.length) {
                          return const Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          );
                        }
                        final message = _messages[index];
                        return Align(
                          alignment: message.fromAssistant
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 680),
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: message.fromAssistant
                                  ? appPanelLight
                                  : appPurple.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: appBorder),
                            ),
                            child: Text(
                              message.text,
                              style: const TextStyle(height: 1.5),
                            ),
                          ),
                        );
                      },
                    ),
            ),

            // Quick Action Chips
            if (!_working && widget.aiEnabled)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: kPagePaddingH,
                  vertical: 8,
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Wrap(
                    spacing: 8,
                    children: [
                      ActionChip(
                        label: const Text('Plan today'),
                        onPressed: () => _ask(
                          'Plan my day for today using my actual commitments and goals.',
                        ),
                      ),
                      ActionChip(
                        label: const Text('What should I do now?'),
                        onPressed: () => _ask(
                          'What should I do right now? Look at my pending tasks and routines.',
                        ),
                      ),
                      ActionChip(
                        label: const Text('Organize tasks'),
                        onPressed: () =>
                            _ask('Can you review and organize my open tasks?'),
                      ),
                      ActionChip(
                        label: const Text('Goal review'),
                        onPressed: () =>
                            _ask('Give me a status update on my active goals.'),
                      ),
                      ActionChip(
                        label: const Text('Weekly review'),
                        onPressed: () =>
                            _ask('Can you help me run my weekly review?'),
                      ),
                    ],
                  ),
                ),
              ),

            if (widget.aiEnabled)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  kPagePaddingH,
                  8,
                  kPagePaddingH,
                  kPagePaddingV,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _question,
                          minLines: 1,
                          maxLines: 5,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _ask(),
                          decoration: const InputDecoration(
                            hintText:
                                'Tell me what you did or what needs doing…',
                            prefixIcon: Icon(Icons.edit_note_rounded),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton.filled(
                        tooltip: 'Send',
                        onPressed: _working ? null : () => _ask(),
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChatMessage {
  const _ChatMessage(this.text, {required this.fromAssistant});

  final String text;
  final bool fromAssistant;
}

class _StatusItem extends StatelessWidget {
  const _StatusItem({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 132,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: appMuted, fontSize: 12)),
        const SizedBox(height: sp4),
        Row(
          children: [
            Icon(Icons.circle, size: 8, color: color),
            const SizedBox(width: sp8),
            Expanded(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
