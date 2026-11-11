import 'package:flutter/material.dart';

import '../services/sign_out.dart';

/// AppBar'larga qo'yiladigan umumiy "Chiqish" tugmasi - xodim va
/// boshqaruvchi sessiyasini tozalab, login ekraniga qaytaradi. Tasodifan
/// bosilib qolmasligi uchun avval tasdiqlash so'raladi.
class LogoutAction extends StatelessWidget {
  const LogoutAction({super.key});

  /// Menyu ichidan chaqirish uchun - tugmasiz, faqat amalning o'zi.
  static Future<void> confirmAndLogout(BuildContext context) =>
      const LogoutAction()._confirmAndLogout(context);

  Future<void> _confirmAndLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chiqish'),
        content: const Text('Tizimdan chiqishni tasdiqlaysizmi?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Bekor qilish'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Chiqish'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!context.mounted) return;
    await signOutAndShowLogin(Navigator.of(context));
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Chiqish',
      icon: const Icon(Icons.logout_rounded),
      onPressed: () => _confirmAndLogout(context),
    );
  }
}
