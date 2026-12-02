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
  final _scroll = ScrollController();
  final _boxesKey = GlobalKey(); // the full-size summary boxes
  final _barKey = GlobalKey(); // the slim pinned bar
  final _areaKey = GlobalKey(); // the scroll area under the app bar
  _Section? _flash; // the section heading briefly highlighted after a jump
  bool _compact = false; // true once the full boxes have scrolled out of view

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateCompact);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Where [key]'s widget sits, measured from the top of the scroll area.
  double? _topOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    final area = _areaKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || area == null || !box.attached) return null;
    return box.localToGlobal(Offset.zero, ancestor: area).dy;
  }

  void _updateCompact() {
    final top = _topOf(_boxesKey);
    final height =
        (_boxesKey.currentContext?.findRenderObject() as RenderBox?)
            ?.size
            .height ??
        0;
    final compact = top != null && top + height < 8;
    if (compact != _compact) setState(() => _compact = compact);
  }

  Future<void> _jumpTo(_Section s) async {
    final top = _topOf(_keys[s]!);
    if (top == null || !_scroll.hasClients) return;
    setState(() => _flash = s);
    // Land the heading just below the pinned bar, not hidden under it.
    final barHeight =
        (_barKey.currentContext?.findRenderObject() as RenderBox?)
            ?.size
            .height ??
        56;
    final target = (_scroll.offset + top - barHeight).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    await _scroll.animateTo(
      target,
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

    // Slim version of the boxes, pinned to the top once the full ones scroll away.
    Widget chip(_Section s, int n, String label, {bool alert = false}) {
      final red = alert && n > 0;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Material(
            color: red ? cs.errorContainer : cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _jumpTo(s),
              child: Semantics(
                button: true,
                label: '$n $label. Go to section.',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$n ',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          TextSpan(text: label),
                        ],
                      ),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13,
                        color: red ? cs.onErrorContainer : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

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
      body: Stack(
        key: _areaKey,
        children: [
          SingleChildScrollView(
            controller: _scroll,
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
                  key: _boxesKey,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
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
                  const EmptyNote(
                    'Every task has someone. Nice work, everyone.',
                  ),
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
          // The pinned bar: always laid out (so its height is known), shown only when needed.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_compact,
              child: AnimatedSlide(
                offset: _compact ? Offset.zero : const Offset(0, -1),
                duration: const Duration(milliseconds: 200),
                child: AnimatedOpacity(
                  opacity: _compact ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Material(
                    key: _barKey,
                    elevation: 3,
                    color: cs.surface,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          chip(_Section.mine, mine.length, 'Your tasks'),
                          chip(
                            _Section.needSomeone,
                            open.length,
                            'Need someone',
                          ),
                          chip(
                            _Section.overdue,
                            overdue.length,
                            'Overdue',
                            alert: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
