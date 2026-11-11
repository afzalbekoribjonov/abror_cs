import 'package:flutter/material.dart';

import '../../models/item_status.dart';
import '../../models/order_item.dart';
import '../../theme/app_colors.dart';
import '../../utils/number_format.dart';
import '../../widgets/ui_kit.dart';

export '../../widgets/ui_kit.dart';

/// Bo'lim sarlavhasi (eski nom - boshqa sahifalarda ham ishlatiladi).
typedef DashSection = SectionTitle;

/// Bitta ko'rsatkich kartasi - bosilsa tegishli ro'yxat ochiladi.
class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    this.caption,
    this.onTap,
    this.alert = false,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final String? caption;
  final VoidCallback? onTap;

  /// Diqqat talab qiladigan holat - karta rang bilan ajralib turadi.
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
      color: alert ? color.withValues(alpha: 0.06) : null,
      borderColor: alert ? color.withValues(alpha: 0.45) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBubble(icon: icon, color: color, size: 34),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (caption != null)
            Text(
              caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
        ],
      ),
    );
  }
}

/// Ikki (keng ekranda uch) ustunli katakchalar.
///
/// Katakcha balandligi harf o'lchamiga qarab hisoblanadi - foydalanuvchi
/// telefonda shriftni kattalashtirsa ham matn kesilmaydi.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.withCaption = true});

  final List<Widget> children;
  final bool withCaption;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final extent = 34 +
        scaler.scale(24) * 1.15 +
        scaler.scale(14) * 1.4 +
        (withCaption ? scaler.scale(11.5) * 1.4 : 0) +
        40;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 640 ? 3 : 2;
        return GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: extent,
          ),
          children: children,
        );
      },
    );
  }
}

/// Buyurtma ichidagi bitta xizmatning kichik kartasi.
class ItemMiniCard extends StatelessWidget {
  const ItemMiniCard({super.key, required this.item, this.showPrice = true});

  final OrderItem item;

  /// Narx ko'rsatilsinmi - xodimning qidiruv natijasida ko'rsatilmaydi.
  final bool showPrice;

  static Color colorOf(OrderItem item) {
    if (item.isDelivered) return AppColors.statusDelivered;
    switch (item.status) {
      case ItemStatus.yuvilmoqda:
        return AppColors.statusWashing;
      case ItemStatus.qaytaYuvildi:
        return AppColors.danger;
      case ItemStatus.qadoqlashda:
        return AppColors.statusReadyDelivery;
      case ItemStatus.tayyor:
        return AppColors.success;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = colorOf(item);
    final size = item.isMeasured ? item.hajm : 'O\'lchanmagan';
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 30,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.itemId.isEmpty
                      ? item.productName
                      : '${item.itemId} · ${item.productName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: context.colorTextPrimary,
                  ),
                ),
                Text(
                  showPrice && item.price > 0
                      ? '$size · ${fmtSom(item.price)}'
                      : size,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pill(label: itemStatusLabel(item), color: color),
        ],
      ),
    );
  }
}

/// Bir nechta xizmat kartasi - ustma-ust.
class ItemMiniList extends StatelessWidget {
  const ItemMiniList({super.key, required this.items, this.showPrice = true});

  final List<OrderItem> items;
  final bool showPrice;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          ItemMiniCard(item: items[i], showPrice: showPrice),
        ],
      ],
    );
  }
}

/// Bo'sh holat - kartalar orasida, ixcham.
class DashEmpty extends StatelessWidget {
  const DashEmpty({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: context.colorTextSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

/// Bitta ustun - haftalik grafik uchun.
class ChartBar {
  const ChartBar({
    required this.label,
    required this.value,
    required this.valueLabel,
    this.highlighted = false,
  });

  /// Pastdagi yozuv ("Du").
  final String label;
  final double value;

  /// Ustun tepasidagi qisqa qiymat ("38" yoki "1.2M").
  final String valueLabel;

  /// Bugungi kun - to'liq rangda.
  final bool highlighted;
}

/// Oddiy, aniq ustunli grafik - kutubxonasiz.
class WeekBarChart extends StatelessWidget {
  const WeekBarChart({
    super.key,
    required this.bars,
    required this.color,
    this.height = 150,
  });

  final List<ChartBar> bars;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final max = bars.fold<double>(0, (m, b) => b.value > m ? b.value : m);
    const labelSpace = 34.0;
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final bar in bars)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        bar.value > 0 ? bar.valueLabel : '',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: bar.highlighted
                              ? color
                              : context.colorTextSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOutCubic,
                      height: max <= 0
                          ? 4
                          : 4 + (height - labelSpace - 22) * (bar.value / max),
                      decoration: BoxDecoration(
                        color: bar.highlighted
                            ? color
                            : color.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      bar.label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        fontWeight:
                            bar.highlighted ? FontWeight.w800 : FontWeight.w600,
                        color: bar.highlighted
                            ? context.colorTextPrimary
                            : context.colorTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
