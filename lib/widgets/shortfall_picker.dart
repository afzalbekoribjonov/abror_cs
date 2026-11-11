import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'ui_kit.dart';
import '../utils/number_format.dart';

/// To'liq olinmagan summa nima deb yozilishi.
enum ShortfallKind {
  /// Mijoz keyin to'laydi - buyurtma "Qarzdorlar" ro'yxatida qoladi.
  debt,

  /// Kechirildi - hech qachon olinmaydi.
  discount,
}

/// Kam olingan summa uchun "Qarz / Skidka" tanlovi.
///
/// Farq hech qachon o'z-o'zidan skidka deb yozilmaydi: pulni qabul
/// qilayotgan xodim uni aniq tanlaydi, chunki ikkalasining moliyaviy
/// ma'nosi butunlay boshqa. Skidka tanlash faqat tegishli vakolat
/// bo'lganda ochiq.
class ShortfallPicker extends StatelessWidget {
  const ShortfallPicker({
    super.key,
    required this.shortfall,
    required this.kind,
    required this.allowDiscount,
    required this.onChanged,
    this.title = 'To\'lanmagan farq',
    this.debtSubtitle = 'Mijoz keyin to\'laydi, qarzdorlarga tushadi',
  });

  final double shortfall;
  final ShortfallKind kind;
  final bool allowDiscount;
  final ValueChanged<ShortfallKind> onChanged;
  final String title;
  final String debtSubtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabelValueRow(
            label: title,
            value: fmtSom(shortfall),
            labelStyle: theme.textTheme.bodyMedium,
            valueStyle: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.warning,
            ),
          ),
          const SizedBox(height: 10),
          _KindOption(
            selected: kind == ShortfallKind.debt,
            icon: Icons.schedule_rounded,
            color: AppColors.danger,
            title: 'Qarz',
            subtitle: debtSubtitle,
            onTap: () => onChanged(ShortfallKind.debt),
          ),
          const SizedBox(height: 8),
          _KindOption(
            selected: kind == ShortfallKind.discount,
            icon: Icons.percent_rounded,
            color: AppColors.success,
            title: 'Skidka',
            subtitle: allowDiscount
                ? 'Kechiriladi, boshqa olinmaydi'
                : 'Bu vakolat sizga berilmagan',
            enabled: allowDiscount,
            onTap: () => onChanged(ShortfallKind.discount),
          ),
        ],
      ),
    );
  }
}

class _KindOption extends StatelessWidget {
  const _KindOption({
    required this.selected,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.enabled = true,
  });

  final bool selected;
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = selected && enabled;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          decoration: BoxDecoration(
            color: context.colorSurface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: active ? color : context.colorBorder,
              width: active ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                active
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 19,
                color: active ? color : context.colorTextSecondary,
              ),
              const SizedBox(width: 10),
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
