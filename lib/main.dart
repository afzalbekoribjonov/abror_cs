import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import 'branding/logo.dart';
import 'firebase_options.dart';
import 'layout/app_layout.dart';
import 'layout/desktop_frame.dart';
import 'layout/desktop_nav.dart';
import 'screens/auth/admin_setup_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home/app_home.dart';
import 'screens/settings/app_lock_gate.dart';
import 'screens/splash/firebase_unavailable_screen.dart';
import 'screens/splash/splash_screen.dart';
import 'services/app_lock_service.dart';
import 'services/auth_service.dart' show AuthService;
import 'services/session_service.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'utils/offline_write.dart' show appMessengerKey;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.instance.load();
  // Qulf holati birinchi kadrdan oldin ma'lum bo'lishi kerak - aks holda
  // qulflangan ilova bir lahza ochiq ko'rinib qolardi.
  await AppLockService.instance.load();
  // MUHIM: aynan shu yerda - runApp'dan OLDIN. Flutter "orqaga" tugmasini
  // kuzatuvchilarga ro'yxatga olingan tartibda uzatadi va birinchi javob
  // bergani hodisani to'xtatadi. WidgetsApp o'zini birinchi build paytida
  // qo'shadi, ya'ni bizdan keyin - shu sabab qulflangan holatda "orqaga"
  // shu yerda to'xtaydi.
  WidgetsBinding.instance.addObserver(AppLockService.instance);
  Object? firebaseError;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
    }
  } on FirebaseException catch (e, st) {
    // Hot restart Dart holatini tozalaydi ("Firebase.apps" yana bo'sh
    // ko'rinadi), lekin native tarafdagi "[DEFAULT]" ilova tirik qoladi -
    // shu sabab qayta initializeApp chaqirilib "duplicate-app" chiqishi
    // mumkin. Bu haqiqiy xato emas, e'tiborsiz qoldiramiz.
    if (e.code != 'duplicate-app') {
      firebaseError = e;
      debugPrint('Firebase.initializeApp failed: $e\n$st');
    }
  } catch (e, st) {
    firebaseError = e;
    debugPrint('Firebase.initializeApp failed: $e\n$st');
  }
  firebaseError ??= _firebaseConfigMismatch();

  // Mahalliy kesh: ilova qayta ochilganda oxirgi ma'lumot darhol ko'rinadi
  // va tarmoq sekin bo'lsa ham ro'yxatlar bo'sh chiqmaydi. Realtime
  // listenerlar baribir ishlaydi - yangi buyurtma/holat o'zgarishi darhol
  // yetib keladi.
  //
  // ALOHIDA try ichida: kesh yoqilmasligi (masalan hot restart'da ikkinchi
  // marta chaqirilganda) ilovani to'sib qo'ymasligi kerak - bu shunchaki
  // tezlik uchun qo'shimcha, ishlashning sharti emas.
  // Brauzerda diskdagi kesh yo'q (Firebase web buni qo'llamaydi) - u
  // yerda ma'lumot faqat sahifa ochiq turgan paytda xotirada saqlanadi.
  if (firebaseError == null && !kIsWeb) {
    try {
      FirebaseDatabase.instance.setPersistenceEnabled(true);
      // Standart kesh 10 MB. Buyurtma yozuvlari kichik bo'lgani uchun
      // 32 MB bir necha oylik tarixni saqlashga yetadi - ya'ni oldin
      // ko'rilgan davr qayta ochilganda tarmoqqa umuman chiqilmaydi.
      FirebaseDatabase.instance.setPersistenceCacheSizeBytes(32 * 1024 * 1024);
    } catch (e) {
      debugPrint('Firebase keshini yoqib bo\'lmadi (e\'tiborsiz): $e');
    }
  }
  // DIQQAT: bu yerda `ref('orders').keepSynced(true)` CHAQIRILMAYDI.
  // U butun buyurtmalar tarixini doimiy sinxronlab turardi - baza
  // o'sgan sari trafik ham o'sib borardi. Endi faqat kundalik ish
  // uchun kerak bo'lgan tor so'rovlar sinxronlanadi
  // (qarang: OrderService.streamActiveOrders).

  runApp(GilamYuvishApp(firebaseError: firebaseError));
}

