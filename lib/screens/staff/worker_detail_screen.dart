import 'package:flutter/material.dart';

import '../../models/measure_unit.dart';
import '../../models/payroll.dart';
import '../../models/staff_access.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../utils/staff_stats.dart';
import '../../utils/wash_stats.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/report_hero.dart';
import '../dashboard/dashboard_widgets.dart';
import '../orders/order_detail_screen.dart';

/// Bitta yuvuvchi/qadoqlovchining tanlangan davrdagi to'liq hisoboti:
/// ishbay, birliklar bo'yicha hajm va har bir bajarilgan ish.
///
/// Ma'lumot ro'yxat sahifasida allaqachon yuklangan - qo'shimcha Firebase
/// so'rovi yo'q, sahifa darhol ochiladi.
class WorkerDetailScreen extends StatelessWidget {
  const WorkerDetailScreen({
    super.key,
    required this.stats,
    required this.stage,
    required this.selection,
    required this.payroll,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final WorkerStats stats;
  final WorkStage stage;
  final PeriodSelection selection;
  final Payroll payroll;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  bool get _isWash => stage == WorkStage.yuvildi;

  void _openOrder(BuildContext context, WorkLogEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrderDetailScreen(
          orderId: entry.order.id,
          currentUserId: currentUserId,
          currentUserName: currentUserName,
          access: access,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final volume = stats.volume;
    final paid = payroll.isConfigured;
    final days = groupByDay<WorkLogEntry>(stats.entries, (e) => e.at);

    return Scaffold(
      appBar: AppBar(title: Text(stats.name)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 12, 16, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          ReportHero(
            icon: paid
                ? Icons.payments_rounded
                : (_isWash
                    ? Icons.local_laundry_service_rounded
                    : Icons.inventory_2_rounded),
            caption: '${paid ? 'Ishbay' : (_isWash ? 'Yuvildi' : 'Qadoqlandi')}'
                ' · ${selection.fullLabel}',
            value: paid
                ? fmtSom(stats.earnings)
                : formatUnitVolume(volume.squareMeters, MeasureUnit.m2),
            chips: [
              HeroChip(
                icon: _isWash
                    ? Icons.local_laundry_service_rounded
                    : Icons.inventory_2_rounded,
                label: _isWash ? 'Yuvuvchi' : 'Qadoqlovchi',
              ),
              if (stats.reworkEntries.isNotEmpty)
                HeroChip(
                  icon: Icons.replay_rounded,
                  label: '${stats.reworkEntries.length} ta qayta yuvish',
                ),
            ],
            stats: [
              HeroStat(value: '${stats.itemCount}', label: 'Xizmat'),
              HeroStat(
                value: compactNumber(volume.squareMeters),
                label: 'm² jami',
              ),
              HeroStat(value: '${days.length}', label: 'Ish kuni'),
            ],
          ),
          const SizedBox(height: 22),
          const SectionTitle(
              title: 'Hajm', subtitle: 'O\'lchov birliklari bo\'yicha'),
          _VolumeGrid(stats: stats),
          if (stats.reworkEntries.isNotEmpty) ...[
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              color: AppColors.danger.withValues(alpha: 0.06),
              borderColor: AppColors.danger.withValues(alpha: 0.3),
              radius: 16,
              child: Row(
                children: [
                  const Icon(Icons.replay_rounded,
                      size: 20, color: AppColors.danger),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${stats.reworkEntries.length} ta xizmat qadoqlashdan '
                      'qaytib, qayta yuvilgan. Qayta yuvish hajm va ishbayga '
                      'qo\'shilmaydi.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          SectionTitle(
            title: _isWash ? 'Yuvilgan xizmatlar' : 'Qadoqlangan xizmatlar',
            subtitle: '${stats.itemCount} ta',
          ),
          if (stats.entries.isEmpty)
            const DashEmpty(
              icon: Icons.event_busy_rounded,
              text: 'Bu davrda bajarilgan ish yo\'q',
            )
          else
            for (final day in days) ...[
              if (selection.isMonth)
                _DayHeader(
                  day: day.key,
                  count: day.value.length,
                  amount: paid
                      ? day.value.fold<double>(
                          0, (s, e) => s + (stats.payByEntry[e] ?? 0))
                      : null,
                ),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                radius: 16,
                child: Column(
                  children: [
                    for (var i = 0; i < day.value.length; i++) ...[
                      if (i > 0)
                        Divider(
                            height: 1, indent: 14, color: context.colorBorder),
                      _EntryRow(
                        entry: day.value[i],
                        pay: paid ? stats.payByEntry[day.value[i]] : null,
                        showDate: false,
                        onTap: () => _openOrder(context, day.value[i]),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          if (stats.reworkEntries.isNotEmpty) ...[
            const SizedBox(height: 10),
            SectionTitle(
              title: 'Qayta yuvilganlar',
              subtitle: '${stats.reworkEntries.length} ta · ishbayga kirmaydi',
            ),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              radius: 16,
              child: Column(
                children: [
                  for (var i = 0; i < stats.reworkEntries.length; i++) ...[
                    if (i > 0)
                      Divider(
                          height: 1, indent: 14, color: context.colorBorder),
                    _EntryRow(
                      entry: stats.reworkEntries[i],
                      pay: null,
                      showDate: selection.isMonth,
                      onTap: () => _openOrder(context, stats.reworkEntries[i]),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _VolumeGrid extends StatelessWidget {
  const _VolumeGrid({required this.stats});

  final WorkerStats stats;

  static IconData _iconFor(MeasureUnit unit) => switch (unit) {
        MeasureUnit.m2 => Icons.square_foot_rounded,
        MeasureUnit.metr => Icons.straighten_rounded,
        MeasureUnit.kg => Icons.scale_rounded,
        MeasureUnit.dona => Icons.tag_rounded,
        MeasureUnit.kichik => Icons.photo_size_select_small_rounded,
        MeasureUnit.katta => Icons.photo_size_select_large_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final volume = stats.volume;
    if (volume.volumes.isEmpty && volume.unmeasuredItems == 0) {
      return const DashEmpty(
        icon: Icons.square_foot_rounded,
        text: 'Hajm yo\'q',
      );
    }
    return TileGrid(
      children: [
        for (final v in volume.volumes)
          MetricTile(
            icon: _iconFor(v.unit),
            color: AppColors.primary,
            value: formatUnitVolume(v.quantity, v.unit),
            label: v.unit.label,
            caption: '${v.itemCount} ta xizmat',
          ),
        if (volume.unmeasuredItems > 0)
          MetricTile(
            icon: Icons.help_outline_rounded,
            color: AppColors.warning,
            value: '${volume.unmeasuredItems}',
            label: 'O\'lchanmagan',
            caption: 'hajmga kirmagan',
          ),
      ],
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.count, this.amount});

  final DateTime day;
  final int count;
  final double? amount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              dayWithWeekdayLabel(day),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                amount == null ? '$count ta' : '$count ta · ${fmtSom(amount!)}',
                style: theme.textTheme.bodySmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.pay,
    required this.showDate,
    required this.onTap,
  });

  final WorkLogEntry entry;
  final double? pay;
  final bool showDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = entry.item;
    final at = DateTime.fromMillisecondsSinceEpoch(entry.at);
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
                  Text(
                    item.productName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    [
                      entry.order.code,
                      item.isMeasured ? item.hajm : 'o\'lchanmagan',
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
            if (pay != null) ...[
              const SizedBox(width: 10),
              Text(
                pay! > 0 ? '+${formatAmount(pay!)}' : '0',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color:
                      pay! > 0 ? AppColors.success : context.colorTextSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
