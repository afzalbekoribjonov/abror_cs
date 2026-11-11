import 'dart:async';

import 'package:flutter/material.dart';

import '../../branding/logo.dart';
import '../../services/app_lock_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/pin_pad.dart';

/// Butun ilova ustiga qo'yiladigan qulf qatlami.
///
/// `MaterialApp.builder` ichida ishlatiladi - shu sabab qulf ekrani
/// Navigator'dan YUQORIDA turadi va ochiq sahifalar qaysi bo'lishidan
/// qat'i nazar hammasini yopadi. Muhimi: [child] daraxtdan olib
/// tashlanmaydi, faqat ustiga chiziladi - shunda ochiq ekranlar va ular
/// holati yo'qolmaydi.
///
/// Bu vidjet faqat chizadi: qulf holati, ilova hayot sikli va "orqaga"
/// tugmasi [AppLockService] tomonidan boshqariladi - u `runApp`dan oldin
/// tizim kuzatuvchisi sifatida ro'yxatga olinadi.
class AppLockGate extends StatelessWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppLockService.instance,
      builder: (context, _) {
        return Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (AppLockService.instance.isLocked) const _LockScreen(),
          ],
        );
      },
    );
  }
}

class _LockScreen extends StatefulWidget {
  const _LockScreen();

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  final _padKey = GlobalKey<PinPadState>();
  String? _error;
  bool _checkingBiometrics = false;

  @override
  void initState() {
    super.initState();
    // Barmoq izi yoqilgan bo'lsa - ekran ochilishi bilan darhol so'raladi,
    // foydalanuvchi qo'shimcha tugma bosmasligi uchun.
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometrics());
  }

  Future<void> _tryBiometrics() async {
    if (!AppLockService.instance.biometricEnabled) return;
    if (_checkingBiometrics) return;
    setState(() => _checkingBiometrics = true);
    await AppLockService.instance.unlockWithBiometrics();
    if (mounted) setState(() => _checkingBiometrics = false);
  }

  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Blok vaqtida har soniyada qolgan vaqtni yangilab turadi.
  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (AppLockService.instance.blockedFor == null) {
        t.cancel();
        setState(() => _error = null);
      } else {
        setState(() {});
      }
    });
  }

  String? get _blockedText {
    final left = AppLockService.instance.blockedFor;
    if (left == null) return null;
    final s = left.inSeconds + 1;
    final time = s >= 60 ? '${(s / 60).ceil()} daqiqa' : '$s soniya';
    return 'Juda ko\'p xato urinish. $time kuting.';
  }

  void _onPin(String pin) {
    final lock = AppLockService.instance;
    if (lock.unlockWithPin(pin)) return;
    _padKey.currentState?.clear();
    if (lock.blockedFor != null) {
      _startTicker();
      setState(() {});
      return;
    }
    setState(() => _error = 'PIN-kod noto\'g\'ri');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final biometric = AppLockService.instance.biometricEnabled;
    final error = _blockedText ?? _error;
    // Ilova blok paytida qayta ochilgan bo'lsa ham sanoq ko'rinib tursin.
    if (_blockedText != null && _ticker?.isActive != true) _startTicker();

    // "Orqaga" tugmasi bu yerda emas, [AppLockService.didPopRoute] da
    // to'siladi: bu ekran Navigator'dan tashqarida turgani uchun PopScope
    // ishlamaydi (uning ustida ModalRoute yo'q).
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppWordmark(markSize: 44),
                const SizedBox(height: 26),
                Text(
                  'PIN-kodni kiriting',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  error ?? 'Ilova qulflangan',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: error == null
                        ? context.colorTextSecondary
                        : AppColors.danger,
                    fontWeight:
                        error == null ? FontWeight.w400 : FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 26),
                PinPad(key: _padKey, onCompleted: _onPin),
                if (biometric) ...[
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: _checkingBiometrics ? null : _tryBiometrics,
                    icon: const Icon(Icons.fingerprint_rounded, size: 20),
                    label: const Text('Barmoq izi bilan ochish'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
