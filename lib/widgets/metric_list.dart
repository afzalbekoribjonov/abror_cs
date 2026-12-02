import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'ui_kit.dart';

/// Ko'rsatkichlar kartasi: tepada sarlavha, ostida bir qatorli
/// ko'rsatkichlar ("Gilam ........ 145 m²") va ixtiyoriy yakuniy qator.
///
/// Bosh sahifadagi "Bugungi savdo", "Ishxona faoliyati", xodimning
/// "Mening faoliyatim" va "Daromadim" bloklari shu bitta ko'rinishda -
/// hamma joyda bir xil, o'qilishi oson ro'yxat.
class MetricListCard extends StatelessWidget {
  const MetricListCard({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.rows,
    this.subtitle,
    this.total,
    this.onTap,
    this.trailing,
    this.footer,
    this.emptyText,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final List<Widget> rows;

  /// Pastdagi ajratilgan yakuniy qator ("Jami savdo").
  final Widget? total;

  /// Butun karta bosilganda (batafsil sahifa).
  final VoidCallback? onTap;
  final Widget? trailing;
  final Widget? footer;

  /// [rows] bo'sh bo'lsa ko'rsatiladigan matn.
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
            child: Row(
              children: [
                IconBubble(icon: icon, color: color, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 16.5,
                        ),
                      ),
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
                if (trailing != null) trailing!,
                if (onTap != null)
                  Icon(Icons.chevron_right_rounded,
                      color: context.colorTextSecondary),
              ],
            ),
          ),
          Divider(height: 1, color: context.colorBorder),
          if (rows.isEmpty && emptyText != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Text(emptyText!, style: theme.textTheme.bodySmall),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: context.colorBorder.withValues(alpha: 0.6),
                      ),
                    rows[i],
                  ],
                ],
              ),
            ),
          if (total != null) ...[
            Divider(height: 1, color: context.colorBorder),
            total!,
          ],
          if (footer != null) footer!,
        ],
      ),
    );
  }
}

/// Bir qatorli ko'rsatkich: chapda belgi va nom, o'ngda qiymat.
///
/// Qiymat hech qachon kesilmaydi - sig'masa kichrayadi; nom esa uzun
/// bo'lsa ikki qatorga o'tadi.
class MetricRow extends StatelessWidget {
  const MetricRow({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.color,
    this.caption,
    this.valueCaption,
    this.valueColor,
    this.onTap,
    this.dense = false,
  });

  final String label;
  final String value;

  /// null - rangli nuqta chiziladi.
  final IconData? icon;
  final Color? color;

  /// Nom ostidagi izoh.
  final String? caption;

  /// Qiymat ostidagi kichik izoh ("1 350 000 so'm").
  final String? valueCaption;
  final Color? valueColor;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = color ?? AppColors.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, dense ? 9 : 12, 12, dense ? 9 : 12),
        child: LayoutBuilder(builder: (context, constraints) {
          return Row(
            children: [
              if (icon != null)
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 17, color: accent),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration:
                        BoxDecoration(color: accent, shape: BoxShape.circle),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (caption != null)
                      Text(
                        caption!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints:
                    BoxConstraints(maxWidth: constraints.maxWidth * 0.55),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        value,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: valueColor,
                        ),
                      ),
                    ),
                    if (valueCaption != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          valueCaption!,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded,
                    size: 20, color: context.colorTextSecondary),
              ],
            ],
          );
        }),
      ),
    );
  }
}

/// Kartaning yakuniy qatori - "Jami savdo  1 350 000 so'm".
class MetricTotalRow extends StatelessWidget {
  const MetricTotalRow({
    super.key,
    required this.label,
    required this.value,
    this.color,
    this.caption,
  });

  final String label;
  final String value;
  final Color? color;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? context.colorTextPrimary;
    return Container(
      color: (color ?? AppColors.primary).withValues(alpha: 0.06),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                if (caption != null)
                  Text(caption!, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: c,
                  fontSize: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Karta ichidagi kichik sarlavha (ro'yxat bo'limlari orasida).
class MetricSubheader extends StatelessWidget {
  const MetricSubheader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: context.colorTextSecondary,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
      ),
    );
  }
}
