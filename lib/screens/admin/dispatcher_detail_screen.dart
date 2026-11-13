import 'package:flutter/material.dart';

import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../theme/app_colors.dart';
import '../../utils/dispatcher_stats.dart';
import '../../utils/date_utils.dart';
import '../../utils/money.dart';
import '../../utils/number_format.dart';
import '../../utils/staff_stats.dart';
import '../../widgets/order_card.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/phone_link.dart';
import '../../widgets/report_hero.dart';
import '../dashboard/dashboard_widgets.dart';

/// Bitta dispetcherning tanlangan davrdagi to'liq hisoboti.
///
/// Ma'lumot ro'yxat sahifasida allaqachon yuklangan - qo'shimcha Firebase
/// so'rovi ochilmaydi, sahifa darhol ochiladi.
class DispatcherDetailScreen extends StatelessWidget {
  const DispatcherDetailScreen({
    super.key,
    required this.stat,
    required this.selection,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final DispatcherStat stat;
  final PeriodSelection selection;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  Widget build(BuildContext context) {
    final byDay = groupByDay<Order>(stat.orders, (o) => o.createdAt);

    return Scaffold(
      appBar: AppBar(title: Text(stat.name)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 12, 16, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          ReportHero(
            icon: Icons.support_agent_rounded,
            caption: 'Qabul qildi · ${selection.fullLabel}',
            value: '${stat.count} ta buyurtma',
            chips: [
              HeroChip(
                icon: Icons.sell_rounded,
                label: 'Summa ${formatAmount(stat.totalPrice)}',
              ),
              if (stat.cancelledCount > 0)
                HeroChip(
                  icon: Icons.block_rounded,
                  label: '${stat.cancelledCount} tasi bekor qilingan',
                ),
            ],
            stats: [
              HeroStat(value: '${stat.itemCount}', label: 'Xizmat'),
              HeroStat(value: '${stat.deliveredCount}', label: 'Topshirildi'),
              HeroStat(value: '${stat.openCount}', label: 'Jarayonda'),
            ],
          ),
          if (stat.phone.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: PhoneLink(
                phone: stat.phone,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
          const SizedBox(height: 22),
          const SectionTitle(title: 'Ko\'rsatkichlar'),
          TileGrid(
            children: [
              MetricTile(
                icon: Icons.payments_rounded,
                color: AppColors.success,
                value: fmtSom(stat.receivedTotal),
                label: 'Kelgan pul',
                caption: 'shu buyurtmalar bo\'yicha',
              ),
              MetricTile(
                icon: Icons.schedule_send_rounded,
                color: AppColors.statusReadyDelivery,
                value: fmtSom(stat.prepaidTaken),
                label: 'Oldindan olgani',
                caption: 'o\'zi qabul qilgan avans',
              ),
              MetricTile(
                icon: Icons.account_balance_wallet_rounded,
                color: AppColors.danger,
                value: fmtSom(stat.debtTotal),
                label: 'Qarzda qolgan',
                caption: 'yopilmagan qarz',
                alert: hasMoney(stat.debtTotal),
              ),
              MetricTile(
                icon: Icons.local_shipping_rounded,
                color: AppColors.statusPickup,
                value: '${stat.pickupCount}',
                label: 'Olib kelish',
                caption: 'manzildan olindi',
              ),
              MetricTile(
                icon: Icons.storefront_rounded,
                color: AppColors.accent,
                value: '${stat.selfCount}',
                label: 'O\'zi kelgan',
                caption: 'mijoz sexga keltirdi',
              ),
              MetricTile(
                icon: Icons.check_circle_rounded,
                color: AppColors.statusDelivered,
                value: '${stat.deliveredCount}',
                label: 'Topshirilgan',
                caption: '${stat.openCount} tasi jarayonda',
              ),
            ],
          ),
          if (byDay.length > 1) ...[
            const SizedBox(height: 22),
            const SectionTitle(title: 'Kunlar kesimi'),
            _DayBreakdown(byDay: byDay),
          ],
          const SizedBox(height: 22),
          SectionTitle(
            title: 'Qabul qilingan buyurtmalar',
            subtitle: '${stat.count} ta',
          ),
          ResponsiveCards(children: [
            for (final order in stat.orders)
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

/// Kunlar bo'yicha qisqa taqsimot - eng band kunga nisbatan chiziq.
class _DayBreakdown extends StatelessWidget {
  const _DayBreakdown({required this.byDay});

  final List<MapEntry<DateTime, List<Order>>> byDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busiest =
        byDay.fold<int>(0, (m, e) => e.value.length > m ? e.value.length : m);

    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      radius: 16,
      child: Column(
        children: [
          for (var i = 0; i < byDay.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  indent: 14,
                  endIndent: 14,
                  color: context.colorBorder),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  SizedBox(
                    width: 118,
                    child: Text(
                      dayWithWeekdayLabel(byDay[i].key),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value:
                            busiest == 0 ? 0 : byDay[i].value.length / busiest,
                        minHeight: 7,
                        backgroundColor: context.colorSurfaceMuted,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${byDay[i].value.length}',
                      textAlign: TextAlign.right,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