/// Android Firebase'ni `google-services.json`dan, Dart esa
/// `firebase_options.dart`dan sozlaydi. Ikkalasi farq qilsa (masalan
/// `google-services.json` baza yaratilishidan oldin yuklab olingan va
/// unda baza manzili yo'q bo'lsa) ilova boshqa (mavjud bo'lmagan) bazaga
/// ulanib, javob kutib qotib qolardi. Yuqoridagi "duplicate-app" ham
/// aynan shu holatda chiqadi - shu sabab bu yerda aniq tekshiriladi.
Object? _firebaseConfigMismatch() {
  try {
    String norm(String? url) => (url ?? '').replaceAll(RegExp(r'/+$'), '');
    final actual = Firebase.app().options;
    final expected = DefaultFirebaseOptions.currentPlatform;
    if (actual.projectId != expected.projectId ||
        norm(actual.databaseURL) != norm(expected.databaseURL)) {
      return StateError(
        'Firebase sozlamalari mos emas. android/app/google-services.json '
        'faylini Firebase Console\'dan (Realtime Database yaratilgandan '
        'keyin) qayta yuklab oling.\n'
        'Fayldagi baza: ${actual.databaseURL ?? 'ko\'rsatilmagan'}\n'
        'Kerakli baza: ${expected.databaseURL}',
      );
    }
  } catch (e) {
    debugPrint('Firebase sozlamasini tekshirib bo\'lmadi: $e');
  }
  return null;
}

class GilamYuvishApp extends StatelessWidget {
  const GilamYuvishApp({super.key, required this.firebaseError});

  final Object? firebaseError;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance,
      builder: (context, mode, _) {
        return MaterialApp(
          title: appName,
          debugShowCheckedModeBanner: false,
          // Server rad etgan yozuvlar haqidagi xabar shu orqali chiqadi.
          scaffoldMessengerKey: appMessengerKey,
          // Desktop yon paneli sahifalarni shu Navigator orqali ochadi va
          // qaysi bo'lim ochiqligini kuzatadi.
          navigatorKey: appNavigatorKey,
          navigatorObservers: [DesktopNav.instance.observer],
          scrollBehavior: const _AppScrollBehavior(),
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          // Qulf Navigator'dan yuqorida turadi - shunda qaysi sahifa ochiq
          // bo'lishidan qat'i nazar hammasini yopadi, lekin ochiq
          // ekranlar daraxtda saqlanib qoladi. Uning ichida [DesktopFrame]
          // ilovani ekran kengligiga moslab joylashtiradi.
          builder: (context, child) => AppLockGate(
            child: DesktopFrame(child: child ?? const SizedBox.shrink()),
          ),
          home: _RootGate(firebaseError: firebaseError),
        );
      },
    );
  }
}

/// Kompyuterda sichqoncha bilan ham surib aylantirish (tablar, yotiq
/// ro'yxatlar) ishlashi uchun - odatda Flutter buni faqat sensorli
/// ekranda yoqadi.
class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };
}

/// Ilova ochilganda: sessiya bor-yo'qligini va boshqaruvchi hisobi
/// mavjudligini tekshirib, tegishli ekranga yo'naltiradi
/// (splash -> setup/login/ish maydoni).
class _RootGate extends StatefulWidget {
  const _RootGate({required this.firebaseError});

  final Object? firebaseError;

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  Widget? _resolved;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.firebaseError;
    if (_error == null) {
      _resolve();
    }
  }

  Future<void> _resolve() async {
    try {
      final sessionService = SessionService();
      final session = await sessionService.loadSession();
      final user = FirebaseAuth.instance.currentUser;

      // Qurilmadagi sessiya va Firebase hisobi bir xil odamniki bo'lsa -
      // tarmoqni kutmasdan darhol ish maydoni ochiladi.
      if (session.isSignedIn && user != null && user.uid == session.userId) {
        if (mounted) setState(() => _resolved = AppHome(session: session));
        return;
      }

      // Sessiya to'liq emas (masalan Firebase hisobi tugagan) - tozalab,
      // qaytadan kirish so'raymiz.
      if (session.isSignedIn || user != null) {
        await sessionService.clearSession();
        await FirebaseAuth.instance.signOut();
      }
      final adminExists = await AuthService().adminExists();
      final next = adminExists ? const LoginScreen() : const AdminSetupScreen();
      if (mounted) setState(() => _resolved = next);
    } catch (e, st) {
      debugPrint('Startup resolve failed: $e\n$st');
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return FirebaseUnavailableScreen(
        error: _error!,
        onRetry: () {
          setState(() => _error = null);
          _resolve();
        },
      );
    }
    return _resolved ?? const SplashScreen();
  }
}
