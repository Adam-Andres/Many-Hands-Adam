import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

// Firebase project "community-dd944" (our own back end, not Jacob's live "tasks-f16b8").
// These values are public by design: security comes from firestore.rules.
//
// ANDROID / IOS APP IDS: until Android and iOS apps are registered in the Firebase console
// (Project settings > Your apps > Add app), both platforms reuse the web app id, which is
// enough for Auth, Firestore and AI Logic. After registering, paste the real ids below.
const _apiKey = 'AIzaSyAPz91sihhQVXQ0eMqdqUXehkTrHs16CNg';
const _projectId = 'community-dd944';
const _senderId = '1098637905489';
const _webAppId = '1:1098637905489:web:88770b312ba258017bb270';

const androidAppId = _webAppId; // replace with 1:1098637905489:android:...
const iosAppId = _webAppId; // replace with 1:1098637905489:ios:...

FirebaseOptions get firebaseOptions {
  FirebaseOptions base(String appId) => FirebaseOptions(
        apiKey: _apiKey,
        appId: appId,
        messagingSenderId: _senderId,
        projectId: _projectId,
        authDomain: 'community-dd944.firebaseapp.com',
        storageBucket: 'community-dd944.firebasestorage.app',
        iosBundleId: 'com.manyhands.manyHands',
      );
  if (kIsWeb) return base(_webAppId);
  return switch (defaultTargetPlatform) {
    TargetPlatform.iOS || TargetPlatform.macOS => base(iosAppId),
    _ => base(androidAppId),
  };
}

// Shown at the top of the home screen.
const communityName = 'Eastside Community Food Bank';
