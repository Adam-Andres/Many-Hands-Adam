import 'package:flutter/material.dart';

import 'data.dart';
import 'models.dart';
import 'ui.dart';
import 'voice.dart';

/// Comments on a task or an issue: authors can edit and delete their own; admins can delete
/// issue comments too (as the rules allow).
class CommentList extends StatefulWidget {
  final CommentThread thread;
  const CommentList({super.key, required this.thread});
  @override
  State<CommentList> createState() => _CommentListState();
}

class _CommentListState extends State<CommentList> {
  // One listener for the life of the screen, not a new one on every rebuild.
  late Stream<List<Comment>> _stream = widget.thread.watch();

  @override
  void didUpdateWidget(CommentList old) {
    super.didUpdateWidget(old);
    if (old.thread.parentId != widget.thread.parentId) _stream = widget.thread.watch();
  }

  CommentThread get thread => widget.thread;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Comment>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) return ErrorNote(friendlyError(snap.error!));
        if (!snap.hasData) return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return const EmptyNote('No comments yet. Ask a question or post an update.');
        final d = AppData.instance;
        final adminCanDelete = d.isAdmin && thread.collection == 'issueComments';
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
              trailing: (c.authorId == myUid || adminCanDelete)
                  ? PopupMenuButton<String>(
                      tooltip: 'Comment options',
                      onSelected: (v) async {
                        if (v == 'edit') {
                          final text = await _editDialog(context, c.text);
                          if (text != null && context.mounted) await runAction(context, () => thread.edit(c.id, text));
                        } else if (await confirm(context, 'Delete this comment?', c.text) && context.mounted) {
                          await runAction(context, () => thread.delete(c.id));
                        }
                      },
                      itemBuilder: (_) => [
                        if (c.authorId == myUid) const PopupMenuItem(value: 'edit', child: Text('Edit')),
                        const PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    )
                  : null,
            ),
        ]);
      },
    );
  }

  Future<String?> _editDialog(BuildContext context, String current) {
    final c = TextEditingController(text: current);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit comment'),
        content: TextField(
          controller: c,
          minLines: 2,
          maxLines: 6,
          maxLength: 2000,
          decoration: InputDecoration(suffixIcon: VoiceButton(controller: c)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final t = c.text.trim();
              if (t.isNotEmpty) Navigator.pop(ctx, t);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

/// A one-line composer with a mic button and a send button.
class Composer extends StatefulWidget {
  final String hint;
  final Future<void> Function(String text) onSend;
  const Composer({super.key, required this.hint, required this.onSend});
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final _text = TextEditingController();
  bool _busy = false;

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    setState(() => _busy = true);
    if (await runAction(context, () => widget.onSend(text))) _text.clear();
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
                decoration: InputDecoration(hintText: widget.hint, isDense: true, suffixIcon: VoiceButton(controller: _text)),
              ),
            ),
            IconButton.filled(tooltip: 'Send', onPressed: _busy ? null : _send, icon: const Icon(Icons.send)),
          ]),
        ),
      );
}
