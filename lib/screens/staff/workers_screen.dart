import 'package:flutter/material.dart';

import '../../models/measure_unit.dart';
import '../../models/staff_access.dart';
import '../../services/staff_report_sources.dart';
import '../../theme/app_colors.dart';
import '../../utils/number_format.dart';
import '../../utils/staff_stats.dart';
import '../../utils/wash_stats.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/report_hero.dart';
import '../../widgets/ui_kit.dart';
import '../dashboard/dashboard_widgets.dart' show DashEmpty;
import 'staff_report_page.dart';
import 'staff_row_card.dart';
import 'worker_detail_screen.dart';

/// Yuvuvchilar ([WorkStage.yuvildi]) yoki qadoqlovchilar
/// ([WorkStage.qadoqlandi]) faoliyati: kim qancha hajm ishlagani va
/// "Ishbay" - shu ish uchun yozilgan pul.
///
/// Ish uni bajargan xodimga yoziladi: yuvish - "Yuvildi" ni bosganga,
/// qadoqlash - "Qadoqlandi" ni bosganga.
///
/// Asosiy ko'rsatkich - HAJM (m², m, kg, dona); xizmatlar soni ikkinchi
/// darajali.
class WorkersScreen extends StatelessWidget {
  const WorkersScreen({
    super.key,
    required this.stage,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    this.sources = const StaffReportSources(),
  });

  final WorkStage stage;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  /// Ma'lumot manbai (standart - Firebase).
  final StaffReportSources sources;

  bool get _isWash => stage == WorkStage.yuvildi;

  @override
  Widget build(BuildContext context) {
    return StaffReportPage(
      sources: sources,
      title: _isWash ? 'Yuvuvchilar' : 'Qadoqlovchilar',
      builder: (context, selection, data) {
        final stats = workerStatsFor(
          orders: data.orders,
          employees: data.employees,
          payroll: data.payroll,
          start: selection.start,
          end: selection.end,
          stage: stage,
        );
        final totals = WorkerTotals(stats);
        final paid = data.payroll.isConfigured;
        final maxArea = stats.fold<double>(
            0, (m, s) => s.volume.squareMeters > m ? s.volume.squareMeters : m);
        final maxItems =
            stats.fold<int>(0, (m, s) => s.itemCount > m ? s.itemCount : m);

        return [
          _Hero(
            isWash: _isWash,
            selection: selection,
            totals: totals,
            paid: paid,
          ),
          if (!paid) ...[
            const SizedBox(height: 12),
            const PayrollHint(),
          ],
          const SizedBox(height: 22),
          SectionTitle(
            title: _isWash ? 'Yuvuvchilar' : 'Qadoqlovchilar',
            subtitle: '${totals.working} / ${totals.total} xodim ishlagan',
          ),
          if (stats.isEmpty)
            DashEmpty(
              icon: Icons.groups_outlined,
              text: _isWash
                  ? 'Yuvish vakolati berilgan xodim yo\'q'
                  : 'Qadoqlash vakolati berilgan xodim yo\'q',
            )
          else
            ResponsiveCards(children: [
              for (var i = 0; i < stats.length; i++)
                _WorkerRow(
                  stats: stats[i],
                  rank: stats[i].entries.isEmpty ? 0 : i + 1,
                  isWash: _isWash,
                  paid: paid,
                  progress: maxArea > 0
                      ? stats[i].volume.squareMeters / maxArea
                      : (maxItems > 0 ? stats[i].itemCount / maxItems : 0),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => WorkerDetailScreen(
                        stats: stats[i],
                        stage: stage,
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

class _Hero extends StatelessWidget {
  const _Hero({
    required this.isWash,
    required this.selection,
    required this.totals,
    required this.paid,
  });

  final bool isWash;
  final PeriodSelection selection;
  final WorkerTotals totals;
  final bool paid;

  @override
  Widget build(BuildContext context) {
    final volume = totals.volume;
    final area = volume.squareMeters;
    final others =
        volume.volumes.where((v) => v.unit != MeasureUnit.m2).toList();
    final verb = isWash ? 'Yuvildi' : 'Qadoqlandi';
    return ReportHero(
      icon: isWash
          ? Icons.local_laundry_service_rounded
          : Icons.inventory_2_rounded,
      caption: '$verb · ${selection.title}',
      value: area > 0
          ? formatUnitVolume(area, MeasureUnit.m2)
          : (others.isNotEmpty
              ? formatUnitVolume(others.first.quantity, others.first.unit)
              : '0 m²'),
      chips: [
        for (final v in area > 0 ? others : others.skip(1))
          HeroChip(label: formatUnitVolume(v.quantity, v.unit)),
        if (volume.unmeasuredItems > 0)
          HeroChip(
            icon: Icons.straighten_rounded,
            label: '${volume.unmeasuredItems} ta o\'lchanmagan',
          ),
      ],
      stats: [
        if (paid)
          HeroStat(
              value: formatAmount(totals.earnings), label: 'Ishbay, so\'m'),
        HeroStat(value: '${volume.totalItems}', label: 'Xizmat'),
        if (isWash)
          HeroStat(value: '${totals.reworks}', label: 'Qayta yuvish')
        else
          HeroStat(value: '${totals.working}', label: 'Ishlagan xodim'),
      ],
    );
  }
}

/// Maosh sozlanmagan bo'lsa - ishbay hisoblanmasligini tushuntiradi.
class PayrollHint extends StatelessWidget {
  const PayrollHint({super.key});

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
              'Ishbay narxlari hali kiritilmagan. Ularni "Maosh" bo\'limida '
              'belgilang - shundan keyin har bir xodimning ishbayi shu yerda '
              'ko\'rinadi.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkerRow extends StatelessWidget {
  const _WorkerRow({
    required this.stats,
    required this.rank,
    required this.isWash,
    required this.paid,
    required this.progress,
    required this.onTap,
  });

  final WorkerStats stats;
  final int rank;
  final bool isWash;
  final bool paid;
  final double progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final summary = volumeSummary(stats.volume);
    final idle = stats.isIdle;
    final details = <String>[
      if (summary.isNotEmpty) summary,
      if (stats.volume.unmeasuredItems > 0)
        '${stats.volume.unmeasuredItems} ta o\'lchanmagan',
      if (stats.reworkEntries.isNotEmpty)
        '${stats.reworkEntries.length} ta qayta yuvish',
    ];
    final color =
        isWash ? AppColors.statusWashing : AppColors.statusReadyDelivery;

    return StaffRowCard(
      name: stats.name,
      rank: rank,
      subtitle: idle
          ? (isWash ? 'Bu davrda yuvmagan' : 'Bu davrda qadoqlamagan')
          : (details.isEmpty
              ? '${stats.itemCount} ta xizmat'
              : details.join(' · ')),
      value: paid ? formatAmount(stats.earnings) : '${stats.itemCount}',
      valueLabel: paid ? 'ishbay' : 'xizmat',
      valueColor: paid && stats.earnings > 0
          ? AppColors.success
          : (idle ? context.colorTextSecondary : null),
      footer: stats.entries.isEmpty
          ? null
          : ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress.clamp(0, 1).toDouble(),
                minHeight: 5,
                backgroundColor: context.colorSurfaceMuted,
                color: color,
              ),
            ),
      onTap: onTap,
    );
  }
}
