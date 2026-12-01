import 'package:cloud_firestore/cloud_firestore.dart';

import 'data.dart';
import 'models.dart';

// Same documents and transactions as the web app's src/lib/chat.js and public-chat.js;
// firestore.rules checks these shapes exactly, so field names must not change.

const maxMessageLength = 2000;

class ChatMessage {
  final String id, senderId, text;
  final DateTime? createdAt;
  ChatMessage(this.id, Json d)
      : senderId = d['senderId'] ?? '',
        text = d['text'] ?? '',
        createdAt = (d['createdAt'] as Timestamp?)?.toDate();
}

Stream<List<ChatMessage>> _messages(CollectionReference<Json> col) => col
    .orderBy('createdAt')
    .snapshots()
    .map((s) => s.docs.map((d) => ChatMessage(d.id, d.data())).toList());

String _cleanText(String value) {
  final text = value.trim();
  if (text.isEmpty || text.length > maxMessageLength) {
    throw const AppException('Enter a message up to 2000 characters.');
  }
  return text;
}

// ---------------------------------------------------------------- direct messages

class Conversation {
  final String id, lastMessage;
  final List<String> participantIds;
  final String? lastSenderId;
  final DateTime? updatedAt;
  Conversation(this.id, Json d)
      : participantIds = List<String>.from(d['participantIds'] ?? const []),
        lastMessage = d['lastMessage'] ?? '',
        lastSenderId = d['lastSenderId'],
        updatedAt = (d['updatedAt'] as Timestamp?)?.toDate();

  String get otherId => participantIds.firstWhere((id) => id != myUid, orElse: () => '');
}

/// Conversation id for two members, built exactly like the web app (sorted, URL-encoded, joined by "~").
String conversationIdFor(String a, String b) {
  if (a.isEmpty || b.isEmpty || a == b) throw const AppException('A conversation needs two different members.');
  final ids = [a, b]..sort();
  return ids.map((id) => Uri.encodeComponent(id).replaceAll('~', '%7E')).join('~');
}

Stream<List<Conversation>> myConversations() => db
    .collection('conversations')
    .where('participantIds', arrayContains: myUid)
    .snapshots()
    .map((s) => s.docs.map((d) => Conversation(d.id, d.data())).toList()
      ..sort((x, y) => (y.updatedAt ?? DateTime(0)).compareTo(x.updatedAt ?? DateTime(0))));

Stream<List<ChatMessage>> conversationMessages(String id) =>
    _messages(db.collection('conversations').doc(id).collection('messages'));

/// Creates the conversation with [otherUid] if it doesn't exist yet. Returns its id.
Future<String> openConversation(String otherUid) async {
  final id = conversationIdFor(myUid, otherUid);
  final participantIds = [myUid, otherUid]..sort();
  final ref = db.collection('conversations').doc(id);
  await db.runTransaction((tx) async {
    final snap = await tx.get(ref);
    if (snap.exists) return;
    tx.set(ref, {
      'participantIds': participantIds,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessage': '',
      'lastMessageId': null,
      'lastSenderId': null,
    });
  });
  return id;
}

/// Writes the message and the conversation's "last message" together, as the rules require.
Future<void> sendDirectMessage(String conversationId, String value) async {
  final text = _cleanText(value);
  final convRef = db.collection('conversations').doc(conversationId);
  final msgRef = convRef.collection('messages').doc();
  await db.runTransaction((tx) async {
    final snap = await tx.get(convRef);
    final ids = List<String>.from(snap.data()?['participantIds'] ?? const []);
    if (!snap.exists || !ids.contains(myUid)) throw const AppException('You cannot send a message in this conversation.');
    tx.set(msgRef, {'senderId': myUid, 'text': text, 'createdAt': FieldValue.serverTimestamp()});
    tx.update(convRef, {
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessage': text,
      'lastMessageId': msgRef.id,
      'lastSenderId': myUid,
    });
  });
}

// ---------------------------------------------------------------- public rooms

const generalRoomId = 'general';

class ChatRoom {
  final String id, name, description;
  final String? createdBy;
  final DateTime? createdAt;
  final bool builtIn;
  ChatRoom(this.id, Json d)
      : name = d['name'] ?? '',
        description = d['description'] ?? '',
        createdBy = d['createdBy'],
        createdAt = (d['createdAt'] as Timestamp?)?.toDate(),
        builtIn = false;
  const ChatRoom.general()
      : id = generalRoomId,
        name = 'General',
        description = 'Anything about the community.',
        createdBy = null,
        createdAt = null,
        builtIn = true;
}

/// Member-made rooms, oldest first. The built-in General room has no document; callers show it first.
Stream<List<ChatRoom>> chatRooms() => db.collection('chatRooms').snapshots().map((s) =>
    s.docs.map((d) => ChatRoom(d.id, d.data())).toList()
      ..sort((a, b) => (a.createdAt ?? DateTime.now()).compareTo(b.createdAt ?? DateTime.now())));

Stream<List<ChatMessage>> roomMessages(String roomId) =>
    _messages(db.collection('chatRooms').doc(roomId).collection('messages'));

Future<String> createRoom(String name, String description) async {
  final ref = await db.collection('chatRooms').add({
    'name': name.trim(),
    'description': description.trim(),
    'createdBy': myUid,
    'createdAt': FieldValue.serverTimestamp(),
  });
  return ref.id;
}

Future<void> deleteRoom(String roomId) => db.collection('chatRooms').doc(roomId).delete();

Future<void> sendRoomMessage(String roomId, String value) => db
    .collection('chatRooms')
    .doc(roomId)
    .collection('messages')
    .add({'senderId': myUid, 'text': _cleanText(value), 'createdAt': FieldValue.serverTimestamp()});

Future<void> deleteRoomMessage(String roomId, String messageId) =>
    db.collection('chatRooms').doc(roomId).collection('messages').doc(messageId).delete();
