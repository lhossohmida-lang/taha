// File generated based on google-services.json
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        return linux;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyANrn3arcICJU7W0Jo9pXHxk-B1ON6EvPQ',
    appId: '1:882027819062:web:placeholder', // placeholder for web
    messagingSenderId: '882027819062',
    projectId: 'taha-cff7d',
    authDomain: 'taha-cff7d.firebaseapp.com',
    storageBucket: 'taha-cff7d.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyANrn3arcICJU7W0Jo9pXHxk-B1ON6EvPQ',
    appId: '1:882027819062:android:e961fafe7cf0afb5866897',
    messagingSenderId: '882027819062',
    projectId: 'taha-cff7d',
    storageBucket: 'taha-cff7d.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyANrn3arcICJU7W0Jo9pXHxk-B1ON6EvPQ',
    appId: '1:882027819062:ios:placeholder',
    messagingSenderId: '882027819062',
    projectId: 'taha-cff7d',
    storageBucket: 'taha-cff7d.firebasestorage.app',
    iosBundleId: 'taha.boutiqeu',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyANrn3arcICJU7W0Jo9pXHxk-B1ON6EvPQ',
    appId: '1:882027819062:ios:placeholder',
    messagingSenderId: '882027819062',
    projectId: 'taha-cff7d',
    storageBucket: 'taha-cff7d.firebasestorage.app',
    iosBundleId: 'taha.boutiqeu',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyANrn3arcICJU7W0Jo9pXHxk-B1ON6EvPQ',
    appId: '1:882027819062:web:placeholder', // Windows often uses web app config
    messagingSenderId: '882027819062',
    projectId: 'taha-cff7d',
    authDomain: 'taha-cff7d.firebaseapp.com',
    storageBucket: 'taha-cff7d.firebasestorage.app',
  );

  static const FirebaseOptions linux = FirebaseOptions(
    apiKey: 'AIzaSyANrn3arcICJU7W0Jo9pXHxk-B1ON6EvPQ',
    appId: '1:882027819062:web:placeholder',
    messagingSenderId: '882027819062',
    projectId: 'taha-cff7d',
    authDomain: 'taha-cff7d.firebaseapp.com',
    storageBucket: 'taha-cff7d.firebasestorage.app',
  );
}
