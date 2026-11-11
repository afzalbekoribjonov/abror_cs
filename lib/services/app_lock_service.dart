import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show PredictiveBackEvent;
import 'package:flutter/widgets.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ilovaning MAHALLIY qulfi: qurilmada saqlanadigan PIN-kod va (qurilma
/// qo'llab-quvvatlasa) barmoq izi orqali ochish.
///
/// Bu Firebase yoki xodim hisobiga umuman bog'liq emas - shu qurilmada
/// ilovani ochishning qo'shimcha to'sig'i. Shu sabab hamma narsa
/// `SharedPreferences`da, PIN esa faqat xesh ko'rinishida saqlanadi.
class AppLockService extends ChangeNotifier with WidgetsBindingObserver {
  AppLockService._();

  static final AppLockService instance = AppLockService._();

  static const _kPinHash = 'app_lock_pin_hash';
  static const _kBiometric = 'app_lock_biometric';
  static const _kFails = 'app_lock_fails';
  static const _kBlockedUntil = 'app_lock_blocked_until';

  /// Shuncha marta ketma-ket noto'g'ri PIN terilsa qulf vaqtincha
  /// bloklanadi. 4 xonali PIN'ni (10 000 variant) tanlab topishning oldi
  /// shu bilan olinadi.
  static const maxAttempts = 5;

  /// Fonga o'tib qaytgunga qadar shu muddat ichida qulf qayta so'ralmaydi.
  /// Dastavchi xaritani yoki telefon ilovasini ochib qaytganda har safar
  /// PIN so'ralishi ishni sekinlashtirardi.
  static const gracePeriod = Duration(seconds: 60);

  final _auth = LocalAuthentication();

  String? _pinHash;
  bool _biometricEnabled = false;
  bool _loaded = false;

  /// Ketma-ket noto'g'ri urinishlar va blok tugaydigan vaqt. Qurilmada
  /// saqlanadi - ilovani yopib-ochib cheklovni chetlab o'tib bo'lmaydi.
  int _fails = 0;
  DateTime? _blockedUntil;

  /// Blok tugashiga qolgan vaqt; bloklanmagan bo'lsa null.
  Duration? get blockedFor {
    final until = _blockedUntil;
    if (until == null) return null;
    final left = until.difference(DateTime.now());
    return left > Duration.zero ? left : null;
  }

  /// Joriy sessiyada qulf ochilganmi.
  bool _unlocked = false;

  /// Ilova fonga o'tgan vaqt - qaytganda qulflash kerakmi, shundan
  /// aniqlanadi.
  DateTime? _pausedAt;

  bool get isEnabled => _pinHash != null;
  bool get biometricEnabled => _biometricEnabled && isEnabled;

  /// Hozir qulf ekranini ko'rsatish kerakmi.
  bool get isLocked => isEnabled && !_unlocked;

  static String _hash(String pin) =>
      sha256.convert(utf8.encode('gilam-lock:$pin')).toString();

