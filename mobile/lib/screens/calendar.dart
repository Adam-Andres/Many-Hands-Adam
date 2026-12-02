import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data.dart';
import '../models.dart';
import '../ui.dart';
import 'issues.dart';
import 'task.dart';
import 'members.dart';

/// Day-by-day calendar of due dates (issues and tasks, like the web app's calendar).
/// A week strip on top picks the day; swipe or use the arrows to move one day at a time,
/// and scroll down to see everything due that day.
class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

// Pages are numbered by days from this fixed date, so the PageView can run in both directions.
final _origin = DateTime(2020, 1, 1);
DateTime _dayAt(int page) => DateTime(_origin.year, _origin.month, _origin.day + page);
int _pageOf(DateTime d) => DateUtils.dateOnly(d).difference(_origin).inDays;
DateTime get _today => DateUtils.dateOnly(DateTime.now());

class _CalendarPageState extends State<CalendarPage> {
  late final PageController _pages = PageController(initialPage: _pageOf(_today));
  DateTime _selected = _today;
  bool _onlyMine = false;

  void _goTo(DateTime day, {bool animate = true}) {
    final target = _pageOf(day);
    final current = _pages.hasClients ? (_pages.page?.round() ?? target) : target;
    if ((target - current).abs() > 7 || !animate) {
      _pages.jumpToPage(target);
    } else {
      _pages.animateToPage(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  bool _relevant(Task t) {
    if (!_onlyMine) return true;
    return t.assigneeId == myUid || AppData.instance.issue(t.issueId)?.ownerId == myUid;
  }

  /// Due issues and tasks for one day.
  (List<Issue>, List<Task>) _itemsOn(DateTime day) {
    final d = AppData.instance;
    final issues = d.issues
        .where((i) => i.dueDate != null && DateUtils.isSameDay(i.dueDate, day))
        .where((i) => !_onlyMine || i.ownerId == myUid)
        .toList();
    final tasks = d.liveTasks.where((t) => t.dueDate != null && DateUtils.isSameDay(t.dueDate, day)).where(_relevant).toList()
      ..sort((a, b) => a.title.compareTo(b.title));
    return (issues, tasks);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Days that have something due, for the dots in the week strip.
    final busy = <DateTime>{
      for (final i in AppData.instance.issues)
        if (i.dueDate != null && (!_onlyMine || i.ownerId == myUid)) DateUtils.dateOnly(i.dueDate!),
      for (final t in AppData.instance.liveTasks)
        if (t.dueDate != null && _relevant(t)) DateUtils.dateOnly(t.dueDate!),
    };
    final weekStart = _selected.subtract(Duration(days: _selected.weekday % 7)); // Sunday

    return Scaffold(
      appBar: AppBar(
        // Date picker on the left, so the Members button sits top right like on every tab.
        leading: IconButton(
          tooltip: 'Pick a date',
          icon: const Icon(Icons.calendar_month),
          onPressed: () async {
            final picked = await showDatePicker(
                context: context, initialDate: _selected, firstDate: DateTime(_today.year - 2), lastDate: DateTime(_today.year + 5));
            if (picked != null) _goTo(picked);
          },
        ),
        title: Text(DateFormat.yMMMM().format(_selected)),
        actions: [
          if (!DateUtils.isSameDay(_selected, _today)) TextButton(onPressed: () => _goTo(_today), child: const Text('Today')),
          const MembersButton(),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('Everyone')), ButtonSegment(value: true, label: Text('Only mine'))],
            selected: {_onlyMine},
            onSelectionChanged: (s) => setState(() => _onlyMine = s.first),
          ),
        ),
        // Week strip
        Row(children: [
          IconButton(
              tooltip: 'Previous week', icon: const Icon(Icons.chevron_left), onPressed: () => _goTo(_selected.subtract(const Duration(days: 7)))),
          for (var i = 0; i < 7; i++)
            Expanded(child: _DayChip(
              day: weekStart.add(Duration(days: i)),
              selected: DateUtils.isSameDay(weekStart.add(Duration(days: i)), _selected),
              hasItems: busy.contains(weekStart.add(Duration(days: i))),
              onTap: () => _goTo(weekStart.add(Duration(days: i))),
            )),
          IconButton(tooltip: 'Next week', icon: const Icon(Icons.chevron_right), onPressed: () => _goTo(_selected.add(const Duration(days: 7)))),
        ]),
        Divider(height: 1, color: cs.outlineVariant),
        Expanded(
          child: PageView.builder(
            controller: _pages,
            onPageChanged: (p) => setState(() => _selected = _dayAt(p)),
            itemBuilder: (context, p) => _DayView(day: _dayAt(p), items: _itemsOn(_dayAt(p)), onlyMine: _onlyMine),
          ),
        ),
      ]),
    );
  }
}

