import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'data.dart';
import 'models.dart';

String firstName(String name) => name.trim().split(RegExp(r'\s+')).first;

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
}

/// Due-date label like the web app: "Overdue · Nov 20", "Due today", "Due Dec 3".
String dueLabel(DateTime? due) {
  if (due == null) return 'No due date';
  final today = DateUtils.dateOnly(DateTime.now());
  final days = DateUtils.dateOnly(due).difference(today).inDays;
  final fmt = DateFormat.MMMd().format(due);
  if (days < 0) return 'Overdue · $fmt';
  if (days == 0) return 'Due today';
  if (days == 1) return 'Due tomorrow';
  return 'Due $fmt';
}

bool isOverdue(DateTime? due) =>
    due != null && DateUtils.dateOnly(due).isBefore(DateUtils.dateOnly(DateTime.now()));

String formatWhen(DateTime? t) => t == null ? 'just now' : DateFormat.MMMd().add_jm().format(t);

class Avatar extends StatelessWidget {
  final String id, name;
  final double size;
  const Avatar({super.key, required this.id, required this.name, this.size = 40});

  @override
  Widget build(BuildContext context) {
    // A stable color per person, from their id.
    final hue = (id.codeUnits.fold<int>(0, (a, c) => a * 31 + c) % 360).toDouble();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = HSLColor.fromAHSL(1, hue, 0.45, dark ? 0.35 : 0.75).toColor();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: bg,
      child: Text(initials(name),
          style: TextStyle(fontSize: size * 0.38, fontWeight: FontWeight.w600, color: dark ? Colors.white : Colors.black87)),
    );
  }
}

class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (label, bg, fg) = switch (status) {
      'open' => ('Open', cs.primaryContainer, cs.onPrimaryContainer),
      'in_progress' => ('In progress', cs.tertiaryContainer, cs.onTertiaryContainer),
      'resolved' => ('Resolved', cs.surfaceContainerHighest, cs.onSurfaceVariant),
      'todo' => ('To do', cs.secondaryContainer, cs.onSecondaryContainer),
      'doing' => ('Doing', cs.tertiaryContainer, cs.onTertiaryContainer),
      'done' => ('Done', cs.surfaceContainerHighest, cs.onSurfaceVariant),
      _ => (status, cs.surfaceContainerHighest, cs.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class DueText extends StatelessWidget {
  final DateTime? due;
  final bool finished;
  const DueText(this.due, {super.key, this.finished = false});

  @override
  Widget build(BuildContext context) {
    final late = !finished && isOverdue(due);
    return Text(dueLabel(due),
        style: TextStyle(
            fontSize: 13,
            color: late ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: late ? FontWeight.w600 : FontWeight.normal));
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
          ?trailing,
        ]),
      );
}

class EmptyNote extends StatelessWidget {
  final String text;
  const EmptyNote(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}

class ErrorNote extends StatelessWidget {
  final String? text;
  const ErrorNote(this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    if (text == null || text!.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(12)),
      child: Text(text!, style: TextStyle(color: cs.onErrorContainer)),
    );
  }
}

void showSnack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Runs an action, showing a friendly error in a snackbar if it fails. Returns true on success.
Future<bool> runAction(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e));
    return false;
  }
}

Future<bool> confirm(BuildContext context, String title, String body, {String yes = 'Delete', bool danger = true}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Phone numbers are stored as "(555) 123-4567" (the rules check this format).
String formatPhone(String input) {
  final d = input.replaceAll(RegExp(r'\D'), '');
  final digits = d.length > 10 ? d.substring(d.length - 10) : d;
  if (digits.isEmpty) return '';
  if (digits.length <= 3) return '($digits';
  if (digits.length <= 6) return '(${digits.substring(0, 3)}) ${digits.substring(3)}';
  return '(${digits.substring(0, 3)}) ${digits.substring(3, 6)}-${digits.substring(6)}';
}

bool validPhone(String s) => RegExp(r'^\(\d{3}\) \d{3}-\d{4}$').hasMatch(s);

/// Small helper for list rows that show a task.
class TaskTile extends StatelessWidget {
  final Task task;
  final bool showIssue, showAssignee;
  final VoidCallback onTap;
  final Widget? trailing;
  const TaskTile({super.key, required this.task, required this.onTap, this.showIssue = true, this.showAssignee = true, this.trailing});

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    final who = task.assigneeId == null
        ? 'Unclaimed'
        : task.assigneeId == myUid
            ? 'You'
            : data.nameOf(task.assigneeId);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        onTap: onTap,
        title: Text(task.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (showIssue) Text(data.issue(task.issueId)?.title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            DueText(task.dueDate, finished: task.finished),
            if (showAssignee) Text('· $who', style: const TextStyle(fontSize: 13)),
          ]),
        ]),
        trailing: trailing ?? StatusChip(task.status),
      ),
    );
  }
}
