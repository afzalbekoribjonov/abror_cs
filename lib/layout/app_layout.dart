import 'package:flutter/widgets.dart';

/// Ilovaning umumiy joylashuvi.
///
///  * [mobile]  - telefon ko'rinishi: pastki menyu, bitta ustun. Xodimlar
///    va kirish ekranlari keng ekranda ham shu ko'rinishda (o'rtada
///    telefon kengligidagi ustun bo'lib) turadi.
///  * [desktop] - boshqaruvchi keng ekranda: chapda doimiy yon panel,
///    o'ngda sahifalar.
enum LayoutMode { mobile, desktop }

/// O'lchamlar - bitta joyda, hamma ekran bir xil chegaralardan
/// foydalanishi uchun.
abstract final class Breakpoints {
  /// Shu kenglikdan boshlab boshqaruvchiga desktop ko'rinishi ochiladi.
  static const desktop = 1024.0;

  /// Yon panel eni.
  static const sidebarWidth = 264.0;

  /// Kirish ekranlari va xodim ko'rinishi keng ekranda shu enli ustunda
  /// turadi ([phoneColumnFrom] dan keng ekranlarda).
  static const phoneColumn = 520.0;
  static const phoneColumnFrom = 720.0;

  /// Desktopda ichki sahifalar (Kassa, Xodimlar, buyurtma...) o'rtada
  /// shu enli ustunda ochiladi - juda keng qatorlarni o'qish qiyin.
  static const pageMaxWidth = 920.0;

  /// Bosh sahifa va ro'yxatlar kontentining eng katta eni.
  static const wideMaxWidth = 1440.0;
}

/// Ildiz navigator - yon panel sahifalarni shu orqali ochadi (u
/// Navigator'dan tashqarida turadi).
final appNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'app-navigator');

/// Joriy joylashuvni pastdagi vidjetlarga yetkazadi.
///
/// Topilmasa (masalan alohida vidjet testida) - telefon ko'rinishi.
class AppLayout extends InheritedWidget {
  const AppLayout({super.key, required this.mode, required super.child});

  final LayoutMode mode;

  static LayoutMode of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppLayout>()?.mode ??
      LayoutMode.mobile;

  static bool isDesktop(BuildContext context) =>
      of(context) == LayoutMode.desktop;

  @override
  bool updateShouldNotify(AppLayout oldWidget) => mode != oldWidget.mode;
}
