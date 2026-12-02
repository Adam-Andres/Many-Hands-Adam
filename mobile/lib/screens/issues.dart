import 'package:flutter/material.dart';

import '../data.dart';
import '../models.dart';
import '../comments.dart';
import '../ui.dart';
import 'forms.dart';
import 'members.dart';
import 'task.dart';

void openIssue(BuildContext context, String id) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => IssueDetailPage(issueId: id)));

class IssuesPage extends StatefulWidget {
  const IssuesPage({super.key});
  @override
  State<IssuesPage> createState() => _IssuesPageState();
}

class _IssuesPageState extends State<IssuesPage> {
  String _status = 'all';
  final _filter = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final d = AppData.instance;
    final q = _filter.text.trim().toLowerCase();
    final issues = d.issues.where((i) {
      if (_status == 'owned' && i.ownerId != myUid) return false;
      if (_status != 'all' && _status != 'owned' && i.status != _status) return false;
      if (q.isEmpty) return true;
      return '${i.title} ${i.description} ${d.nameOf(i.ownerId)}'.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Issues'), actions: const [MembersButton()]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const IssueFormPage())),
        icon: const Icon(Icons.add),
        label: const Text('New issue'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _filter,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.filter_list), hintText: 'Filter issues', isDense: true),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final s in ['all', 'owned', ...issueStatuses])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(switch (s) {
                    'all' => 'All (${d.issues.length})',
                    'owned' => 'Owned by me (${d.issues.where((i) => i.ownerId == myUid).length})',
                    _ => '${issueStatusLabels[s]} (${d.issues.where((i) => i.status == s).length})',
                  }),
                  selected: _status == s,
                  onSelected: (_) => setState(() => _status = s),
                ),
              ),
          ]),
        ),
        Expanded(
          child: issues.isEmpty
              ? EmptyNote(_status == 'owned' && q.isEmpty
                  ? "You don't own any issues yet. Tap \"New issue\" to start one."
                  : 'No issues match.')
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: issues.length,
                  itemBuilder: (_, n) => IssueCard(issue: issues[n]),
                ),
        ),
      ]),
    );
  }
}

class IssueCard extends StatelessWidget {
  final Issue issue;
  const IssueCard({super.key, required this.issue});

  @override
  Widget build(BuildContext context) {
    final d = AppData.instance;
    final tasks = d.tasksOf(issue.id);
    final done = tasks.where((t) => t.finished).length;
    final unclaimed = tasks.where((t) => t.unclaimed).length;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openIssue(context, issue.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(issue.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
              StatusChip(issue.status),
            ]),
            if (issue.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(issue.description, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            const SizedBox(height: 8),
            if (tasks.isNotEmpty) ...[
              LinearProgressIndicator(value: done / tasks.length, borderRadius: BorderRadius.circular(4)),
              const SizedBox(height: 6),
            ],
            Wrap(spacing: 10, children: [
              Text('$done of ${tasks.length} tasks done', style: const TextStyle(fontSize: 13)),
              if (unclaimed > 0) Text('· $unclaimed need someone', style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.primary)),
              if (issue.dueDate != null) DueText(issue.dueDate, finished: issue.status == 'resolved'),
            ]),
            Text('Owner: ${issue.ownerId == myUid ? 'you' : d.nameOf(issue.ownerId)}', style: const TextStyle(fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}

class IssueDetailPage extends StatelessWidget {
  final String issueId;
  const IssueDetailPage({super.key, required this.issueId});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppData.instance,
      builder: (context, _) {
        final d = AppData.instance;
        final issue = d.issue(issueId);
        if (issue == null) {
          return Scaffold(appBar: AppBar(), body: const EmptyNote('This issue was deleted.'));
        }
        final tasks = d.tasksOf(issueId)..sort(bySoonestDue);
        final isOwner = issue.ownerId == myUid;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Issue'),
            actions: [
              IconButton(
                tooltip: 'Edit issue',
                icon: const Icon(Icons.edit),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => IssueFormPage(issue: issue))),
              ),
              if (isOwner || d.isAdmin)
                IconButton(
                  tooltip: 'Delete issue',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (!await confirm(context, 'Delete this issue?',
                        'This can\'t be undone. Its tasks will no longer be shown.')) {
                      return;
                    }
                    if (!context.mounted) return;
                    if (await runAction(context, () => deleteIssue(issueId)) && context.mounted) Navigator.pop(context);
                  },
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskFormPage(issueId: issueId))),
            icon: const Icon(Icons.add_task),
            label: const Text('Add task'),
          ),
          body: ListView(padding: const EdgeInsets.only(bottom: 88), children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [StatusChip(issue.status), const SizedBox(width: 10), if (issue.dueDate != null) DueText(issue.dueDate, finished: issue.status == 'resolved')]),
                const SizedBox(height: 10),
                Text(issue.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                SelectableText(issue.description.isEmpty ? 'No description.' : issue.description),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () => openMember(context, issue.ownerId),
                  child: Row(children: [
                    Avatar(id: issue.ownerId, name: d.nameOf(issue.ownerId), size: 28),
                    const SizedBox(width: 8),
                    Text('Started by ${isOwner ? 'you' : d.nameOf(issue.ownerId)}'),
                  ]),
                ),
              ]),
            ),
            SectionTitle('Tasks', trailing: Text('${tasks.where((t) => t.finished).length}/${tasks.length} done')),
            if (tasks.isEmpty) const EmptyNote('No tasks yet. Add the first one.'),
            for (final t in tasks) TaskTile(task: t, showIssue: false, onTap: () => openTask(context, t.id)),
            const SectionTitle('Discussion'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(children: [
                CommentList(thread: CommentThread.issue(issueId)),
                Composer(hint: 'Add to the discussion', onSend: (t) => CommentThread.issue(issueId).add(t)),
              ]),
            ),
          ]),
        );
      },
    );
  }
}
