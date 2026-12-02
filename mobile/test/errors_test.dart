import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:many_hands/data.dart';

void main() {
  test('every way Firebase reports a wrong login gets the same friendly message', () {
    for (final code in ['wrong-password', 'invalid-credential', 'user-not-found', 'INVALID_LOGIN_CREDENTIALS', 'auth/invalid-credential']) {
      expect(friendlyError(FirebaseAuthException(code: code)), wrongLogin, reason: code);
    }
    // Some platforms put the real reason only in the message.
    expect(friendlyError(FirebaseAuthException(code: 'unknown', message: 'INVALID_LOGIN_CREDENTIALS')), wrongLogin);
  });

  test("Firebase's own technical text is never shown", () {
    const raw = '[firebase_auth/internal-error] An internal error has occurred. [ ERROR_XYZ ]';
    final authMsg = friendlyError(FirebaseAuthException(code: 'internal-error', message: raw));
    final dbMsg = friendlyError(FirebaseException(plugin: 'cloud_firestore', code: 'internal', message: raw));
    expect(authMsg, isNot(contains('firebase')));
    expect(dbMsg, isNot(contains('firebase')));
    expect(authMsg, isNotEmpty);
  });

  test('common cases', () {
    expect(friendlyError(FirebaseAuthException(code: 'too-many-requests')), contains('Too many tries'));
    expect(friendlyError(FirebaseAuthException(code: 'network-request-failed')), contains("Can't reach the server"));
    expect(friendlyError(FirebaseAuthException(code: 'channel-error')), 'Enter your email and password.');
    expect(friendlyError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')), contains('permission'));
  });
}
