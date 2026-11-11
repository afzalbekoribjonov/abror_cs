import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// [html] hujjatni ko'rinmas `iframe` ichida ochib, brauzerning chop
/// etish oynasini chaqiradi. Oyna ochilgan bo'lsa `true` qaytaradi.
///
/// Alohida oyna (`window.open`) emas, `iframe` ishlatiladi: brauzerlar
/// qalqib chiquvchi oynalarni to'sib qo'yadi, `iframe` esa to'silmaydi
/// va foydalanuvchi ilovadan chiqib ketmaydi.
Future<bool> printHtmlDocument(String html) async {
  final body = web.document.body;
  if (body == null) return false;

  final frame = web.HTMLIFrameElement()
    ..setAttribute('aria-hidden', 'true')
    ..style.position = 'fixed'
    ..style.right = '0'
    ..style.bottom = '0'
    ..style.width = '0'
    ..style.height = '0'
    ..style.border = '0';

  final opened = Completer<bool>();
  frame.onLoad.first.then((_) {
    try {
      final window = frame.contentWindow;
      if (window == null) {
        opened.complete(false);
        return;
      }
      window.focus();
      // Ko'p brauzerlarda oyna yopilguncha shu yerda kutib turadi.
      window.print();
      opened.complete(true);
    } catch (_) {
      if (!opened.isCompleted) opened.complete(false);
    }
  });

  frame.srcdoc = html.toJS;
  body.append(frame);

  final result = await opened.future
      .timeout(const Duration(seconds: 15), onTimeout: () => false);
  // Ba'zi brauzerlarda `print()` darhol qaytadi - hujjat chop etish
  // oynasiga yetib borguncha iframe turishi kerak.
  Timer(const Duration(minutes: 2), () => frame.remove());
  return result;
}