  /// Ilova ishga tushganda chaqiriladi - saqlangan holatni tiklaydi.
  Future<void> load() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _pinHash = prefs.getString(_kPinHash);
      _biometricEnabled = prefs.getBool(_kBiometric) ?? false;
      _fails = prefs.getInt(_kFails) ?? 0;
      final until = prefs.getInt(_kBlockedUntil);
      _blockedUntil =
          until == null ? null : DateTime.fromMillisecondsSinceEpoch(until);
    } catch (e) {
      // O'qib bo'lmasa qulfsiz davom etamiz - ilovaga kira olmay qolishdan
      // ko'ra qulfsiz ochilgani yaxshiroq.
      debugPrint('Qulf sozlamasini o\'qib bo\'lmadi: $e');
    }
    _loaded = true;
    // PIN qo'yilgan bo'lsa ilova qulflangan holatda ochiladi.
    _unlocked = _pinHash == null;
    notifyListeners();
  }

  Future<void> setPin(String pin) async {
    _pinHash = _hash(pin);
    _unlocked = true;
    _fails = 0;
    _blockedUntil = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPinHash, _pinHash!);
    await _saveAttempts();
    notifyListeners();
  }

  Future<void> _saveAttempts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kFails, _fails);
      final until = _blockedUntil;
      if (until == null) {
        await prefs.remove(_kBlockedUntil);
      } else {
        await prefs.setInt(_kBlockedUntil, until.millisecondsSinceEpoch);
      }
    } catch (e) {
      debugPrint('Qulf urinishlarini saqlab bo\'lmadi: $e');
    }
  }

  /// Noto'g'ri urinish: [maxAttempts] dan keyin har bir xato blokni
  /// ikki barobar uzaytiradi (30 soniya, 1, 2, 4 ... ko'pi bilan 15 daqiqa).
  void _registerFailure() {
    _fails++;
    if (_fails >= maxAttempts) {
      final round = (_fails - maxAttempts).clamp(0, 5);
      final seconds = (30 * (1 << round)).clamp(30, 900);
      _blockedUntil = DateTime.now().add(Duration(seconds: seconds));
    }
    _saveAttempts();
    notifyListeners();
  }

  Future<void> removePin() async {
    _pinHash = null;
    _biometricEnabled = false;
    _unlocked = true;
    _fails = 0;
    _blockedUntil = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kPinHash);
    await prefs.remove(_kBiometric);
    await _saveAttempts();
    notifyListeners();
  }

  bool verifyPin(String pin) => _pinHash != null && _hash(pin) == _pinHash;

  /// PIN to'g'ri bo'lsa qulfni ochadi. Bloklangan paytda PIN umuman
  /// tekshirilmaydi (to'g'risi ham qabul qilinmaydi).
  bool unlockWithPin(String pin) {
    if (blockedFor != null) return false;
    if (!verifyPin(pin)) {
      _registerFailure();
      return false;
    }
    _unlocked = true;
    if (_fails != 0 || _blockedUntil != null) {
      _fails = 0;
      _blockedUntil = null;
      _saveAttempts();
    }
    notifyListeners();
    return true;
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    if (enabled && !isEnabled) return; // PIN'siz barmoq izi ma'nosiz
    _biometricEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kBiometric, enabled);
    notifyListeners();
  }

  /// Qurilmada barmoq izi (yoki yuz) sozlangan va ishlatsa bo'ladimi.
  Future<bool> deviceSupportsBiometrics() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      final available = await _auth.getAvailableBiometrics();
      return available.isNotEmpty;
    } catch (e) {
      debugPrint('Barmoq izini tekshirib bo\'lmadi: $e');
      return false;
    }
  }

  /// Qurilmaning barmoq izi oynasini ochadi.
  ///
  /// Oynaning o'zi ilovani vaqtincha fonga o'tkazadi - qaytganda darhol
  /// qayta qulflanib qolmasligi uchun "fonga o'tgan vaqt" tozalanadi.
  Future<bool> _authenticate(String reason) async {
    _pausedAt = null;
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
      _pausedAt = null;
      return ok;
    } catch (e) {
      debugPrint('Barmoq izini tasdiqlab bo\'lmadi: $e');
      _pausedAt = null;
      return false;
    }
  }

  /// Sozlamalarda barmoq izini YOQISHDAN oldin bir marta tekshirish -
  /// ishlamasa foydalanuvchi keyin qulflanib qolmasligi kerak.
  Future<bool> confirmBiometrics() =>
      _authenticate('Barmoq izini yoqish uchun tasdiqlang');

  /// Qulf ekranida barmoq izi so'raydi. Muvaffaqiyatli bo'lsa ochiladi.
  Future<bool> unlockWithBiometrics() async {
    if (!biometricEnabled) return false;
    final ok =
        await _authenticate('Ilovani ochish uchun barmoq izini qo\'ying');
    if (ok) {
      // Barmoq izi egasi - telefon egasi: noto'g'ri urinishlar hisobi
      // tozalanadi.
      _unlocked = true;
      _fails = 0;
      _blockedUntil = null;
      _saveAttempts();
      notifyListeners();
    }
    return ok;
  }

  // ---------------------------------------------------------------------
  // Tizim hodisalari
  //
  // Kuzatuvchi `runApp`dan OLDIN ro'yxatga olinadi (qarang: main.dart).
  // Buning sababi "orqaga" tugmasi: Flutter kuzatuvchilarni ro'yxatga
  // olingan tartibda so'raydi va birinchi `true` qaytargani hodisani
  // to'xtatadi. WidgetsApp o'z kuzatuvchisini birinchi build paytida
  // qo'shadi, ya'ni bizdan keyin - shu sabab qulflangan holatda "orqaga"
  // bizda to'xtaydi va Navigator'ga umuman yetib bormaydi.
  // ---------------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _markPaused();
      case AppLifecycleState.resumed:
        _markResumed();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  /// Qulflangan holatda "orqaga" tugmasi butunlay ishlamaydi: na ochiq
  /// sahifani yopadi, na ilovani fonga chiqaradi.
  @override
  Future<bool> didPopRoute() async {
    if (isLocked) return true;
    return super.didPopRoute();
  }

  /// Android 13+ "predictive back" imo-ishorasi. Hozir ilovada u
  /// yoqilmagan (manifestda `enableOnBackInvokedCallback` yo'q), lekin
  /// keyin yoqilsa qulf teshik qolib ketmasligi uchun bu yo'l ham
  /// oldindan yopilgan: imo-ishora qabul qilinadi va hech narsa
  /// qilinmaydi.
  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (isLocked) return true;
    return super.handleStartBackGesture(backEvent);
  }

  @override
  void handleCommitBackGesture() {
    if (isLocked) return;
    super.handleCommitBackGesture();
  }

  /// Ilova fonga o'tdi.
  void _markPaused() {
    if (!isEnabled || !_unlocked) return;
    _pausedAt = DateTime.now();
  }

  /// Ilova qaytdi - uzoq turgan bo'lsa qayta qulflanadi.
  void _markResumed() {
    final paused = _pausedAt;
    _pausedAt = null;
    if (!isEnabled || paused == null) return;
    if (DateTime.now().difference(paused) < gracePeriod) return;
    _unlocked = false;
    notifyListeners();
  }
}
