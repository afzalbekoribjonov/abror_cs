import 'package:flutter/material.dart';

import '../../models/staff_access.dart';
import '../../models/staff_permission.dart';
import '../../services/app_lock_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/theme_controller.dart';
import '../../widgets/pin_pad.dart';
import 'pin_setup_screen.dart';
import 'printer_settings_screen.dart';
import 'receipt_settings_screen.dart';

/// Ilova sozlamalari - AppBar'dagi xodim ismini bosish orqali ochiladi.
///
/// Bu yerda qurilmaga tegishli (Firebase'ga bog'liq bo'lmagan) sozlamalar
/// turadi: ko'rinish rejimi va ilova qulfi.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.employeeName,
    required this.access,
  });

  final String employeeName;

  /// Printer va chek sozlamalari faqat "Chek chiqarish" vakolati bo'lgan
  /// xodimga ko'rsatiladi - qolganlarga u bo'lim keraksiz.
  final StaffAccess access;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _lock = AppLockService.instance;

  /// Qurilmada barmoq izi umuman bormi - null hali aniqlanmagan.
  bool? _biometricsAvailable;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
  }

  Future<void> _checkBiometrics() async {
    final available = await _lock.deviceSupportsBiometrics();
    if (mounted) setState(() => _biometricsAvailable = available);
  }

  Future<void> _togglePin(bool enable) async {
    if (enable) {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => const PinSetupScreen(requireCurrent: false),
        ),
      );
      return;
    }

    // O'chirishda joriy kod so'raladi - aks holda ochiq qolgan telefonda
    // begona odam qulfni shunchaki o'chirib yuborardi.
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _PinConfirmSheet(),
    );
    if (confirmed != true) return;
    await _lock.removePin();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('PIN-kod o\'chirildi')),
    );
  }

  Future<void> _changePin() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const PinSetupScreen(requireCurrent: true),
      ),
    );
  }

  Future<void> _toggleBiometric(bool enable) async {
    if (!enable) {
      await _lock.setBiometricEnabled(false);
      return;
    }
    // Yoqishdan oldin bir marta tekshiramiz - ishlamasa, foydalanuvchi
    // keyin qulflanib qolmasligi kerak.
    final ok = await _lock.confirmBiometrics();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Barmoq izi tasdiqlanmadi. Qayta urinib ko\'ring.'),
        ),
      );
      return;
    }
    await _lock.setBiometricEnabled(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Sozlamalar')),
      body: AnimatedBuilder(
        animation: Listenable.merge([_lock, ThemeController.instance]),
        builder: (context, _) {
          final hasPin = _lock.isEnabled;
          final isDark = ThemeController.instance.isDark;
          final biometricsAvailable = _biometricsAvailable ?? false;

          return ListView(
            padding: EdgeInsets.fromLTRB(
                16, 16, 16, 24 + MediaQuery.of(context).padding.bottom),
            children: [
              _ProfileCard(name: widget.employeeName),
              const SizedBox(height: 22),
              const _SectionTitle('Ko\'rinish'),
              _SettingCard(
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  secondary: Icon(
                    isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                    color: AppColors.primary,
                  ),
                  title: const Text('Tun rejimi'),
                  subtitle: Text(
                    isDark
                        ? 'Qorong\'i ko\'rinish yoqilgan'
                        : 'Yorug\' ko\'rinish',
                    style: theme.textTheme.bodySmall,
                  ),
                  value: isDark,
                  onChanged: (_) => ThemeController.instance.toggle(),
                ),
              ),
              if (widget.access.can(StaffPermission.printReceipt)) ...[
                const SizedBox(height: 22),
                const _SectionTitle('Chek'),
                _SettingCard(
                  child: Column(
                    children: [
                      ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 14),
                        leading: const Icon(Icons.print_rounded,
                            color: AppColors.primary),
                        title: const Text('Printer'),
                        trailing:
                            const Icon(Icons.chevron_right_rounded, size: 20),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const PrinterSettingsScreen(),
                          ),
                        ),
                      ),
                      // Chek ko'rinishi filial uchun umumiy - uni faqat
                      // boshqaruvchi o'zgartiradi.
                      if (widget.access.isAdmin) ...[
                        const Divider(height: 1, indent: 14, endIndent: 14),
                        ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 14),
                          leading: const Icon(Icons.receipt_long_rounded,
                              color: AppColors.primary),
                          title: const Text('Chek ko\'rinishi'),
                          trailing:
                              const Icon(Icons.chevron_right_rounded, size: 20),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const ReceiptSettingsScreen(),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 22),
              const _SectionTitle('Xavfsizlik'),
              _SettingCard(
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 14),
                      secondary: const Icon(Icons.lock_outline_rounded,
                          color: AppColors.primary),
                      title: const Text('PIN-kod'),
                      subtitle: hasPin
                          ? Text('Yoqilgan', style: theme.textTheme.bodySmall)
                          : null,
                      value: hasPin,
                      onChanged: _togglePin,
                    ),
                    if (hasPin) ...[
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 14),
                        leading: const Icon(Icons.password_rounded, size: 22),
                        title: const Text('PIN-kodni o\'zgartirish'),
                        trailing:
                            const Icon(Icons.chevron_right_rounded, size: 20),
                        onTap: _changePin,
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      SwitchListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 14),
                        secondary: Icon(
                          Icons.fingerprint_rounded,
                          color: biometricsAvailable
                              ? AppColors.primary
                              : context.colorTextSecondary,
                        ),
                        title: const Text('Barmoq izi'),
                        subtitle: Text(
                          _biometricsAvailable == null
                              ? 'Tekshirilmoqda...'
                              : biometricsAvailable
                                  ? 'Mavjud'
                                  : 'Bu qurilmada sozlanmagan',
                          style: theme.textTheme.bodySmall,
                        ),
                        value: _lock.biometricEnabled,
                        onChanged:
                            biometricsAvailable ? _toggleBiometric : null,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// PIN o'chirishdan oldin joriy kodni so'raydi.
class _PinConfirmSheet extends StatefulWidget {
  const _PinConfirmSheet();

  @override
  State<_PinConfirmSheet> createState() => _PinConfirmSheetState();
}

class _PinConfirmSheetState extends State<_PinConfirmSheet> {
  final _padKey = GlobalKey<PinPadState>();
  String? _error;

  void _onPin(String pin) {
    if (AppLockService.instance.verifyPin(pin)) {
      Navigator.of(context).pop(true);
      return;
    }
    _padKey.currentState?.clear();
    setState(() => _error = 'PIN-kod noto\'g\'ri');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).padding.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'PIN-kodni o\'chirish',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              _error ?? 'Tasdiqlash uchun joriy kodni kiriting',
              style: theme.textTheme.bodySmall?.copyWith(
                color: _error == null
                    ? context.colorTextSecondary
                    : AppColors.danger,
                fontWeight: _error == null ? FontWeight.w400 : FontWeight.w700,
              ),
            ),
            const SizedBox(height: 22),
            PinPad(key: _padKey, onCompleted: _onPin),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppColors.brandGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Colors.white24,
            child: Text(
              name.isEmpty ? '?' : name[0].toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Xodim' : name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Ilova sozlamalari',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
      ),
    );
  }
}

class _SettingCard extends StatelessWidget {
  const _SettingCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.colorSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colorBorder),
      ),
      child: child,
    );
  }
}
