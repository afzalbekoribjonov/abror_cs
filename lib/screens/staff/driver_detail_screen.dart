import 'package:flutter/material.dart';

import '../../models/cash.dart';
import '../../models/order.dart';
import '../../models/payroll.dart';
import '../../models/staff_access.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/money.dart';
import '../../utils/number_format.dart';
import '../../utils/staff_stats.dart';
import '../../widgets/order_card.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/report_hero.dart';
import '../dashboard/dashboard_widgets.dart';
import '../orders/order_detail_screen.dart';

/// Bitta dastavchining tanlangan davrdagi hisoboti: yig'gan puli, hozir
/// qo'lidagi puli, topshirgan xizmatlari (va ulardan ishbay), olib
/// kelgan buyurtmalari.
class DriverDetailScreen extends StatelessWidget {
  const DriverDetailScreen({
    super.key,
    required this.stats,
    required this.balance,
    required this.selection,
    required this.payroll,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final DriverStats stats;
  final CashBalance? balance;
  final PeriodSelection selection;
  final Payroll payroll;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  void _openOrder(BuildContext context, Order order) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrderDetailScreen(
          orderId: order.id,
          currentUserId: currentUserId,
          currentUserName: currentUserName,
          access: access,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final paid = payroll.isConfigured;
    final inHand = balance?.total ?? 0;
    // Yetkazib bergan buyurtmalarida mijoz to'lamay qolgan summa.
    final debtLeft =
        stats.delivered.fold<double>(0, (s, o) => s + o.debtAmount);

    // Topshirilgan xizmatlar buyurtma bo'yicha guruhlanadi - bitta
    // buyurtmaning bir necha gilami bitta qatorda ko'rinadi.
    final byOrder = <int, List<HandedItem>>{};
    for (final h in stats.handed) {
      (byOrder[h.order.id] ??= []).add(h);
    }
    final groups = byOrder.values.toList()
      ..sort((a, b) => b.first.at.compareTo(a.first.at));

    return Scaffold(
      appBar: AppBar(title: Text(stats.name)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 12, 16, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          ReportHero(
            icon: Icons.account_balance_wallet_rounded,
            caption: 'Yig\'gan puli · ${selection.fullLabel}',
            value: fmtSom(stats.moneyTotal),
            chips: [
              HeroChip(
                  icon: Icons.payments_rounded,
                  label: 'Naqd ${formatAmount(stats.cash)}'),
              HeroChip(
                  icon: Icons.credit_card_rounded,
                  label: 'Karta ${formatAmount(stats.card)}'),
            ],
            stats: [
              HeroStat(value: '${stats.pickedUp.length}', label: 'Olib keldi'),
              HeroStat(value: '${stats.delivered.length}', label: 'Yetkazdi'),
              HeroStat(value: '${stats.handed.length}', label: 'Xizmat berdi'),
            ],
          ),
          const SizedBox(height: 16),
          TileGrid(
            children: [
              MetricTile(
                icon: Icons.back_hand_rounded,
                color: hasMoney(inHand) ? AppColors.warning : AppColors.success,
                value: fmtSom(inHand),
                label: 'Hozir qo\'lida',
                caption: hasMoney(inHand)
                    ? 'kassaga topshirilmagan'
                    : 'hammasi topshirilgan',
              ),
              MetricTile(
                icon: Icons.local_shipping_rounded,
                color: AppColors.statusDelivered,
                value: fmtSom(stats.handedValue),
                label: 'Topshirilgan summa',
                caption: '${stats.handed.length} ta xizmat narxi',
              ),
              MetricTile(
                icon: Icons.workspace_premium_rounded,
                color: AppColors.primary,
                value: paid ? fmtSom(stats.earnings) : '—',
                label: 'Ishbay',
                caption: paid
                    ? '${compactNumber(payroll.current?.deliveryPercent ?? 0)}% ulush'
                    : 'Maosh sozlanmagan',
              ),
              MetricTile(
                icon: Icons.account_balance_wallet_rounded,
                color: AppColors.danger,
                value: fmtSom(debtLeft),
                label: 'Qarzga qoldi',
                caption: 'yetkazgan buyurtmalarida',
                alert: hasMoney(debtLeft),
              ),
            ],
          ),
          const SizedBox(height: 22),
          SectionTitle(
            title: 'Topshirilgan xizmatlar',
            subtitle: stats.partialHandovers > 0
                ? '${groups.length} ta buyurtma · '
                    '${stats.partialHandovers} tasi qismlab'
                : '${groups.length} ta buyurtma',
          ),
          if (groups.isEmpty)
            const DashEmpty(
              icon: Icons.local_shipping_outlined,
              text: 'Bu davrda topshirilgan xizmat yo\'q',
            )
          else
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              radius: 16,
              child: Column(
                children: [
                  for (var i = 0; i < groups.length; i++) ...[
                    if (i > 0)
                      Divider(
                          height: 1, indent: 14, color: context.colorBorder),
                    _HandedRow(
                      items: groups[i],
                      payroll: paid ? payroll : null,
                      showDate: selection.isMonth,
                      onTap: () => _openOrder(context, groups[i].first.order),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 22),
          SectionTitle(
            title: 'Sexga olib kelgan',
            subtitle: '${stats.pickedUp.length} ta buyurtma',
          ),
          if (stats.pickedUp.isEmpty)
            const DashEmpty(
              icon: Icons.move_to_inbox_outlined,
              text: 'Bu davrda olib kelingan buyurtma yo\'q',
            )
          else
            ResponsiveCards(children: [
              for (final order in stats.pickedUp)
                OrderCard(
                  order: order,
                  currentUserId: currentUserId,
                  currentUserName: currentUserName,
                  access: access,
                ),
            ]),
        ],
      ),
    );
  }
}

class _HandedRow extends StatelessWidget {
  const _HandedRow({
    required this.items,
    required this.payroll,
    required this.showDate,
    required this.onTap,
  });

  final List<HandedItem> items;

  /// null - maosh sozlanmagan, ishbay ko'rsatilmaydi.
  final Payroll? payroll;
  final bool showDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final order = items.first.order;
    final value = items.fold<double>(0, (s, h) => s + h.item.price);
    final pay = payroll == null
        ? null
        : items.fold<double>(
            0, (s, h) => s + payroll!.deliveryPay(h.item, h.at));
    final at = DateTime.fromMillisecondsSinceEpoch(items.first.at);
    final partial = items.any((h) => h.partial);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        order.code,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          order.customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    [
                      '${items.length} ta xizmat',
                      if (partial) 'qismlab',
                      showDate
                          ? '${dayLabel(at)}, ${timeLabel(at)}'
                          : timeLabel(at),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(formatAmount(value),
                        style: theme.textTheme.titleSmall),
                  ),
                  if (pay != null)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '+${formatAmount(pay)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.success,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
