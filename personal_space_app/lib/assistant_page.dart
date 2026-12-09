import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';

class AssistantPage extends StatefulWidget {
  const AssistantPage({
    required this.client,
    this.aiEnabled = true,
    required this.onDataChanged,
    this.onConfigureAI,
    super.key,
  });

  final BackendClient client;
  final bool aiEnabled;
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
  final String _sessionId = 'desktop-${DateTime.now().microsecondsSinceEpoch}';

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
      Map<String, dynamic> result;
      try {
        result = await widget.client.orchestrateAI(
          message: question,
          sessionId: _sessionId,
          pageContext: 'AI Space',
        );
      } on BackendException {
        result = await widget.client.interpretAI(question);
      }

      final rawItems = result['items'];
      final actions = rawItems is List
          ? rawItems
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .where(
                  (item) =>
                      item['intent'] != 'question' && item['intent'] != 'none',
                )
                .toList(growable: false)
          : <Map<String, dynamic>>[];

      if (actions.isNotEmpty) {
        final approved = await _confirmActions(actions);
        if (approved == true) {
          final applied = await widget.client.applyAIActions(actions);
          widget.onDataChanged();
          final count = applied['saved'] ?? actions.length;
          final verified = applied['items'] is List
              ? (applied['items'] as List)
                    .whereType<Map>()
                    .map(
                      (item) =>
                          '${item['intent']}: ${item['title'] ?? item['activity'] ?? 'saved'}',
                    )
                    .join('\n')
              : '';
          if (mounted) {
            setState(() {
              _messages.add(
                _ChatMessage(
                  'Verified: the backend recorded $count action${count == 1 ? '' : 's'} and refreshed the relevant pages and timeline.${verified.isEmpty ? '' : '\n$verified'}',
                  fromAssistant: true,
                ),
              );
            });
          }
        } else if (mounted) {
          setState(() {
            _messages.add(
              const _ChatMessage(
                'No changes were made. You can ask me to adjust the proposal.',
                fromAssistant: true,
              ),
            );
          });
        }
        return;
      }

      final orchestratedAnswer =
          result['message']?.toString().trim() ??
          result['answer']?.toString().trim() ??
          '';
      final insightRows = result['insights'] is List
          ? (result['insights'] as List)
                .whereType<Map>()
                .map((insight) => '${insight['title']}: ${insight['detail']}')
                .join('\n')
          : '';

      if (orchestratedAnswer.isNotEmpty) {
        if (mounted) {
          setState(() {
            _messages.add(
              _ChatMessage(
                insightRows.isEmpty
                    ? orchestratedAnswer
                    : '$orchestratedAnswer\n\n$insightRows',
                fromAssistant: true,
              ),
            );
          });
        }
        return;
      }
      throw const BackendException('The local AI returned an empty response.');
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

  Future<bool?> _confirmActions(List<Map<String, dynamic>> actions) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Review AI changes'),
        content: SizedBox(
          width: 520,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text(
                'Nothing is saved until you approve these proposed changes.',
                style: TextStyle(color: appMuted),
              ),
              const SizedBox(height: 14),
              for (final action in actions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_actionOperation(action)} ${action['intent']}',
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
    final operation = _actionOperation(action);
    final target = action['target_title']?.toString();
    if (operation == 'delete') return 'Delete “${target ?? 'unknown'}”.';
    if (operation == 'update') {
      final changes = action['changes'];
      return '“${target ?? 'unknown'}” → ${changes is Map ? changes.entries.map((entry) => '${entry.key}: ${entry.value}').join(', ') : 'no fields'}';
    }
    if (action['intent'] == 'goal_activity') {
      return 'Record “${action['activity'] ?? action['notes'] ?? 'activity'}” toward ${action['goal_title'] ?? action['parent_goal_title'] ?? 'a goal'}${action['duration_minutes'] == null ? '' : ' (${action['duration_minutes']} min)'}.';
    }
    if (action['intent'] == 'event') {
      return 'Log “${action['title'] ?? 'activity'}”${action['date'] == null ? '' : ' on ${action['date']}'}${action['time'] == null ? '' : ' at ${action['time']}'}${action['duration_minutes'] == null ? '' : ' for ${action['duration_minutes']} min'}.';
    }
    final title =
        action['title']?.toString() ??
        action['habit_name']?.toString() ??
        'Untitled';
    final details = [
      if (action['date'] != null) 'date ${action['date']}',
      if (action['duration_minutes'] != null)
        '${action['duration_minutes']} min',
      if (action['period'] != null) '${action['period']} goal',
    ];
    return 'Create “$title”${details.isEmpty ? '' : ' (${details.join(', ')})'}.';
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
            label: 'Ollama',
            value: online ? 'Available' : 'Not started',
            color: statusColor,
          ),
          const _StatusItem(label: 'Model', value: 'Qwen3 4B', color: appCyan),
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
