import 'package:flutter/material.dart';

import '../../models/cash.dart';
import '../../models/staff_access.dart';
import '../../services/staff_report_sources.dart';
import '../../theme/app_colors.dart';
import '../../utils/money.dart';
import '../../utils/number_format.dart';
import '../../utils/staff_stats.dart';
import '../../widgets/report_hero.dart';
import '../../widgets/ui_kit.dart';
import '../dashboard/dashboard_widgets.dart' show DashEmpty;
import 'driver_detail_screen.dart';
import 'staff_report_page.dart';
import 'staff_row_card.dart';

/// Dastavchilar faoliyati: sexga olib kelgani, yetkazib bergani, mijozdan
/// yig'gan puli (naqd va karta alohida), hozir qo'lidagi puli va
/// topshirilgan xizmatlar ulushidan ishbay.
class DriversScreen extends StatelessWidget {
  const DriversScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    this.sources = const StaffReportSources(),
  });

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  /// Ma'lumot manbai (standart - Firebase).
  final StaffReportSources sources;

  @override
  Widget build(BuildContext context) {
    return StaffReportPage(
      sources: sources,
      title: 'Dastavchilar',
      builder: (context, selection, data) {
        final stats = driverStatsFor(
          orders: data.orders,
          employees: data.employees,
          payroll: data.payroll,
          start: selection.start,
          end: selection.end,
        );
        final paid = data.payroll.isConfigured;
        final percent = data.payroll.current?.deliveryPercent ?? 0;
        final cash = stats.fold<double>(0, (s, d) => s + d.cash);
        final card = stats.fold<double>(0, (s, d) => s + d.card);
        final pickedUp = stats.fold<int>(0, (s, d) => s + d.pickedUp.length);
        final delivered = stats.fold<int>(0, (s, d) => s + d.delivered.length);
        final handedValue = stats.fold<double>(0, (s, d) => s + d.handedValue);
        final earnings = stats.fold<double>(0, (s, d) => s + d.earnings);
        final inHand = stats.fold<double>(
            0, (s, d) => s + (data.balances[d.employeeId]?.total ?? 0));
        final active = stats.where((d) => !d.isIdle).length;

        return [
          ReportHero(
            icon: Icons.account_balance_wallet_rounded,
            caption: 'Mijozlardan yig\'ilgan pul · ${selection.title}',
            value: fmtSom(cash + card),
            chips: [
              HeroChip(
                  icon: Icons.payments_rounded,
                  label: 'Naqd ${formatAmount(cash)}'),
              HeroChip(
                  icon: Icons.credit_card_rounded,
                  label: 'Karta ${formatAmount(card)}'),
              if (hasMoney(inHand))
                HeroChip(
                  icon: Icons.back_hand_rounded,
                  label: 'Hozir qo\'lida ${formatAmount(inHand)}',
                ),
            ],
            stats: [
              HeroStat(value: '$pickedUp', label: 'Olib keldi'),
              HeroStat(value: '$delivered', label: 'Yetkazdi'),
              paid
                  ? HeroStat(
                      value: formatAmount(earnings), label: 'Ishbay, so\'m')
                  : HeroStat(
                      value: formatAmount(handedValue), label: 'Topshirilgan'),
            ],
          ),
          if (!paid) ...[
            const SizedBox(height: 12),
            const _DriverPayrollHint(),
          ] else if (percent > 0) ...[
            const SizedBox(height: 10),
            Text(
              'Ishbay: topshirilgan har bir xizmat narxidan '
              '${compactNumber(percent)}% · topshirilgan xizmatlar jami '
              '${fmtSom(handedValue)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 22),
          SectionTitle(
            title: 'Dastavchilar',
            subtitle: '$active / ${stats.length} xodim ishlagan',
          ),
          if (stats.isEmpty)
            const DashEmpty(
              icon: Icons.local_shipping_outlined,
              text: 'Yetgazma vakolati berilgan xodim yo\'q',
            )
          else
            ResponsiveCards(children: [
              for (var i = 0; i < stats.length; i++)
                _DriverRow(
                  stats: stats[i],
                  balance: data.balances[stats[i].employeeId],
                  rank: stats[i].isIdle ? 0 : i + 1,
                  paid: paid,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DriverDetailScreen(
                        stats: stats[i],
                        balance: data.balances[stats[i].employeeId],
                        selection: selection,
                        payroll: data.payroll,
                        currentUserId: currentUserId,
                        currentUserName: currentUserName,
                        access: access,
                      ),
                    ),
                  ),
                ),
            ]),
        ];
      },
    );
  }
}

class _DriverPayrollHint extends StatelessWidget {
  const _DriverPayrollHint();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      color: AppColors.warning.withValues(alpha: 0.08),
      borderColor: AppColors.warning.withValues(alpha: 0.35),
      radius: 16,
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded,
              size: 20, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Dastavchi ulushi hali belgilanmagan. Uni "Maosh" bo\'limida '
              'kiriting - shundan keyin har bir dastavchining ishbayi shu '
              'yerda ko\'rinadi.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverRow extends StatelessWidget {
  const _DriverRow({
    required this.stats,
    required this.balance,
    required this.rank,
    required this.paid,
    required this.onTap,
  });

  final DriverStats stats;
  final CashBalance? balance;
  final int rank;
  final bool paid;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final inHand = balance?.total ?? 0;
    final parts = <String>[
      'Olib keldi ${stats.pickedUp.length}',
      'Yetkazdi ${stats.delivered.length}',
      if (stats.partialHandovers > 0) 'Qismlab ${stats.partialHandovers}',
    ];
    final pills = <Widget>[
      if (hasMoney(stats.cash))
        Pill(
          icon: Icons.payments_rounded,
          label: 'Naqd ${formatAmount(stats.cash)}',
          color: AppColors.success,
        ),
      if (hasMoney(stats.card))
        Pill(
          icon: Icons.credit_card_rounded,
          label: 'Karta ${formatAmount(stats.card)}',
          color: AppColors.statusReady,
        ),
      if (hasMoney(inHand))
        Pill(
          icon: Icons.back_hand_rounded,
          label: 'Qo\'lida ${formatAmount(inHand)}',
          color: AppColors.warning,
        ),
      if (paid && hasMoney(stats.earnings))
        Pill(
          icon: Icons.workspace_premium_rounded,
          label: 'Ishbay ${formatAmount(stats.earnings)}',
          color: AppColors.primary,
        ),
    ];
    return StaffRowCard(
      name: stats.name,
      rank: rank,
      subtitle: stats.isIdle ? 'Bu davrda faoliyat yo\'q' : parts.join(' · '),
      value: formatAmount(stats.moneyTotal),
      valueLabel: 'yig\'di',
      valueColor: stats.isIdle ? context.colorTextSecondary : null,
      footer: pills.isEmpty ? null : StaffPills(children: pills),
      onTap: onTap,
    );
  }
}
