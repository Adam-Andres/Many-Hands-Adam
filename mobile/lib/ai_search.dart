import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:intl/intl.dart';

import 'data.dart';
import 'models.dart';

/// Gemini model used through Firebase AI Logic (no API key in the app; Firebase handles it).
/// Change this if Google retires the model.
const aiModel = 'gemini-3.5-flash-lite';

enum HitType { issue, task, member }

class SearchHit {
  final HitType type;
  final String id;
  final String reason;
  const SearchHit(this.type, this.id, this.reason);
}

class SearchResult {
  final List<SearchHit> hits;
  final String summary;
  final bool usedAi;
  final String? aiError;
  const SearchResult(this.hits, this.summary, {required this.usedAi, this.aiError});
}

/// Natural-language search over everything the member can see.
/// Gemini reads a compact catalog of issues, tasks and members and picks the matches;
/// if AI isn't available (not enabled, offline, quota), a keyword search answers instead.
class AiSearch {
  static GenerativeModel? _model;

  static GenerativeModel get _gemini => _model ??= FirebaseAI.googleAI().generativeModel(
        model: aiModel,
        generationConfig: GenerationConfig(
          temperature: 0,
          responseMimeType: 'application/json',
          responseSchema: Schema.object(properties: {
            'summary': Schema.string(description: 'One short sentence describing what was found.'),
            'results': Schema.array(
              items: Schema.object(properties: {
                'type': Schema.enumString(enumValues: ['issue', 'task', 'member']),
                'id': Schema.string(),
                'reason': Schema.string(description: 'Why this matches, under 12 words.'),
              }),
            ),
          }),
        ),
      );

  static String _catalog() {
    final d = AppData.instance;
    final b = StringBuffer();
    for (final m in d.members) {
      b.writeln('member|${m.id}|${m.name}|${m.email}|${m.phone}');
    }
    for (final i in d.issues) {
      b.writeln('issue|${i.id}|${i.title}|status=${i.status}|due=${i.dueDate == null ? '' : dayString(i.dueDate!)}'
          '|owner=${d.nameOf(i.ownerId)}|${_short(i.description)}');
    }
    for (final t in d.liveTasks) {
      b.writeln('task|${t.id}|${t.title}|status=${t.status}|due=${t.dueDate == null ? '' : dayString(t.dueDate!)}'
          '|assignee=${t.assigneeId == null ? 'UNCLAIMED' : d.nameOf(t.assigneeId)}'
          '|issue=${d.issue(t.issueId)?.title ?? ''}|${_short(t.description)}');
    }
    return b.toString();
  }

  static String _short(String s) {
    final one = s.replaceAll(RegExp(r'\s+'), ' ').replaceAll('|', '/');
    return one.length > 90 ? '${one.substring(0, 90)}…' : one;
  }

  static Future<SearchResult> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const SearchResult([], '', usedAi: false);
    try {
      return await _aiSearch(q);
    } catch (e) {
      final kw = keywordSearch(q);
      return SearchResult(kw.hits, kw.summary, usedAi: false, aiError: e.toString());
    }
  }

  static Future<SearchResult> _aiSearch(String q) async {
    final d = AppData.instance;
    final me = d.member(myUid);
    final today = DateTime.now();
    final prompt = '''
You are the search engine of "Many Hands", a volunteer coordination app for a community food bank.
Today is ${DateFormat('EEEE, yyyy-MM-dd').format(today)}. The person searching is ${me?.name ?? 'a member'} (member id $myUid); "me", "my" and "I" mean them.

Find the catalog items that best answer the search below. Understand intent, synonyms and typos
(e.g. "overdue" = due before today and not done/resolved; "unclaimed" or "needs a volunteer" = assignee UNCLAIMED;
"this week" = due within 7 days; a person's name can mean their tasks, their issues or the member).
Return at most 20 results, best first, using only ids that appear in the catalog. Return an empty list if nothing fits.

Catalog (type|id|title or name|details...):
${_catalog()}
Search: "$q"''';
    final res = await _gemini.generateContent([Content.text(prompt)]);
    final json = jsonDecode(res.text ?? '{}') as Map<String, dynamic>;
    final hits = <SearchHit>[];
    final seen = <String>{};
    for (final r in (json['results'] as List? ?? const [])) {
      final type = switch (r['type']) { 'issue' => HitType.issue, 'task' => HitType.task, 'member' => HitType.member, _ => null };
      final id = r['id'] as String?;
      if (type == null || id == null || !seen.add('$type$id')) continue;
      final exists = switch (type) {
        HitType.issue => d.issue(id) != null,
        HitType.task => d.tasks.any((t) => t.id == id),
        HitType.member => d.member(id) != null,
      };
      if (exists) hits.add(SearchHit(type, id, (r['reason'] as String?) ?? ''));
    }
    return SearchResult(hits, (json['summary'] as String?) ?? '', usedAi: true);
  }

  /// Plain keyword matching, used when AI isn't available.
  static SearchResult keywordSearch(String q) {
    final d = AppData.instance;
    final words = q.toLowerCase().split(RegExp(r'\W+')).where((w) => w.length > 1).toList();
    int score(String text) {
      final t = text.toLowerCase();
      return words.where(t.contains).length;
    }

    final scored = <(int, SearchHit)>[];
    for (final m in d.members) {
      final s = score('${m.name} ${m.email} ${m.phone}');
      if (s > 0) scored.add((s + 1, SearchHit(HitType.member, m.id, 'Member')));
    }
    for (final i in d.issues) {
      final s = score('${i.title} ${i.description}');
      if (s > 0) scored.add((s, SearchHit(HitType.issue, i.id, 'Matches issue text')));
    }
    for (final t in d.liveTasks) {
      final s = score('${t.title} ${t.description} ${d.nameOf(t.assigneeId)}');
      if (s > 0) scored.add((s, SearchHit(HitType.task, t.id, 'Matches task text')));
    }
    scored.sort((a, b) => b.$1.compareTo(a.$1));
    final hits = scored.take(30).map((e) => e.$2).toList();
    return SearchResult(hits, hits.isEmpty ? 'No keyword matches.' : '${hits.length} keyword matches.', usedAi: false);
  }
}
