import 'package:flutter/material.dart';

import '../chat_data.dart';
import '../comments.dart';
import '../data.dart';
import '../ui.dart';
import '../voice.dart';
import 'members.dart';

/// Chat tab: public rooms everyone can read and post in, and private one-to-one messages.
class ChatPage extends StatelessWidget {
  const ChatPage({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Chat'),
            actions: const [MembersButton()],
            bottom: const TabBar(tabs: [Tab(text: 'Rooms'), Tab(text: 'Messages')]),
          ),
          body: const TabBarView(children: [_RoomsTab(), _MessagesTab()]),
        ),
      );
}

// ---------------------------------------------------------------- rooms

class _RoomsTab extends StatelessWidget {
  const _RoomsTab();

  Future<void> _newRoom(BuildContext context) async {
    final name = TextEditingController(), desc = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('New chat room'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: 60, decoration: InputDecoration(labelText: 'Name', suffixIcon: VoiceButton(controller: name))),
          TextField(controller: desc, maxLength: 280, decoration: InputDecoration(labelText: 'What is it for? (optional)', suffixIcon: VoiceButton(controller: desc))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, name.text.trim().isNotEmpty), child: const Text('Create')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    String? id;
    final done = await runAction(context, () async => id = await createRoom(name.text, desc.text));
    if (done && context.mounted) {
      final room = ChatRoom(id!, {'name': name.text.trim(), 'description': desc.text.trim(), 'createdBy': myUid});
      Navigator.push(context, MaterialPageRoute(builder: (_) => RoomPage(room: room)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'new-room',
          onPressed: () => _newRoom(context),
          icon: const Icon(Icons.add_comment),
          label: const Text('New room'),
        ),
        body: StreamBuilder<List<ChatRoom>>(
          stream: chatRooms(),
          builder: (context, snap) {
            if (snap.hasError) return ErrorNote(friendlyError(snap.error!));
            final rooms = [const ChatRoom.general(), ...?snap.data];
            return ListView(padding: const EdgeInsets.only(bottom: 88), children: [
              for (final r in rooms)
                ListTile(
                  leading: CircleAvatar(child: Icon(r.builtIn ? Icons.forum : Icons.tag)),
                  title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(r.description.isEmpty ? 'Started by ${AppData.instance.nameOf(r.createdBy)}' : r.description,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RoomPage(room: r))),
                ),
              if (!snap.hasData) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
            ]);
          },
        ),
      );
}

class RoomPage extends StatelessWidget {
  final ChatRoom room;
  const RoomPage({super.key, required this.room});

  @override
  Widget build(BuildContext context) {
    final d = AppData.instance;
    final canClose = !room.builtIn && (room.createdBy == myUid || d.isAdmin);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(room.name),
          if (room.description.isNotEmpty) Text(room.description, style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis),
        ]),
        actions: [
          if (canClose)
            IconButton(
              tooltip: 'Close room',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Close this room?', 'Nobody will be able to read or post in it anymore.', yes: 'Close')) return;
                if (context.mounted && await runAction(context, () => deleteRoom(room.id)) && context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: MessageList(
            stream: roomMessages(room.id),
            showNames: true,
            canDelete: (m) => m.senderId == myUid || d.isAdmin,
            onDelete: (m) => deleteRoomMessage(room.id, m.id),
            emptyText: 'No messages yet. Say hello!',
          ),
        ),
        Composer(hint: 'Message ${room.name}', onSend: (t) => sendRoomMessage(room.id, t)),
      ]),
    );
  }
}

// ---------------------------------------------------------------- direct messages

class _MessagesTab extends StatelessWidget {
  const _MessagesTab();