class _DayChip extends StatelessWidget {
  final DateTime day;
  final bool selected, hasItems;
  final VoidCallback onTap;
  const _DayChip({required this.day, required this.selected, required this.hasItems, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isToday = DateUtils.isSameDay(day, DateTime.now());
    final fg = selected ? cs.onPrimary : (isToday ? cs.primary : cs.onSurface);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Semantics(
        selected: selected,
        label: DateFormat.MMMMEEEEd().format(day) + (hasItems ? ', has items due' : ''),
        excludeSemantics: true,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: selected ? cs.primary : null, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(DateFormat.E().format(day).substring(0, 1), style: TextStyle(fontSize: 12, color: fg)),
            Text('${day.day}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: fg)),
            Container(
              width: 5,
              height: 5,
              margin: const EdgeInsets.only(top: 3),
              decoration: BoxDecoration(shape: BoxShape.circle, color: hasItems ? (selected ? cs.onPrimary : cs.primary) : Colors.transparent),
            ),
          ]),
        ),
      ),
    );
  }
}

class _DayView extends StatelessWidget {
  final DateTime day;
  final (List<Issue>, List<Task>) items;
  final bool onlyMine;
  const _DayView({required this.day, required this.items, required this.onlyMine});

  @override
  Widget build(BuildContext context) {
    final d = AppData.instance;
    final (issues, tasks) = items;
    final isToday = DateUtils.isSameDay(day, DateTime.now());
    // On today, also show anything overdue, so nothing slips by.
    final overdue = !isToday
        ? <Task>[]
        : (d.liveTasks
            .where((t) => !t.finished && isOverdue(t.dueDate))
            .where((t) => !onlyMine || t.assigneeId == myUid || d.issue(t.issueId)?.ownerId == myUid)
            .toList()
          ..sort(bySoonestDue));
    final title = isToday ? 'Today · ${DateFormat.MMMMEEEEd().format(day)}' : DateFormat.yMMMMEEEEd().format(day);
    final empty = issues.isEmpty && tasks.isEmpty;

    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
        child: Text(empty ? 'Nothing due this day.' : '${issues.length + tasks.length} due · swipe for other days',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ),
      if (issues.isNotEmpty) ...[
        SectionTitle('Issues due', trailing: Text('${issues.length}')),
        for (final i in issues)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: ListTile(
              leading: const Icon(Icons.assignment),
              title: Text(i.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('Owner: ${i.ownerId == myUid ? 'you' : d.nameOf(i.ownerId)}'),
              trailing: StatusChip(i.status),
              onTap: () => openIssue(context, i.id),
            ),
          ),
      ],
      if (tasks.isNotEmpty) ...[
        SectionTitle('Tasks due', trailing: Text('${tasks.length}')),
        for (final t in tasks) TaskTile(task: t, onTap: () => openTask(context, t.id)),
      ],
      if (overdue.isNotEmpty) ...[
        SectionTitle('Overdue', trailing: Text('${overdue.length}')),
        for (final t in overdue) TaskTile(task: t, onTap: () => openTask(context, t.id)),
      ],
    ]);
  }
}
