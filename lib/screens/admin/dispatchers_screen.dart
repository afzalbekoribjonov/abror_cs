import 'package:flutter/material.dart';

import '../../models/staff_access.dart';
import '../../services/staff_report_sources.dart';
import '../../theme/app_colors.dart';
import '../../utils/dispatcher_stats.dart';
import '../../utils/number_format.dart';
import '../../widgets/report_hero.dart';
import '../../widgets/ui_kit.dart';
import '../dashboard/dashboard_widgets.dart' show DashEmpty;
import '../staff/staff_report_page.dart';
import '../staff/staff_row_card.dart';
import 'dispatcher_detail_screen.dart';

/// "Dispetcherlar" - buyurtma qabul qiluvchilar statistikasi.
///
/// Sanoq buyurtma YARATILGAN sana bo'yicha yuritiladi: buyurtma keyingi
/// oyda topshirilgan bo'lsa ham, uni qabul qilgan xodimning ishi aynan
/// qabul qilgan kuniga tegishli. Shu sabab Firebase'dan faqat tanlangan
/// davrda yaratilgan buyurtmalar so'raladi - butun tarix yuklanmaydi.
///
/// Ro'yxatda buyurtma qabul qilish vakolati bor barcha faol xodimlar
/// turadi - bu davrda buyurtma olmagan bo'lsa ham (kim ishlamaganini
/// ko'rish ham muhim).
class DispatchersScreen extends StatelessWidget {
  const DispatchersScreen({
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
      title: 'Dispetcherlar',
      scope: StaffOrdersScope.created,
      withMoney: false,
      builder: (context, selection, data) {
        final stats = dispatcherStats(
          orders: data.orders,
          employees: data.employees,
          start: selection.start,
          end: selection.end,
        );
        final orderCount = stats.fold<int>(0, (s, d) => s + d.count);
        final cancelled = stats.fold<int>(0, (s, d) => s + d.cancelledCount);
        final items = stats.fold<int>(0, (s, d) => s + d.itemCount);
        final total = stats.fold<double>(0, (s, d) => s + d.totalPrice);
        final delivered = stats.fold<int>(0, (s, d) => s + d.deliveredCount);
        final working = stats.where((d) => d.count > 0).length;

        return [
          ReportHero(
            icon: Icons.support_agent_rounded,
            caption: 'Qabul qilindi · ${selection.title}',
            value: '$orderCount ta buyurtma',
            chips: [
              HeroChip(
                icon: Icons.groups_rounded,
                label: '$working ta xodim qabul qilgan',
              ),
              if (cancelled > 0)
                HeroChip(
                  icon: Icons.block_rounded,
                  label: '$cancelled tasi bekor qilingan',
                ),
            ],
            stats: [
              HeroStat(value: '$items', label: 'Xizmat'),
              HeroStat(value: formatAmount(total), label: 'Summa, so\'m'),
              HeroStat(value: '$delivered', label: 'Topshirildi'),
            ],
          ),
          const SizedBox(height: 22),
          SectionTitle(
            title: 'Dispetcherlar',
            subtitle: '$working / ${stats.length} xodim buyurtma olgan',
          ),
          if (stats.isEmpty)
            const DashEmpty(
              icon: Icons.support_agent_outlined,
              text: 'Buyurtma qabul qila oladigan xodim yo\'q',
            )
          else
            ResponsiveCards(children: [
              for (var i = 0; i < stats.length; i++)
                _DispatcherRow(
                  stat: stats[i],
                  rank: stats[i].count == 0 ? 0 : i + 1,
                  onTap: stats[i].count == 0
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => DispatcherDetailScreen(
                                stat: stats[i],
                                selection: selection,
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

class _DispatcherRow extends StatelessWidget {
  const _DispatcherRow({
    required this.stat,
    required this.rank,
    required this.onTap,
  });

  final DispatcherStat stat;
  final int rank;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final active = stat.count > 0;
    return StaffRowCard(
      name: stat.name,
      rank: rank,
      subtitle: active
          ? '${stat.count} buyurtma · ${stat.itemCount} xizmat'
          : (stat.isEmployee ? 'Bu davrda buyurtma olmagan' : 'Boshqaruvchi'),
      value: '${stat.count}',
      valueLabel: 'buyurtma',
      valueColor: active ? AppColors.primary : context.colorTextSecondary,
      footer: !active
          ? null
          : StaffPills(children: [
              Pill(
                icon: Icons.sell_rounded,
                label: fmtSom(stat.totalPrice),
                color: AppColors.primary,
              ),
              if (stat.deliveredCount > 0)
                Pill(
                  label: '${stat.deliveredCount} topshirildi',
                  color: AppColors.statusDelivered,
                ),
              if (stat.openCount > 0)
                Pill(
                  label: '${stat.openCount} jarayonda',
                  color: AppColors.statusWashing,
                ),
              if (stat.cancelledCount > 0)
                Pill(
                  label: '${stat.cancelledCount} bekor',
                  color: AppColors.danger,
                ),
            ]),
      onTap: onTap,
    );
  }
}
