import 'package:flutter/material.dart';

import '../../services/app_lock_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/pin_pad.dart';

/// PIN-kod qo'yish/o'zgartirish ekrani: avval yangi kod, keyin tasdiq
/// uchun ikkinchi marta kiritiladi.
///
/// [requireCurrent] true bo'lsa (kod allaqachon bor) birinchi bosqichda
/// joriy kod so'raladi - shunda ochiq qolgan telefonda begona odam kodni
/// almashtira olmaydi.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key, required this.requireCurrent});

  final bool requireCurrent;

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

enum _Step { current, create, confirm }

class _PinSetupScreenState extends State<PinSetupScreen> {
  final _padKey = GlobalKey<PinPadState>();

  late _Step _step = widget.requireCurrent ? _Step.current : _Step.create;
  String? _firstEntry;
  String? _error;
  bool _saving = false;

  String get _title => switch (_step) {
        _Step.current => 'Joriy PIN-kodni kiriting',
        _Step.create => 'Yangi PIN-kod o\'ylab toping',
        _Step.confirm => 'PIN-kodni takrorlang',
      };

  String get _hint => switch (_step) {
        _Step.current => 'Kodni o\'zgartirish uchun avval hozirgisini kiriting',
        _Step.create => '4 xonali kod - ilova ochilganda shu so\'raladi',
        _Step.confirm => 'Xato bo\'lmasligi uchun yana bir marta',
      };

  void _reset(String message) {
    _padKey.currentState?.clear();
    setState(() {
      _error = message;
      _firstEntry = null;
      _step = _Step.create;
    });
  }

  Future<void> _onCompleted(String pin) async {
    switch (_step) {
      case _Step.current:
        if (!AppLockService.instance.verifyPin(pin)) {
          _padKey.currentState?.clear();
          setState(() => _error = 'PIN-kod noto\'g\'ri');
          return;
        }
        _padKey.currentState?.clear();
        setState(() {
          _error = null;
          _step = _Step.create;
        });
      case _Step.create:
        _padKey.currentState?.clear();
        setState(() {
          _error = null;
          _firstEntry = pin;
          _step = _Step.confirm;
        });
      case _Step.confirm:
        if (pin != _firstEntry) {
          _reset('Kodlar mos kelmadi. Boshidan kiriting.');
          return;
        }
        setState(() => _saving = true);
        await AppLockService.instance.setPin(pin);
        if (!mounted) return;
        Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.requireCurrent
            ? 'PIN-kodni o\'zgartirish'
            : 'PIN-kod qo\'yish'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _step == _Step.confirm
                      ? Icons.check_circle_outline_rounded
                      : Icons.lock_outline_rounded,
                  size: 40,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  _title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  _error ?? _hint,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _error == null
                        ? context.colorTextSecondary
                        : AppColors.danger,
                    fontWeight:
                        _error == null ? FontWeight.w400 : FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 28),
                if (_saving)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: CircularProgressIndicator(),
                  )
                else
                  PinPad(key: _padKey, onCompleted: _onCompleted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
