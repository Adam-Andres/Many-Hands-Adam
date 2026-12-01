import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data.dart';
import '../models.dart';
import '../ui.dart';
import '../voice.dart';

/// A due-date picker row: shows the date, lets you pick or clear it.
class DueDateField extends StatelessWidget {
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  const DueDateField({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => InputDecorator(
        decoration: const InputDecoration(labelText: 'Due date (optional)'),
        child: Row(children: [
          Expanded(child: Text(value == null ? 'None' : DateFormat.yMMMEd().format(value!))),
          TextButton(
            onPressed: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: value ?? now,
                firstDate: DateTime(now.year - 2),
                lastDate: DateTime(now.year + 5),
              );
              if (picked != null) onChanged(picked);
            },
            child: const Text('Pick'),
          ),
          if (value != null) IconButton(tooltip: 'Clear due date', onPressed: () => onChanged(null), icon: const Icon(Icons.clear)),
        ]),
      );
}

InputDecoration voiceDecoration(String label, TextEditingController c, {String? hint}) =>
    InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: true, suffixIcon: VoiceButton(controller: c));

// ---------------------------------------------------------------- issue form

class IssueFormPage extends StatefulWidget {
  final Issue? issue;
  const IssueFormPage({super.key, this.issue});
  @override
  State<IssueFormPage> createState() => _IssueFormPageState();
}

class _IssueFormPageState extends State<IssueFormPage> {
  late final _title = TextEditingController(text: widget.issue?.title);
  late final _desc = TextEditingController(text: widget.issue?.description);
  late String _status = widget.issue?.status ?? 'open';
  late DateTime? _due = widget.issue?.dueDate;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return setState(() => _error = 'Give the issue a title.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final due = _due == null ? null : dayString(_due!);
      if (widget.issue == null) {
        await createIssue(title: title, description: _desc.text.trim(), status: _status, dueDate: due);
      } else {
        await updateIssue(widget.issue!.id, title: title, description: _desc.text.trim(), status: _status, dueDate: due);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.issue == null ? 'New issue' : 'Edit issue')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _title, maxLength: 120, textCapitalization: TextCapitalization.sentences, decoration: voiceDecoration('Title', _title)),
          const SizedBox(height: 8),
          TextField(
            controller: _desc,
            maxLength: 2000,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: voiceDecoration('Description', _desc, hint: 'What is the problem? Tap the mic to dictate.'),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Status'),
            items: [for (final s in issueStatuses) DropdownMenuItem(value: s, child: Text(issueStatusLabels[s]!))],
            onChanged: (v) => setState(() => _status = v!),
          ),
          const SizedBox(height: 16),
          DueDateField(value: _due, onChanged: (v) => setState(() => _due = v)),
          if (widget.issue != null)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Every member can edit an issue\'s content. Only its owner can delete it.'),
            ),
          ErrorNote(_error),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save')),
        ]),
      );
}

// ---------------------------------------------------------------- task form

class TaskFormPage extends StatefulWidget {
  final String issueId;
  final Task? task;
  const TaskFormPage({super.key, required this.issueId, this.task});
  @override
  State<TaskFormPage> createState() => _TaskFormPageState();
}

class _TaskFormPageState extends State<TaskFormPage> {
  late final _title = TextEditingController(text: widget.task?.title);
  late final _desc = TextEditingController(text: widget.task?.description);
  late String _status = widget.task?.status ?? 'todo';
  late String? _assignee = widget.task == null ? myUid : widget.task!.assigneeId;
  late DateTime? _due = widget.task?.dueDate;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return setState(() => _error = 'Give the task a title.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final due = _due == null ? null : dayString(_due!);
      if (widget.task == null) {
        await createTask(
            issueId: widget.issueId, title: title, description: _desc.text.trim(), status: _status, assigneeId: _assignee, dueDate: due);
      } else {
        await updateTask(widget.task!.id,
            {'title': title, 'description': _desc.text.trim(), 'status': _status, 'assigneeId': _assignee, 'dueDate': due});
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = AppData.instance;
    final people = [...d.members]..sort((a, b) => (b.id == myUid ? 1 : 0) - (a.id == myUid ? 1 : 0));
    final handingOff = widget.task != null && _assignee != myUid;
    return Scaffold(
      appBar: AppBar(title: Text(widget.task == null ? 'New task' : 'Edit task')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('For: ${d.issue(widget.issueId)?.title ?? ''}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        TextField(controller: _title, maxLength: 120, textCapitalization: TextCapitalization.sentences, decoration: voiceDecoration('Title', _title)),
        const SizedBox(height: 8),
        TextField(
          controller: _desc,
          maxLength: 2000,
          minLines: 3,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: voiceDecoration('Description', _desc, hint: 'Details, where, who to ask. Tap the mic to dictate.'),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Status'),
          items: [for (final s in taskStatuses) DropdownMenuItem(value: s, child: Text(taskStatusLabels[s]!))],
          onChanged: (v) => setState(() => _status = v!),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String?>(
          initialValue: _assignee,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Who has it'),
          items: [
            const DropdownMenuItem(value: null, child: Text('No one yet (Unclaimed)')),
            for (final m in people) DropdownMenuItem(value: m.id, child: Text(m.id == myUid ? '${m.name} (you)' : m.name)),
          ],
          onChanged: (v) => setState(() => _assignee = v),
        ),
        if (handingOff)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Once you save, you can no longer edit this task. Only the new holder can.'),
          ),
        const SizedBox(height: 16),
        DueDateField(value: _due, onChanged: (v) => setState(() => _due = v)),
        ErrorNote(_error),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save')),
      ]),
    );
  }
}