  Future<void> _newMessage(BuildContext context) async {
    final d = AppData.instance;
    final pick = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, scroll) => ListView(controller: scroll, children: [
          const Padding(padding: EdgeInsets.all(16), child: Text('Message someone', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
          for (final m in d.members.where((m) => m.id != myUid))
            ListTile(leading: Avatar(id: m.id, name: m.name), title: Text(m.name), onTap: () => Navigator.pop(c, m.id)),
        ]),
      ),
    );
    if (pick != null && context.mounted) await startConversation(context, pick);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'new-dm',
          onPressed: () => _newMessage(context),
          icon: const Icon(Icons.edit),
          label: const Text('New message'),
        ),
        body: StreamBuilder<List<Conversation>>(
          stream: myConversations(),
          builder: (context, snap) {
            if (snap.hasError) return ErrorNote(friendlyError(snap.error!));
            if (!snap.hasData) return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
            final list = snap.data!.where((c) => c.lastMessage.isNotEmpty).toList();
            if (list.isEmpty) return const EmptyNote('No messages yet. Tap "New message" to start one.');
            final d = AppData.instance;
            return ListView(padding: const EdgeInsets.only(bottom: 88), children: [
              for (final c in list)
                ListTile(
                  leading: Avatar(id: c.otherId, name: d.nameOf(c.otherId)),
                  title: Text(d.nameOf(c.otherId), style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${c.lastSenderId == myUid ? 'You: ' : ''}${c.lastMessage}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Text(formatWhen(c.updatedAt), style: const TextStyle(fontSize: 11)),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ConversationPage(conversationId: c.id, otherId: c.otherId))),
                ),
            ]);
          },
        ),
      );
}

/// Opens (creating if needed) the private conversation with [otherUid].
Future<void> startConversation(BuildContext context, String otherUid) async {
  String? id;
  if (await runAction(context, () async => id = await openConversation(otherUid)) && context.mounted) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => ConversationPage(conversationId: id!, otherId: otherUid)));
  }
}

class ConversationPage extends StatelessWidget {
  final String conversationId, otherId;
  const ConversationPage({super.key, required this.conversationId, required this.otherId});

  @override
  Widget build(BuildContext context) {
    final name = AppData.instance.nameOf(otherId);
    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          onTap: () => openMember(context, otherId),
          child: Row(children: [Avatar(id: otherId, name: name, size: 32), const SizedBox(width: 10), Flexible(child: Text(name))]),
        ),
      ),
      body: Column(children: [
        Expanded(
          child: MessageList(
            stream: conversationMessages(conversationId),
            showNames: false,
            emptyText: 'Only you and ${firstName(name)} can see these messages.',
          ),
        ),
        Composer(hint: 'Message ${firstName(name)}', onSend: (t) => sendDirectMessage(conversationId, t)),
      ]),
    );
  }
}

// ---------------------------------------------------------------- shared message list

class MessageList extends StatelessWidget {
  final Stream<List<ChatMessage>> stream;
  final bool showNames;
  final bool Function(ChatMessage)? canDelete;
  final Future<void> Function(ChatMessage)? onDelete;
  final String emptyText;
  const MessageList({super.key, required this.stream, required this.showNames, required this.emptyText, this.canDelete, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final d = AppData.instance;
    return StreamBuilder<List<ChatMessage>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Padding(padding: const EdgeInsets.all(16), child: ErrorNote(friendlyError(snap.error!))));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final msgs = snap.data!.reversed.toList(); // newest at the bottom with a reversed list
        if (msgs.isEmpty) return Center(child: EmptyNote(emptyText));
        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          itemCount: msgs.length,
          itemBuilder: (_, n) {
            final m = msgs[n];
            final mine = m.senderId == myUid;
            final bubble = Container(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: mine ? cs.primary : cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (showNames && !mine)
                  Text(d.nameOf(m.senderId), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary)),
                Text(m.text, style: TextStyle(color: mine ? cs.onPrimary : cs.onSurface)),
                Text(formatWhen(m.createdAt), style: TextStyle(fontSize: 10, color: mine ? cs.onPrimary.withValues(alpha: 0.8) : cs.onSurfaceVariant)),
              ]),
            );
            final deletable = canDelete?.call(m) ?? false;
            return Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: GestureDetector(
                onLongPress: deletable
                    ? () async {
                        if (await confirm(context, 'Delete this message?', m.text) && context.mounted) {
                          await runAction(context, () => onDelete!(m));
                        }
                      }
                    : null,
                child: bubble,
              ),
            );
          },
        );
      },
    );
  }
}
