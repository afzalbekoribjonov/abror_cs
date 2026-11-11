import 'package:flutter/material.dart';

import 'ui_kit.dart';

/// Vakolat berilmagan bo'lim o'rnida ko'rsatiladi.
///
/// Bo'limning ma'lumotlari umuman yuklanmaydi va ko'rsatilmaydi - xodim
/// faqat o'ziga ochilgan bo'limlarda ishlaydi.
class NoAccessView extends StatelessWidget {
  const NoAccessView({super.key, this.sectionLabel});

  final String? sectionLabel;

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.lock_outline_rounded,
      title: 'Sizda vakolat yo\'q',
      message: 'Boshqaruvchiga murojaat qiling',
    );
  }
}
