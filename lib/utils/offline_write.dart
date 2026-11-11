import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';

/// Ilova bo'ylab xabar ko'rsatish uchun - `MaterialApp.scaffoldMessengerKey`.
///
/// Yozuv xatosi ko'pincha ekran yopilgandan keyin keladi (aloqa tiklanib,
/// navbatdagi yozuv serverga yetganda). Shu sabab xabar aynan shu ekranga
/// emas, ilovaning o'ziga chiqariladi.
final appMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Server yozuvni rad etganini foydalanuvchiga aytadi.
///
/// Firebase o'zgarishni avval telefonda ko'rsatib qo'yadi. Server uni rad
/// etsa (masalan xodimning vakolati olib qo'yilgan, filial to'xtatilgan
/// yoki buyurtma boshqa telefonda o'chirilgan bo'lsa) o'zgarish jimgina
/// ortga qaytardi - xodim esa ish saqlandi deb o'ylab qolardi.
void reportWriteFailure(Object error) {
  debugPrint('Firebase yozuvi xato berdi: $error');
  final messenger = appMessengerKey.currentState;
  if (messenger == null) return;
  final denied =
      error is FirebaseException && error.code == 'permission-denied';
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: Colors.red.shade700,
      content: Text(denied
          ? 'O\'zgarish saqlanmadi: bu amalga ruxsat yo\'q yoki buyurtma '
              'allaqachon o\'zgargan.'
          : 'O\'zgarish saqlanmadi. Qayta urinib ko\'ring.'),
    ));
}

/// Firebase Realtime Database yozuvining `Future`'i faqat SERVER tasdiqlagach
/// tugaydi. Internet uzilib qolsa u umuman tugamaydi - natijada `await`
/// qilgan ekran abadiy "kutish" holatida qotib qoladi.
///
/// Ayni paytda Firebase o'zgarishni mahalliy keshga darhol yozadi va
/// jonli oqim (stream) shu zahoti yangilanadi - ya'ni foydalanuvchi
/// natijani darhol ko'radi. Yozuvning o'zi navbatda turadi va aloqa
/// tiklanganda avtomatik yuboriladi.
///
/// Shu sabab yozuvni cheksiz kutmaymiz: qisqa muddat kutamiz, ulgurmasa
/// "navbatga qo'yildi" deb hisoblab, ekranni bo'shatamiz. Server keyinroq
/// rad etsa ham foydalanuvchi bundan xabar topadi ([reportWriteFailure]).
Future<void> awaitOrQueue(
  Future<void> write, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  // Xatolik "unhandled" bo'lib qolmasligi uchun oldindan ushlab qo'yamiz -
  // timeout'dan keyin ham bu future davom etadi.
  final guarded = write.catchError((Object e, StackTrace s) {
    reportWriteFailure(e);
  });
  try {
    await guarded.timeout(timeout);
  } on TimeoutException {
    // Aloqa yo'q yoki sekin - o'zgarish mahalliy keshda, Firebase uni
    // aloqa tiklanganda o'zi yuboradi.
    debugPrint('Firebase yozuvi navbatga qo\'yildi (aloqa yo\'q).');
  }
}

/// Qiymat qaytaradigan yozuvlar (masalan buyurtma yaratish) uchun.
/// Bularni navbatga qo'yib bo'lmaydi - ID serverdan olinadi - shu sabab
/// belgilangan muddatda javob kelmasa [TimeoutException] chiqadi va
/// chaqiruvchi foydalanuvchiga tushunarli xabar ko'rsatadi.
Future<T> awaitOrFail<T>(
  Future<T> work, {
  Duration timeout = const Duration(seconds: 12),
}) {
  return work.timeout(timeout);
}
