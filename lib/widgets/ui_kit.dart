import 'package:flutter/material.dart';

import '../layout/app_layout.dart';
import '../theme/app_colors.dart';

/// Ilovaning umumiy dizayn bo'laklari - barcha sahifalar bir xil
/// ko'rinishda bo'lishi uchun.

/// Oq (tungi rejimda to'q) karta: yumaloq burchak, yengil soya.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = 20,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: borderColor ?? context.colorBorder),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: context.softShadow,
      ),
      child: Material(
        color: color ?? context.colorSurface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Bo'lim sarlavhasi: nomi, ixtiyoriy izoh va o'ngdagi havola.
class SectionTitle extends StatelessWidget {
  const SectionTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.live = false,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Ma'lumot jonli yangilanib turishini bildiruvchi yashil nuqta.
  final bool live;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
      // Desktopda sarlavhalar yonma-yon ustunlarda turadi: tugmali va
      // tugmasiz sarlavha bir xil balandlikda bo'lsa, kartalar bir
      // chiziqdan boshlanadi.
      constraints: BoxConstraints(
        minHeight: AppLayout.isDesktop(context) ? 50 : 0,
      ),
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    if (live) ...[
                      const SizedBox(width: 8),
                      const LiveDot(),
                    ],
                  ],
                ),
                if (subtitle != null)
                  Text(subtitle!, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          if (trailing != null) trailing!,
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(actionLabel!),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Jonli ma'lumot belgisi - yashil nuqta.
class LiveDot extends StatelessWidget {
  const LiveDot({super.key, this.color = AppColors.success});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 6),
        ],
      ),
    );
  }
}

/// Rangli fondagi ikonka (yumaloq kvadrat).
class IconBubble extends StatelessWidget {
  const IconBubble({
    super.key,
    required this.icon,
    required this.color,
    this.size = 38,
    this.filled = false,
  });

  final IconData icon;
  final Color color;
  final double size;

  /// To'liq rangli fon (oq ikonka) - urg'uli joylar uchun.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child:
          Icon(icon, size: size * 0.52, color: filled ? Colors.white : color),
    );
  }
}

/// Kichik rangli yorliq ("Tayyor", "To'xtatilgan").
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.solid = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final fg = solid ? Colors.white : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: solid ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      // Ikonka matn ichida - shunda tor joyda yorliq sig'may qolmaydi,
      // oxiri "…" bilan qisqaradi (Row ichida bunday qilib bo'lmasdi).
      child: Text.rich(
        TextSpan(children: [
          if (icon != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(icon, size: 13, color: fg),
              ),
            ),
          TextSpan(text: label),
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: fg,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// "Nomi ......... qiymati" qatori (masalan "Qoldiq   1 250 000 so'm").
///
/// Qiymat - odatda summa - hech qachon kesilmaydi va qatordan chiqib
/// ketmaydi: qatorning ko'pi bilan [valueShare] qismini oladi, sig'masa
/// kichrayadi. Nomi qolgan joyga joylashadi, kerak bo'lsa ikkinchi
/// qatorga o'tadi.
class LabelValueRow extends StatelessWidget {
  const LabelValueRow({
    super.key,
    required this.label,
    required this.value,
    this.labelStyle,
    this.valueStyle,
    this.valueShare = 0.62,
  });

  final String label;
  final String value;
  final TextStyle? labelStyle;
  final TextStyle? valueStyle;
  final double valueShare;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label, style: labelStyle)),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints:
                BoxConstraints(maxWidth: constraints.maxWidth * valueShare),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(value, maxLines: 1, style: valueStyle),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tugma yozuvi: tor joyda qatorga bo'linib ketmaydi, kerak bo'lsa
/// biroz kichrayadi.
class OneLineLabel extends StatelessWidget {
  const OneLineLabel(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, softWrap: false, style: style),
    );
  }
}

/// Bo'sh holat - ro'yxat o'rnida, sahifa markazida.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 34, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (message != null) ...[
              const SizedBox(height: 4),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Ro'yxat qatori: ikonka, nom, (ixtiyoriy) izoh va qiymat, o'q belgisi.
class NavRow extends StatelessWidget {
  const NavRow({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;

  /// O'ng tomondagi qisqa qiymat ("3", "195 000 so'm").
  final String? value;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              IconBubble(icon: icon, color: color, size: 36),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              if (value != null)
                // Katta summa nomni siqib chiqarmasin: qatorning ko'pi
                // bilan ~40 foizini oladi, sig'masa kichrayadi (raqam
                // hech qachon kesilmaydi).
                ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: constraints.maxWidth * 0.42),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(value!, style: theme.textTheme.titleSmall),
                    ),
                  ),
                ),
              if (trailing != null) trailing!,
              if (onTap != null && trailing == null)
                Icon(Icons.chevron_right_rounded,
                    color: context.colorTextSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bir nechta [NavRow] - bitta kartada, ajratuvchi chiziqlar bilan.
class NavGroup extends StatelessWidget {
  const NavGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: 66, color: context.colorBorder),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Reytingdagi birinchi uchtaga medal belgisi (oltin, kumush, bronza) -
/// avatar burchagida. Boshqa o'rinlarda [child] o'zgarishsiz qaytadi.
class RankBadge extends StatelessWidget {
  const RankBadge({super.key, required this.rank, required this.child});

  final int rank;
  final Widget child;

  static const _medals = [
    Color(0xFFF5B301),
    Color(0xFF9AA5B1),
    Color(0xFFCD7F32),
  ];

  @override
  Widget build(BuildContext context) {
    if (rank < 1 || rank > 3) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: -4,
          bottom: -2,
          child: Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _medals[rank - 1],
              shape: BoxShape.circle,
              border: Border.all(color: context.colorSurface, width: 2),
            ),
            child: Text(
              '$rank',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Kartalarni ekran eniga qarab ustunlarga joylaydi: telefonda bitta,
/// planshet va kompyuterda ikki-uch ustun. Qisqa ro'yxatlar uchun
/// (hamma karta birdan quriladi).
///
/// Bir qatordagi kartalar bir xil balandlikda emas - har biri o'z
/// balandligida, tepadan tekislanadi.
class ResponsiveCards extends StatelessWidget {
  const ResponsiveCards({
    super.key,
    required this.children,
    this.spacing = 10,
    this.minCardWidth = 340,
    this.maxColumns = 3,
  });

  final List<Widget> children;
  final double spacing;

  /// Bitta karta shu endan tor bo'lmaydi.
  final double minCardWidth;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns =
          (constraints.maxWidth / minCardWidth).floor().clamp(1, maxColumns);
      if (columns == 1) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(height: spacing),
              children[i],
            ],
          ],
        );
      }
      final rows = (children.length / columns).ceil();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var r = 0; r < rows; r++) ...[
            if (r > 0) SizedBox(height: spacing),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) SizedBox(width: spacing),
                  Expanded(
                    child: r * columns + c < children.length
                        ? children[r * columns + c]
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      );
    });
  }
}

/// Ism bosh harfi bilan rangli doira. Rang ismga qarab tanlanadi - bir
/// xodim har doim bir xil rangda.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.name, this.size = 36});

  final String name;
  final double size;

  static const _palette = [
    Color(0xFF0B6BCB),
    Color(0xFF8B5CF6),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFE5484D),
    Color(0xFF0EA5E9),
    Color(0xFFEC4899),
  ];

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final initials = parts.take(2).map((p) => p[0].toUpperCase()).join();
    final color = _palette[name.hashCode.abs() % _palette.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.36,
        ),
      ),
    );
  }
}
