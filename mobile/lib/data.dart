import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'models.dart';

final db = FirebaseFirestore.instance;
final auth = FirebaseAuth.instance;

String get myUid => auth.currentUser!.uid;

/// Live copies of the shared collections. A community is small (hundreds of docs),
/// so the app keeps everything in memory, like the web app's DataProvider.
class AppData extends ChangeNotifier {
  AppData._();
  static final instance = AppData._();

  List<Member> members = [];
  List<Issue> issues = [];
  List<Task> tasks = [];
  bool isAdmin = false; // admins/{uid} exists; set up in the Firebase console only
  bool loaded = false;
  final _subs = <StreamSubscription>[];
  final _got = <String>{};

  Map<String, Member> _memberById = {};
  Map<String, Issue> _issueById = {};

  void start() {
    if (_subs.isNotEmpty) return;
    void ready(String what) {
      _got.add(what);
      loaded = _got.length == 3;
      notifyListeners();
    }

    _subs.add(db.collection('members').snapshots().listen((s) {
      members = s.docs.map((d) => Member(d.id, d.data())).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _memberById = {for (final m in members) m.id: m};
      ready('members');
    }, onError: (_) {}));
    _subs.add(db.collection('issues').snapshots().listen((s) {
      issues = s.docs.map((d) => Issue(d.id, d.data())).toList()
        ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
      _issueById = {for (final i in issues) i.id: i};
      ready('issues');
    }, onError: (_) {}));
    _subs.add(db.collection('tasks').snapshots().listen((s) {
      tasks = s.docs.map((d) => Task(d.id, d.data())).toList()..sort(bySoonestDue);
      ready('tasks');
    }, onError: (_) {}));
    _subs.add(db.collection('admins').doc(myUid).snapshots().listen((s) {
      isAdmin = s.exists;
      notifyListeners();
    }, onError: (_) {}));
  }

  Future<void> stop() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    _got.clear();
    loaded = false;
    isAdmin = false;
    members = [];
    issues = [];
    tasks = [];
  }

  Member? member(String? id) => id == null ? null : _memberById[id];
  String nameOf(String? id) => member(id)?.name ?? 'A former member';
  Issue? issue(String id) => _issueById[id];

  /// Tasks whose issue still exists (a deleted issue hides its leftover tasks, as on the web).
  List<Task> get liveTasks => tasks.where((t) => _issueById.containsKey(t.issueId)).toList();
  List<Task> tasksOf(String issueId) => tasks.where((t) => t.issueId == issueId).toList();
}

// ---------------------------------------------------------------- writes
// Every write matches what firestore.rules accepts; field names must stay exactly as they are.

Future<void> saveNewMember(String uid, {required String name, required String phone, required String email}) =>
    db.collection('members').doc(uid).set({
      'name': name,
      'email': email,
      'phone': phone,
      'createdAt': FieldValue.serverTimestamp(),
    });

Future<void> updateMember({required String name, required String phone}) =>
    db.collection('members').doc(myUid).update({'name': name, 'phone': phone});

Future<String> createIssue({required String title, required String description, required String status, String? dueDate}) async {
  final ref = await db.collection('issues').add({
    'title': title,
    'description': description,
    'status': status,
    'dueDate': dueDate,
    'ownerId': myUid,
    'createdAt': FieldValue.serverTimestamp(),
  });
  return ref.id;
}

Future<void> updateIssue(String id, {required String title, required String description, required String status, String? dueDate}) =>
    db.collection('issues').doc(id).update({'title': title, 'description': description, 'status': status, 'dueDate': dueDate});

Future<void> deleteIssue(String id) => db.collection('issues').doc(id).delete();

Future<String> createTask({
  required String issueId,
  required String title,
  required String description,
  required String status,
  String? assigneeId,
  String? dueDate,
}) async {
  final ref = await db.collection('tasks').add({
    'issueId': issueId,
    'title': title,
    'description': description,
    'status': status,
    'assigneeId': assigneeId,
    'dueDate': dueDate,
    'createdBy': myUid,
    'createdAt': FieldValue.serverTimestamp(),
  });
  return ref.id;
}

Future<void> updateTask(String id, Map<String, dynamic> patch) => db.collection('tasks').doc(id).update(patch);

/// Take an unclaimed task. A transaction so two people can't both take it.
Future<void> takeTask(String id) => db.runTransaction((tx) async {
      final ref = db.collection('tasks').doc(id);
      final snap = await tx.get(ref);
      if (snap.data()?['assigneeId'] != null) {
        throw const AppException('Someone else just took this task.');
      }
      tx.update(ref, {'assigneeId': myUid});
    });

