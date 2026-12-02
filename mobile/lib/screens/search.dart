import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' show ListenMode;

import '../ai_search.dart';
import '../data.dart';
import '../ui.dart';
import '../voice.dart';
import 'issues.dart';
import 'members.dart';
import 'task.dart';

/// Ask in plain words (typed or spoken): "overdue tasks for Brian", "who can help with the freezer",
/// "unclaimed tasks due this week". Gemini picks the matching issues, tasks and members.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _query = TextEditingController();
  bool _busy = false;
  SearchResult? _result;

  static const _examples = [
    'My overdue tasks',
    'Unclaimed tasks due this week',
    'Anything about the freezer',
    "What is Brian working on?",
    'Holiday events that need volunteers',
  ];

  Future<void> _search([String? text]) async {
    final q = (text ?? _query.text).trim();
    if (q.isEmpty) return;
    if (text != null) _query.text = text;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final r = await AiSearch.search(q);
    if (mounted) {
      setState(() {
        _busy = false;
        _result = r;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('AI Search'), actions: const [MembersButton()]),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.auto_awesome),
              hintText: 'Ask anything, or tap the mic',
              suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                VoiceButton(controller: _query, mode: ListenMode.search, onDone: (t) => _search(t)),
                IconButton(tooltip: 'Search', icon: const Icon(Icons.arrow_forward), onPressed: _busy ? null : () => _search()),
              ]),
            ),
          ),
        ),
        if (_busy) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: LinearProgressIndicator()),
        if (r == null && !_busy) ...[
          const SectionTitle('Try asking'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in _examples) ActionChip(label: Text(e), onPressed: () => _search(e)),
            ]),
          ),
        ],
        if (r != null && !_busy) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(children: [
              Icon(r.usedAi ? Icons.auto_awesome : Icons.text_fields, size: 18, color: cs.primary),
              const SizedBox(width: 6),
              Expanded(child: Text(r.summary.isEmpty ? '${r.hits.length} results' : r.summary)),
            ]),
          ),
          if (!r.usedAi && r.aiError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text('AI search is unavailable right now, so these are plain keyword matches.',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ),
          if (r.hits.isEmpty) const EmptyNote('Nothing matched. Try different words.'),
          for (final h in r.hits) _HitTile(hit: h),
        ],
      ]),
    );
  }
}

class _HitTile extends StatelessWidget {
  final SearchHit hit;
  const _HitTile({required this.hit});

  @override
  Widget build(BuildContext context) {
    final d = AppData.instance;
    switch (hit.type) {
      case HitType.member:
        final m = d.member(hit.id)!;
        return ListTile(
          leading: Avatar(id: m.id, name: m.name),
          title: Text(m.name),
          subtitle: Text(hit.reason),
          onTap: () => openMember(context, m.id),
        );
      case HitType.issue:
        final i = d.issue(hit.id)!;
        return ListTile(
          leading: const Icon(Icons.assignment),
          title: Text(i.title),
          subtitle: Text(hit.reason),
          trailing: StatusChip(i.status),
          onTap: () => openIssue(context, i.id),
        );
      case HitType.task:
        final t = d.tasks.firstWhere((t) => t.id == hit.id);
        final who = t.assigneeId == null ? 'Unclaimed' : (t.assigneeId == myUid ? 'You' : d.nameOf(t.assigneeId));
        return ListTile(
          leading: const Icon(Icons.check_box_outlined),
          title: Text(t.title),
          subtitle: Text('${hit.reason}\n$who · ${dueLabel(t.dueDate)}'),
          isThreeLine: true,
          trailing: StatusChip(t.status),
          onTap: () => openTask(context, t.id),
        );
    }
  }
}
