// Web versiya sozlamalari bir-biriga mosligini tekshiradi. Yig'ishdan
// oldin ishga tushadi (tool/render_build.sh) - mos kelmasa yig'ish
// to'xtaydi, buzuq sayt chiqib ketmaydi.
//
//   dart run tool/check_web_config.dart
//
// Xuddi shu tekshiruvlar `flutter test` da ham bor
// (test/web_config_test.dart).

import 'dart:convert';
import 'dart:io';

/// `web/boot.js` dagi Firebase JS SDK versiyasi.
String bootFirebaseVersion() {
  final source = File('web/boot.js').readAsStringSync();
  final match =
      RegExp(r"const FIREBASE_JS_VERSION = '([^']+)'").firstMatch(source);
  if (match == null) {
    throw StateError('web/boot.js da FIREBASE_JS_VERSION topilmadi.');
  }
  return match.group(1)!;
}

/// O'rnatilgan `firebase_core_web` paketi kutadigan Firebase JS SDK
/// versiyasi.
String packageFirebaseVersion() {
  final config =
      jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())
          as Map<String, dynamic>;
  final package = (config['packages'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((p) => p['name'] == 'firebase_core_web');
  var root = Uri.parse(package['rootUri'] as String);
  if (!root.isAbsolute) {
    root = Directory('.dart_tool').absolute.uri.resolveUri(root);
  }
  // Oxirida "/" bo'lmasa `resolve` oxirgi bo'lakni almashtirib yuboradi.
  final base =
      root.path.endsWith('/') ? root : root.replace(path: '${root.path}/');
  final file = File.fromUri(base.resolve('lib/src/firebase_sdk_version.dart'));
  final match = RegExp(r"supportedFirebaseJsSdkVersion = '([^']+)'")
      .firstMatch(file.readAsStringSync());
  if (match == null) {
    throw StateError('firebase_core_web paketida SDK versiyasi topilmadi.');
  }
  return match.group(1)!;
}

/// Topilgan nomuvofiqliklar ro'yxati (bo'sh bo'lsa - hammasi joyida).
List<String> webConfigProblems() {
  final problems = <String>[];

  final boot = bootFirebaseVersion();
  final package = packageFirebaseVersion();
  if (boot != package) {
    problems.add(
      'web/boot.js Firebase JS $boot ni yuklaydi, firebase_core_web esa '
      '$package ni kutadi. boot.js dagi FIREBASE_JS_VERSION ni $package ga '
      'o\'zgartiring.',
    );
  }

  final index = File('web/index.html').readAsStringSync();
  if (!index.contains('src="boot.js"')) {
    problems.add('web/index.html boot.js ni yuklamayapti.');
  }
  // Sahifa ichidagi skript xavfsizlik siyosati tufayli ishlamaydi.
  if (RegExp(r'<script(?![^>]*\bsrc=)[^>]*>').hasMatch(index)) {
    problems.add('web/index.html da inline <script> bor - uni alohida '
        'faylga chiqaring (Content-Security-Policy taqiqlaydi).');
  }

  final render = File('render.yaml').readAsStringSync();
  if (render.contains("'unsafe-inline' https") ||
      RegExp(r"script-src[^;]*'unsafe-inline'").hasMatch(render)) {
    problems.add('render.yaml: script-src da \'unsafe-inline\' bo\'lmasligi '
        'kerak.');
  }

  // Xizmat rasmlari (ImageKit): ko'rsatish va yuklash manzillari
  // xavfsizlik siyosatida ochiq bo'lishi shart, aks holda brauzer
  // rasmlarni jim bloklaydi.
  final csp = RegExp(r'Content-Security-Policy\s+value: "([^"]+)"')
          .firstMatch(render)
          ?.group(1) ??
      '';
  String directive(String name) =>
      RegExp('$name ([^;]*)').firstMatch(csp)?.group(1) ?? '';
  if (!directive('img-src').contains('https://ik.imagekit.io')) {
    problems.add("render.yaml: img-src da https://ik.imagekit.io yo'q "
        "(xizmat rasmlari ko'rinmaydi).");
  }
  final connect = directive('connect-src');
  for (final host in ['https://ik.imagekit.io', 'https://upload.imagekit.io']) {
    if (!connect.contains(host)) {
      problems.add("render.yaml: connect-src da $host yo'q "
          '(xizmat rasmlari ishlamaydi).');
    }
  }

  return problems;
}

void main() {
  final problems = webConfigProblems();
  if (problems.isEmpty) {
    stdout.writeln('Web sozlamalari mos (Firebase JS '
        '${bootFirebaseVersion()}).');
    return;
  }
  for (final problem in problems) {
    stderr.writeln('XATO: $problem');
  }
  exitCode = 1;
}
