import 'package:flutter/material.dart';

import '../data.dart';
import '../models.dart';
import '../ui.dart';
import '../voice.dart';
import 'forms.dart';
import 'issues.dart';
import 'members.dart';

void openTask(BuildContext context, String id) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => TaskDetailPage(taskId: id)));

class TaskDetailPage extends StatelessWidget {
  final String taskId;
  const TaskDetailPage({super.key, required this.taskId});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppData.instance,
      builder: (context, _) {
        final d = AppData.instance;
        final task = d.tasks.where((t) => t.id == taskId).firstOrNull;
        if (task == null) return Scaffold(appBar: AppBar(), body: const EmptyNote('This task was deleted.'));
        final issue = d.issue(task.issueId);
        final mine = task.assigneeId == myUid;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Task'),
            actions: [
              if (mine)
                IconButton(
                  tooltip: 'Edit task',
                  icon: const Icon(Icons.edit),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskFormPage(issueId: task.issueId, task: task))),
                ),
              if (mine)
                IconButton(
                  tooltip: 'Delete task',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (!await confirm(context, 'Delete this task?', 'This can\'t be undone.')) return;
                    if (!context.mounted) return;
                    if (await runAction(context, () => deleteTask(task.id)) && context.mounted) Navigator.pop(context);
                  },
                ),
            ],
          ),
          body: Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Row(children: [StatusChip(task.status), const SizedBox(width: 10), DueText(task.dueDate, finished: task.finished)]),
                const SizedBox(height: 10),
                Text(task.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                if (issue != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                    onPressed: () => openIssue(context, issue.id),
                    icon: const Icon(Icons.assignment, size: 18),
                    label: Text('Part of: ${issue.title}', overflow: TextOverflow.ellipsis),
                  ),
                const SizedBox(height: 4),
                SelectableText(task.description.isEmpty ? 'No description.' : task.description),
                const SizedBox(height: 16),
                _AssigneeCard(task: task),
                const SizedBox(height: 8),
                if (mine) ...[
                  Text('Status', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: [for (final s in taskStatuses) ButtonSegment(value: s, label: Text(taskStatusLabels[s]!))],
                    selected: {task.status},
                    onSelectionChanged: (s) => runAction(context, () => updateTask(task.id, {'status': s.first})),
                  ),
                ],
                const SizedBox(height: 8),
                Text('Created by ${task.createdBy == myUid ? 'you' : d.nameOf(task.createdBy)} · ${formatWhen(task.createdAt)}',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const Divider(height: 32),
                Text('Comments', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                _CommentList(taskId: task.id),
              ]),
            ),
            _CommentBox(taskId: task.id),
          ]),
        );
      },
    );
  }
}

class _AssigneeCard extends StatelessWidget {
  final Task task;
  const _AssigneeCard({required this.task});

  @override
  Widget build(BuildContext context) {
    final d = AppData.instance;
    if (task.unclaimed) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.pan_tool_alt_outlined),
          title: const Text('No one has this yet'),
          trailing: FilledButton(
            onPressed: () async {
              if (await runAction(context, () => takeTask(task.id)) && context.mounted) showSnack(context, 'It\'s yours.');
            },
            child: const Text('Take it'),
          ),
        ),
      );
    }
    final mine = task.assigneeId == myUid;
    final name = d.nameOf(task.assigneeId);
    return Card(
      child: ListTile(
        leading: Avatar(id: task.assigneeId!, name: name),
        title: Text(mine ? 'You have this task' : name),
        subtitle: Text(mine ? 'Only you can change it' : 'Only ${firstName(name)} can change this task'),
        onTap: mine ? null : () => openMember(context, task.assigneeId!),
        trailing: mine
            ? TextButton(
                onPressed: () async {
                  if (!await confirm(context, 'Give this task back?', 'It goes back to Unclaimed so someone else can take it.', yes: 'Give back', danger: false)) {
                    return;
                  }
                  if (context.mounted) await runAction(context, () => updateTask(task.id, {'assigneeId': null, 'status': 'todo'}));
                },
                child: const Text('Give back'),
              )
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}

class _CommentList extends StatelessWidget {
  final String taskId;
  const _CommentList({required this.taskId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Comment>>(
      stream: commentsFor(taskId),
      builder: (context, snap) {
        if (snap.hasError) return ErrorNote(friendlyError(snap.error!));
        if (!snap.hasData) return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return const EmptyNote('No comments yet. Ask a question or post an update.');
        final d = AppData.instance;
        return Column(children: [
          for (final c in list)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Avatar(id: c.authorId, name: d.nameOf(c.authorId), size: 34),
              title: Text(c.authorId == myUid ? 'You' : d.nameOf(c.authorId), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SelectableText(c.text),
                Text(formatWhen(c.createdAt), style: const TextStyle(fontSize: 11)),
              ]),
              trailing: c.authorId == myUid
                  ? IconButton(
                      tooltip: 'Delete comment',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () async {
                        if (await confirm(context, 'Delete your comment?', c.text) && context.mounted) {
                          await runAction(context, () => deleteComment(c.id));
                        }
                      },
                    )
                  : null,
            ),
        ]);
      },
    );
  }
}

class _CommentBox extends StatefulWidget {
  final String taskId;
  const _CommentBox({required this.taskId});
  @override
  State<_CommentBox> createState() => _CommentBoxState();
}

class _CommentBoxState extends State<_CommentBox> {
  final _text = TextEditingController();
  bool _busy = false;

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    setState(() => _busy = true);
    if (await runAction(context, () => addComment(widget.taskId, text))) _text.clear();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Add a comment',
                  isDense: true,
                  suffixIcon: VoiceButton(controller: _text),
                ),
              ),
            ),
            IconButton.filled(tooltip: 'Send', onPressed: _busy ? null : _send, icon: const Icon(Icons.send)),
          ]),
        ),
      );
}