Future<void> deleteTask(String id) => db.collection('tasks').doc(id).delete();

/// Where a comment thread lives: task comments ("comments", keyed by taskId) or
/// issue discussion ("issueComments", keyed by issueId). Same shape and rules otherwise.
class CommentThread {
  final String collection, keyField, parentId;
  const CommentThread.task(this.parentId) : collection = 'comments', keyField = 'taskId';
  const CommentThread.issue(this.parentId) : collection = 'issueComments', keyField = 'issueId';

  Stream<List<Comment>> watch() => db
      .collection(collection)
      .where(keyField, isEqualTo: parentId)
      .snapshots()
      .map((s) => s.docs.map((d) => Comment(d.id, d.data())).toList()
        ..sort((a, b) => (a.createdAt ?? DateTime(9999)).compareTo(b.createdAt ?? DateTime(9999))));

  Future<void> add(String text) => db.collection(collection).add({
        keyField: parentId,
        'authorId': myUid,
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });

  Future<void> edit(String id, String text) => db.collection(collection).doc(id).update({'text': text});
  Future<void> delete(String id) => db.collection(collection).doc(id).delete();
}

/// Deletes the signed-in person's account: puts their unfinished tasks back to Unclaimed,
/// deletes their profile, then their login. Needs the password (Firebase wants a recent login).
Future<void> deleteMyAccount(String password) async {
  final user = auth.currentUser!;
  await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: password));
  final batch = db.batch();
  for (final t in AppData.instance.tasks.where((t) => t.assigneeId == user.uid && !t.finished)) {
    batch.update(db.collection('tasks').doc(t.id), {'assigneeId': null, 'status': 'todo'});
  }
  batch.delete(db.collection('members').doc(user.uid));
  await batch.commit();
  await user.delete();
}

// ---------------------------------------------------------------- errors

class AppException implements Exception {
  final String message;
  const AppException(this.message);
  @override
  String toString() => message;
}

/// A plain-English message for any error, never Firebase's own technical text.
String friendlyError(Object e) {
  if (e is AppException) return e.message;
  if (e is FirebaseAuthException) {
    // Codes differ by platform and Firebase version ("auth/invalid-credential",
    // "INVALID_LOGIN_CREDENTIALS", ...), so normalise before matching.
    final code = e.code.toLowerCase().replaceFirst('auth/', '').replaceAll('_', '-');
    final msg = (e.message ?? '').toUpperCase();
    if (msg.contains('INVALID_LOGIN_CREDENTIALS') || msg.contains('INVALID_PASSWORD') || msg.contains('EMAIL_NOT_FOUND')) {
      return wrongLogin;
    }
    return switch (code) {
      'wrong-password' || 'invalid-credential' || 'invalid-login-credentials' || 'user-not-found' || 'invalid-password' =>
        wrongLogin,
      'invalid-email' || 'missing-email' => "That doesn't look like an email address. Check it and try again.",
      'missing-password' => 'Enter your password.',
      'channel-error' => 'Enter your email and password.',
      'user-disabled' => 'This account has been turned off. Contact the organizers if you think this is a mistake.',
      'email-already-in-use' => 'That email already has an account. Try logging in instead.',
      'weak-password' => 'That password is too weak. Use at least 8 characters.',
      'too-many-requests' => 'Too many tries. Wait a few minutes, then try again, or reset your password.',
      'network-request-failed' => "Can't reach the server. Check your internet connection and try again.",
      'requires-recent-login' => 'For your security, please log out and back in, then try again.',
      'operation-not-allowed' => 'Logging in with email and password is turned off for this app. Contact the organizers.',
      _ => "We couldn't log you in right now. Please try again.",
    };
  }
  if (e is FirebaseException) {
    return switch (e.code) {
      'permission-denied' => "You don't have permission to do that.",
      'unavailable' || 'deadline-exceeded' => "Can't reach the server. Check your internet connection and try again.",
      'not-found' => 'That item no longer exists. It may have been deleted.',
      'already-exists' => 'That already exists.',
      'resource-exhausted' => 'The app is busy right now. Wait a minute, then try again.',
      'unauthenticated' => 'Your session ended. Please log in again.',
      _ => 'Something went wrong. Please try again.',
    };
  }
  return 'Something went wrong. Please try again.';
}

const wrongLogin = "That email and password don't match. Check them and try again, or tap \"Forgot password?\".";
