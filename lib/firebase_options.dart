// "abror-f10d9" Firebase loyihasi sozlamalari.
//
// Android: android/app/google-services.json bilan bir xil bo'lishi SHART
// (farq qilsa ilova ishga tushmaydi - qarang: main.dart).
// Web: Firebase Console > Project settings > Web app.
//
// Bu qiymatlar sir emas - ular ilova ichida ochiq turadi. Ma'lumotni
// himoya qiladigan narsa - baza qoidalari (database.rules.json).
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions faqat Android va Web uchun sozlangan.',
        );
    }
  }

  static const _databaseURL =
      'https://abror-f10d9-default-rtdb.asia-southeast1.firebasedatabase.app';

  // databaseURL: Realtime Database Singapur (asia-southeast1) mintaqasida.
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAMrfgmB6rCh40_la8GIjIdF_XbfvOkR4E',
    appId: '1:235792785509:android:8cba86c81537684d23668c',
    messagingSenderId: '235792785509',
    projectId: 'abror-f10d9',
    databaseURL: _databaseURL,
    storageBucket: 'abror-f10d9.firebasestorage.app',
  );

  // authDomain: telefon brauzerlarida Firebase Auth shu domendagi
  // yordamchi ramkani (iframe) oldindan ochadi. Xavfsizlik siyosati
  // (render.yaml) aynan shu domenga va apis.google.com ga ruxsat beradi.
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBurbKofRukc8ZPVikoNgDdendGQZM1Pps',
    appId: '1:235792785509:web:4379504877d1fb7a23668c',
    messagingSenderId: '235792785509',
    projectId: 'abror-f10d9',
    authDomain: 'abror-f10d9.firebaseapp.com',
    databaseURL: _databaseURL,
    storageBucket: 'abror-f10d9.firebasestorage.app',
    measurementId: 'G-K82FXCDH5N',
  );
}
