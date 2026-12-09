import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';

class NotesPage extends StatefulWidget {
  const NotesPage({
    required this.client,
    required this.dataRevision,
    required this.onDataChanged,
    super.key,
  });

  final BackendClient client;
  final ValueListenable<int> dataRevision;
  final VoidCallback onDataChanged;

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  late Future<Map<String, List<Map<String, dynamic>>>> _data;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedTag = 'All notes';
  String? _selectedNoteId;

  @override
  void initState() {
    super.initState();
    _data = _loadData();
    widget.dataRevision.addListener(_onDataChanged);
  }

  @override
  void didUpdateWidget(covariant NotesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataRevision != widget.dataRevision) {
      oldWidget.dataRevision.removeListener(_onDataChanged);
      widget.dataRevision.addListener(_onDataChanged);
      _refresh();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    widget.dataRevision.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() => _refresh();
  void _refresh() {
    setState(() {
      _data = _loadData();
    });
  }

  Future<Map<String, List<Map<String, dynamic>>>> _loadData() async {
    final results = await Future.wait([
      widget.client.list('notes'),
      widget.client.list('goals'),
      widget.client.list('projects'),
      widget.client.list('tasks'),
    ]);
    return {
      'notes': results[0],
      'goals': results[1],
      'projects': results[2],
      'tasks': results[3],
    };
  }

  Future<void> _createNote(Map<String, List<Map<String, dynamic>>> data) async {
    final note = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _NoteDialog(data: data),
    );
    if (note == null) return;
    try {
      final created = await widget.client.create('notes', note);
      setState(() => _selectedNoteId = created['id']?.toString());
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Note saved.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _deleteNote(Map<String, dynamic> note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this note?'),
        content: Text('“${note['title']}” will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.client.delete('notes', '${note['id']}');
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Note deleted.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _editNote(
    Map<String, dynamic> note,
    Map<String, List<Map<String, dynamic>>> data,
  ) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _NoteDialog(data: data, note: note),
    );
    if (values == null) return;
    try {
      await widget.client.update('notes', '${note['id']}', values);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Note updated.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return LoadFailure(
            message: snapshot.error.toString(),
            onRetry: _refresh,
          );
        }
        if (!snapshot.hasData) {
          return const PageLoadingState();
        }

        final data = snapshot.data!;
        final allNotes = data['notes']!;
        final availableTags = <String>{};
        for (final note in allNotes) {
          final body = note['body']?.toString() ?? '';
          availableTags.addAll(
            RegExp(r'\B#\w+').allMatches(body).map((match) => match.group(0)!),
          );
        }
        var notes = allNotes;
        if (_searchQuery.isNotEmpty) {
          final query = _searchQuery.toLowerCase();
          notes = notes.where((note) {
            final title = note['title']?.toString().toLowerCase() ?? '';
            final body = note['body']?.toString().toLowerCase() ?? '';
            return title.contains(query) || body.contains(query);
          }).toList();
        }
        if (_selectedTag != 'All notes') {
          notes = notes.where((note) {
            final body = note['body']?.toString() ?? '';
            return RegExp(r'\B#\w+')
                .allMatches(body)
                .any((match) => match.group(0) == _selectedTag);
          }).toList();
        }

        return PageBody(
          padding: kPagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Notes',
                subtitle:
                    'A private place for thoughts, ideas, and reflections.',
                action: FilledButton.icon(
                  onPressed: () => _createNote(data),
                  icon: const Icon(Icons.add),
                  label: const Text('New note'),
                ),
              ),

              // Search Bar
              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    labelText: 'Search notes',
                    prefixIcon: Icon(Icons.search_rounded),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                ),
              ),

              LayoutBuilder(
                builder: (context, constraints) {
                  final sortedTags = availableTags.toList()..sort();
                  final tags = ['All notes', ...sortedTags];
                  final matchingNotes = notes
                      .where((note) => '${note['id']}' == _selectedNoteId)
                      .toList();
                  final selectedNote = matchingNotes.isNotEmpty
                      ? matchingNotes.first
                      : notes.isEmpty
                      ? null
                      : notes.first;
                  return SizedBox(
                    height: 520,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: constraints.maxWidth >= 820 ? 154 : 120,
                          child: Panel(
                            padding: 12,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Library',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                const SizedBox(height: 10),
                                Expanded(
                                  child: ListView(
                                    children: [
                                      for (final tag in tags)
                                        ListTile(
                                          dense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 8,
                                              ),
                                          selected: _selectedTag == tag,
                                          selectedTileColor: appPurple
                                              .withValues(alpha: 0.10),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              appRadius,
                                            ),
                                          ),
                                          leading: Icon(
                                            tag == 'All notes'
                                                ? Icons.notes_rounded
                                                : Icons.tag_rounded,
                                            size: 17,
                                            color: _selectedTag == tag
                                                ? appPurple
                                                : appMuted,
                                          ),
                                          title: Text(
                                            tag,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          onTap: () => setState(() {
                                            _selectedTag = tag;
                                            _selectedNoteId = null;
                                          }),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: Panel(
                            padding: 12,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Notes',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                    ),
                                    Text(
                                      notes.length.toString(),
                                      style: const TextStyle(
                                        color: appMuted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Expanded(
                                  child: notes.isEmpty
                                      ? const EmptyState(
                                          icon: Icons.note_alt_outlined,
                                          title: 'No notes here',
                                          message: 'Choose another tag or create a note.',
                                        )
                                      : ListView(
                                          children: [
                                            for (final note in notes)
                                              ListTile(
                                                dense: true,
                                                selected:
                                                    '${note['id']}' ==
                                                    selectedNote?['id']
                                                        ?.toString(),
                                                selectedTileColor: appPurple
                                                    .withValues(alpha: 0.10),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        appRadius,
                                                      ),
                                                ),
                                                title: Text(
                                                  note['title']?.toString() ??
                                                      'Untitled note',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                subtitle: Text(
                                                  note['body']?.toString() ??
                                                      '',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                onTap: () => setState(
                                                  () => _selectedNoteId =
                                                      '${note['id']}',
                                                ),
                                              ),
                                          ],
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 5,
                          child: selectedNote == null
                              ? const Panel(
                                  child: EmptyState(
                                    icon: Icons.edit_note_rounded,
                                    title: 'Your notes workspace',
                                    message: 'Select a note to read it here, or create a new note.',
                                  ),
                                )
                              : Panel(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              selectedNote['title']
                                                      ?.toString() ??
                                                  'Untitled note',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge,
                                            ),
                                          ),
                                          FilledButton.tonalIcon(
                                            onPressed: () =>
                                                _editNote(selectedNote, data),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 17,
                                            ),
                                            label: const Text('Edit'),
                                          ),
                                          IconButton(
                                            tooltip: 'Delete note',
                                            onPressed: () =>
                                                _deleteNote(selectedNote),
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Updated ${formatDateTime(
                                              selectedNote['updated_at'],
                                            )}',
                                        style: const TextStyle(
                                          color: appMuted,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const Divider(height: 24),
                                      Expanded(
                                        child: SingleChildScrollView(
                                          child: SelectableText(
                                            selectedNote['body']?.toString() ??
                                                '',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyLarge,
                                          ),
                                        ),
                                      ),
                                      Wrap(
                                        spacing: 6,
                                        children: RegExp(r'\B#\w+')
                                            .allMatches(
                                              selectedNote['body']
                                                      ?.toString() ??
                                                  '',
                                            )
                                            .map(
                                              (match) => ActionChip(
                                                label: Text(match.group(0)!),
                                                onPressed: () => setState(() {
                                                  _selectedTag = match.group(
                                                    0,
                                                  )!;
                                                  _selectedNoteId =
                                                      selectedNote['id']
                                                          ?.toString();
                                                }),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.data, this.note});

  final Map<String, List<Map<String, dynamic>>> data;
  final Map<String, dynamic>? note;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();

  String? _goalId;
  String? _projectId;
  String? _taskId;

  @override
  void initState() {
    super.initState();
    if (widget.note != null) {
      _title.text = widget.note!['title']?.toString() ?? '';
      _body.text = widget.note!['body']?.toString() ?? '';
      _goalId = widget.note!['goal_id']?.toString();
      _projectId = widget.note!['project_id']?.toString();
      _taskId = widget.note!['task_id']?.toString();

      if (widget.data['goals']!.every((g) => '${g['id']}' != _goalId)) {
        _goalId = null;
      }
      if (widget.data['projects']!.every((p) => '${p['id']}' != _projectId)) {
        _projectId = null;
      }
      if (widget.data['tasks']!.every((t) => '${t['id']}' != _taskId)) {
        _taskId = null;
      }
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Write a note'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 520,
          child: ListView(
            shrinkWrap: true,
            children: [
              TextFormField(
                controller: _title,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a title'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _body,
                minLines: 5,
                maxLines: 10,
                decoration: const InputDecoration(
                  labelText: 'Your note (use #hashtags)',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Write something first'
                    : null,
              ),
              const SizedBox(height: 16),
              const Divider(color: appBorder),
              const SizedBox(height: 12),
              const Text(
                'Links',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),

              DropdownButtonFormField<String?>(
                initialValue: _goalId,
                decoration: const InputDecoration(labelText: 'Link to Goal'),
                isExpanded: true,
                items: [
                  const DropdownMenuItem(value: null, child: Text('No Goal')),
                  ...widget.data['goals']!.map(
                    (g) => DropdownMenuItem(
                      value: '${g['id']}',
                      child: Text('${g['title']}'),
                    ),
                  ),
                ],
                onChanged: (val) => setState(() => _goalId = val),
              ),
              const SizedBox(height: 12),

              DropdownButtonFormField<String?>(
                initialValue: _projectId,
                decoration: const InputDecoration(labelText: 'Link to Project'),
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('No Project'),
                  ),
                  ...widget.data['projects']!.map(
                    (p) => DropdownMenuItem(
                      value: '${p['id']}',
                      child: Text('${p['title']}'),
                    ),
                  ),
                ],
                onChanged: (val) => setState(() => _projectId = val),
              ),
              const SizedBox(height: 12),

              DropdownButtonFormField<String?>(
                initialValue: _taskId,
                decoration: const InputDecoration(labelText: 'Link to Task'),
                isExpanded: true,
                items: [
                  const DropdownMenuItem(value: null, child: Text('No Task')),
                  ...widget.data['tasks']!.map(
                    (t) => DropdownMenuItem(
                      value: '${t['id']}',
                      child: Text('${t['title']}'),
                    ),
                  ),
                ],
                onChanged: (val) => setState(() => _taskId = val),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'title': _title.text.trim(),
              'body': _body.text.trim(),
              if (_goalId != null) 'goal_id': _goalId,
              if (_projectId != null) 'project_id': _projectId,
              if (_taskId != null) 'task_id': _taskId,
            });
          },
          child: const Text('Save note'),
        ),
      ],
    );
  }
}
