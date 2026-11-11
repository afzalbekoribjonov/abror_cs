import 'package:flutter/material.dart';

import '../screens/auth/login_screen.dart';
import 'auth_service.dart';
import 'order_service.dart';
import 'printer_service.dart';
import 'session_service.dart';
import 'workspace.dart';

/// Tizimdan to'liq chiqish: ochiq oqimlar yopiladi, Firebase sessiyasi va
/// qurilmadagi sessiya tozalanadi, so'ng login ekrani ochiladi.
///
/// Avval oqimlar yopiladi - chiqib bo'lingach ular ruxsati yo'q
/// ma'lumotni kuzatishda (va xato berishda) davom etmasligi kerak.
///
/// [message] - login ekranida ko'rsatiladigan izoh (masalan xodim nofaol
/// qilingani uchun chiqarilganda).
Future<void> signOutAndShowLogin(
  NavigatorState navigator, {
  String? message,
}) async {
  await OrderService.disposeShared();
  await PrinterService.instance.resetReceiptCache();
  await AuthService().signOut();
  await SessionService().clearSession();
  Workspace.instance.clear();
  navigator.pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => LoginScreen(message: message)),
    (route) => false,
  );
}
