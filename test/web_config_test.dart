import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/firebase_options.dart';

import '../tool/check_web_config.dart';

/// Web versiya sozlamalari bir-biriga mos bo'lishi kerak - aks holda sayt
/// oq ekranda qotib qoladi yoki xavfsizlik siyosati Firebase'ni to'sadi.
void main() {
  test('boot.js, index.html va render.yaml bir-biriga mos', () {
    expect(webConfigProblems(), isEmpty);
  });

  test('boot.js aynan firebase_core_web kutgan Firebase JS ni yuklaydi', () {
    expect(bootFirebaseVersion(), packageFirebaseVersion());
  });

  test('web va Android bitta loyiha va bitta bazaga ulanadi', () {
    const web = DefaultFirebaseOptions.web;
    const android = DefaultFirebaseOptions.android;
    expect(web.projectId, android.projectId);
    expect(web.databaseURL, android.databaseURL);
    expect(web.databaseURL, contains('asia-southeast1'));
    expect(web.appId, contains(':web:'));
    expect(android.appId, contains(':android:'));
  });
}
