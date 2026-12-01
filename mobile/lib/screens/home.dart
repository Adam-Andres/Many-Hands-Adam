import 'package:flutter/material.dart';

import '../data.dart';
import '../firebase_options.dart';
import '../ui.dart';
import 'members.dart';
import 'task.dart';

/// Home: your unfinished tasks, then open tasks that still need someone (soonest due first).
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final d = AppData.instance;
    final tasks = d.liveTasks;
    final mine = tasks.where((t) => t.assigneeId == myUid && !t.finished).toList();
    final open = tasks.where((t) => t.unclaimed && t.status == 'todo').toList();
    final overdue = tasks.where((t) => !t.finished && isOverdue(t.dueDate)).length;
    final me = d.member(myUid);
    final cs = Theme.of(context).colorScheme;

    Widget stat(String n, String label) => Expanded(
          child: Card(
            color: cs.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                Text(n, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
              ]),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text(communityName), actions: [
        IconButton(
          tooltip: 'Members',
          icon: const Icon(Icons.people),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MembersPage())),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text('Hi, ${firstName(me?.name ?? 'there')}.', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            stat('${mine.length}', 'Your tasks'),
            stat('${open.length}', 'Need someone'),
            stat('$overdue', 'Overdue'),
          ]),
        ),
        const SectionTitle('Your tasks'),
        if (mine.isEmpty) const EmptyNote('Nothing on your plate. Take one of the open tasks below.'),
        for (final t in mine) TaskTile(task: t, showAssignee: false, onTap: () => openTask(context, t.id)),
        SectionTitle('Open tasks', trailing: Text('${open.length}')),
        if (open.isEmpty) const EmptyNote('Every task has someone. Nice work, everyone.'),
        for (final t in open)
          TaskTile(
            task: t,
            showAssignee: false,
            onTap: () => openTask(context, t.id),
            trailing: FilledButton.tonal(
              onPressed: () async {
                if (await runAction(context, () => takeTask(t.id)) && context.mounted) showSnack(context, 'It\'s yours: ${t.title}');
              },
              child: const Text('Take'),
            ),
          ),
      ]),
    );
  }
}
