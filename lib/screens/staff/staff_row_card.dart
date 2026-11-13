import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../widgets/ui_kit.dart';

/// "Xodimlar faoliyati" ro'yxatlaridagi bitta xodim qatori.
///
/// Yuqorida: avatar (o'rni medali bilan), ism, qisqa izoh va o'ngda asosiy
/// raqam. Pastda - butun en bo'ylab qo'shimcha qism ([footer]: yorliqlar
/// yoki taraqqiyot chizig'i). Yorliqlar o'ng ustun bilan eni talashmaydi -
/// tor telefonda ham bir qatorga sig'adi.
class StaffRowCard extends StatelessWidget {
  const StaffRowCard({
    super.key,
    required this.name,
    required this.rank,
    required this.subtitle,
    required this.value,
    required this.valueLabel,
    this.valueColor,
    this.footer,
    this.onTap,
  });

  final String name;

  /// 1-3 - medal; 0 - medalsiz (ish qilmagan xodim).
  final int rank;
  final String subtitle;
  final String value;
  final String valueLabel;
  final Color? valueColor;
  final Widget? footer;

  /// null - bosib bo'lmaydi (masalan ko'rsatadigan ish yo'q).
  final VoidCallback? onTap;

  static const _avatar = 42.0;
  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      radius: 18,
      child: LayoutBuilder(builder: (context, constraints) {
        final valueMax = (constraints.maxWidth * 0.3).clamp(64.0, 120.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                RankBadge(
                  rank: rank,
                  child: InitialsAvatar(name: name, size: _avatar),
                ),
                const SizedBox(width: _gap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                ConstrainedBox(
                  // Tor ekranda ism uchun joy qolsin - raqam kichrayadi.
                  constraints: BoxConstraints(maxWidth: valueMax),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          value,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: valueColor,
                          ),
                        ),
                      ),
                      Text(
                        valueLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: onTap == null
                      ? Colors.transparent
                      : context.colorTextSecondary,
                ),
              ],
            ),
            if (footer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(_avatar + _gap, 8, 6, 0),
                child: footer,
              ),
          ],
        );
      }),
    );
  }
}

/// Qator ostidagi rangli yorliqlar.
class StaffPills extends StatelessWidget {
  const StaffPills({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 6, runSpacing: 5, children: children);
  }
}
