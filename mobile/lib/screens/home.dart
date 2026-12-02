import 'package:flutter/material.dart';

import '../data.dart';
import '../firebase_options.dart';
import '../ui.dart';
import 'members.dart';
import 'task.dart';

/// Home: three summary boxes that jump to their section, then your unfinished tasks,
/// tasks that still need someone, and everything overdue (soonest due first).
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

enum _Section { mine, needSomeone, overdue }

class _HomePageState extends State<HomePage> {
  final _keys = {for (final s in _Section.values) s: GlobalKey()};
  _Section? _flash; // the section heading briefly highlighted after a jump

  Future<void> _jumpTo(_Section s) async {
    final ctx = _keys[s]!.currentContext;
    if (ctx == null) return;
    setState(() => _flash = s);
    await Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
    );
    await Future.delayed(const Duration(milliseconds: 900));
    if (mounted && _flash == s) setState(() => _flash = null);
  }

  @override
  Widget build(BuildContext context) {
    final d = AppData.instance;
    final tasks = d.liveTasks;
    final mine = tasks
        .where((t) => t.assigneeId == myUid && !t.finished)
        .toList();
    final open = tasks.where((t) => t.unclaimed && t.status == 'todo').toList();
    final overdue = tasks
        .where((t) => !t.finished && isOverdue(t.dueDate))
        .toList();
    final me = d.member(myUid);
    final cs = Theme.of(context).colorScheme;

    Widget stat(_Section s, int n, String label, {bool alert = false}) =>
        Expanded(
          child: Card(
            color: alert && n > 0 ? cs.errorContainer : cs.surfaceContainerHigh,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _jumpTo(s),
              child: Semantics(
                button: true,
                label: '$n $label. Go to section.',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Text(
                        '$n',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: alert && n > 0
                                  ? cs.onErrorContainer
                                  : null,
                            ),
                      ),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.2,
                          color: alert && n > 0 ? cs.onErrorContainer : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

    Widget heading(_Section s, String text, int count) => AnimatedContainer(
      key: _keys[s],
      duration: const Duration(milliseconds: 300),
      color: _flash == s ? cs.primaryContainer : Colors.transparent,
      child: SectionTitle(text, trailing: Text('$count')),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(communityName),
        actions: [
          IconButton(
            tooltip: 'Members',
            icon: const Icon(Icons.people),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MembersPage()),
            ),
          ),
        ],
      ),
      // A Column (not a lazy ListView) so every section exists and can be scrolled to.
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Hi, ${firstName(me?.name ?? 'there')}.',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              // IntrinsicHeight + stretch: all three boxes match the tallest one, so "Need someone"
              // wrapping onto two lines on a narrow phone doesn't make its box stick out.
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    stat(_Section.mine, mine.length, 'Your tasks'),
                    stat(_Section.needSomeone, open.length, 'Need someone'),
                    stat(
                      _Section.overdue,
                      overdue.length,
                      'Overdue',
                      alert: true,
                    ),
                  ],
                ),
              ),
            ),
            heading(_Section.mine, 'Your tasks', mine.length),
            if (mine.isEmpty)
              const EmptyNote(
                'Nothing on your plate. Take one of the tasks that need someone below.',
              ),
            for (final t in mine)
              TaskTile(
                task: t,
                showAssignee: false,
                onTap: () => openTask(context, t.id),
              ),
            heading(_Section.needSomeone, 'Need someone', open.length),
            if (open.isEmpty)
              const EmptyNote('Every task has someone. Nice work, everyone.'),
            for (final t in open)
              TaskTile(
                task: t,
                showAssignee: false,
                onTap: () => openTask(context, t.id),
                trailing: FilledButton.tonal(
                  onPressed: () async {
                    if (await runAction(context, () => takeTask(t.id)) &&
                        context.mounted) {
                      showSnack(context, 'It\'s yours: ${t.title}');
                    }
                  },
                  child: const Text('Take'),
                ),
              ),
            heading(_Section.overdue, 'Overdue', overdue.length),
            if (overdue.isEmpty) const EmptyNote('Nothing is overdue.'),
            for (final t in overdue)
              TaskTile(task: t, onTap: () => openTask(context, t.id)),
          ],
        ),
      ),
    );
  }
}
