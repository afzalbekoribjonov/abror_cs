import 'package:flutter/material.dart';

import '../../models/finance.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../utils/salary_math.dart';
import '../../widgets/metric_list.dart';
import '../../widgets/ui_kit.dart';

/// Oy almashtirgich: ‹ Dekabr 2026 ›. Kelajakdagi oyga o'tilmaydi.
class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({
    super.key,
    required this.month,
    required this.onChanged,
    this.onDark = false,
  });

  /// Oyning 1-kuni.
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final current = DateTime(now.year, now.month);
    final canNext = month.isBefore(current);
    final isCurrent = !canNext;
    final fg = onDark ? Colors.white : context.colorTextPrimary;
    final muted = onDark ? Colors.white70 : context.colorTextSecondary;
    return Material(
      color:
          onDark ? Colors.white.withValues(alpha: 0.14) : context.colorSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: onDark
              ? Colors.white.withValues(alpha: 0.24)
              : context.colorBorder,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Oldingi oy',
            color: fg,
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => onChanged(DateTime(month.year, month.month - 1)),
          ),
          Expanded(
            child: InkWell(
              onTap: isCurrent ? null : () => onChanged(current),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    Text(
                      monthLabel(month),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                    Text(
                      isCurrent ? 'Joriy oy' : 'Joriy oyga qaytish',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(fontSize: 11.5, color: muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Keyingi oy',
            color: fg,
            disabledColor: onDark ? Colors.white30 : context.colorBorder,
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: canNext
                ? () => onChanged(DateTime(month.year, month.month + 1))
                : null,
          ),
        ],
      ),
    );
  }
}

Color salaryStatusColor(SalaryStatus status) => switch (status) {
      SalaryStatus.current => AppColors.primary,
      SalaryStatus.paid => AppColors.success,
      SalaryStatus.partial => AppColors.statusPickup,
      SalaryStatus.unpaid => AppColors.warning,
      SalaryStatus.debt => AppColors.danger,
      SalaryStatus.none => AppColors.statusWarehouse,
    };

IconData salaryStatusIcon(SalaryStatus status) => switch (status) {
      SalaryStatus.current => Icons.timelapse_rounded,
      SalaryStatus.paid => Icons.check_circle_rounded,
      SalaryStatus.partial => Icons.incomplete_circle_rounded,
      SalaryStatus.unpaid => Icons.schedule_rounded,
      SalaryStatus.debt => Icons.error_rounded,
      SalaryStatus.none => Icons.remove_circle_outline_rounded,
    };

class SalaryStatusPill extends StatelessWidget {
  const SalaryStatusPill({super.key, required this.status});

  final SalaryStatus status;

  @override
  Widget build(BuildContext context) => Pill(
        label: status.label,
        color: salaryStatusColor(status),
        icon: salaryStatusIcon(status),
      );
}

/// Qoldiq matni: "Berilishi kerak", "Qarzdor", "Hisob teng".
({String label, Color color}) balanceLabel(SalarySummary s) {
  if (s.isDebt) return (label: 'Qarzdor', color: AppColors.danger);
  if (s.balance >= 1) {
    return (
      label: s.isRunning ? 'Hozircha hisoblangan qoldiq' : 'Berilishi kerak',
      color: s.isRunning ? AppColors.primary : AppColors.warning,
    );
  }
  return (label: 'Hisob teng', color: AppColors.success);
}

IconData salaryEntryIcon(SalaryEntryType type) => switch (type) {
      SalaryEntryType.advance => Icons.volunteer_activism_rounded,
      SalaryEntryType.salary => Icons.payments_rounded,
      SalaryEntryType.bonus => Icons.add_circle_rounded,
      SalaryEntryType.reward => Icons.emoji_events_rounded,
      SalaryEntryType.fine => Icons.remove_circle_rounded,
    };

Color salaryEntryColor(SalaryEntryType type) => switch (type) {
      SalaryEntryType.advance => AppColors.statusPickup,
      SalaryEntryType.salary => AppColors.primary,
      SalaryEntryType.bonus => AppColors.success,
      SalaryEntryType.reward => AppColors.statusReadyDelivery,
      SalaryEntryType.fine => AppColors.danger,
    };

/// Hisob tafsiloti: hisoblangan → berilgan → qoldiq.
class SalaryBreakdownCard extends StatelessWidget {
  const SalaryBreakdownCard({
    super.key,
    required this.summary,
    this.title = 'Hisob-kitob',
  });

  final SalarySummary summary;
  final String title;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final ish = s.ishbay;
    final ishParts = [
      if (ish.wash > 0) 'yuvish ${formatAmount(ish.wash)}',
      if (ish.pack > 0) 'qadoqlash ${formatAmount(ish.pack)}',
      if (ish.delivery > 0) 'yetkazish ${formatAmount(ish.delivery)}',
    ];
    final closed = s.data.close;
    final bal = balanceLabel(s);
    return MetricListCard(
      title: title,
      subtitle: closed == null
          ? (s.isRunning ? 'Oy davom etmoqda - jonli hisob' : 'Oy yopilmagan')
          : 'Yopilgan · ${dayLabel(DateTime.fromMillisecondsSinceEpoch(closed.at))}'
              '${closed.byName.isEmpty ? '' : ' · ${closed.byName}'}',
      icon: Icons.calculate_rounded,
      color: AppColors.primary,
      rows: [
        if (s.fixed > 0)
          MetricRow(
            label: 'Qat\'iy oylik',
            icon: Icons.event_repeat_rounded,
            value: fmtSom(s.fixed),
          ),
        MetricRow(
          label: 'Ishbay',
          icon: Icons.handyman_rounded,
          value: fmtSom(ish.total),
          caption:
              closed != null || ishParts.isEmpty ? null : ishParts.join(' · '),
        ),
        if (s.bonus > 0)
          MetricRow(
            label: 'Bonus',
            icon: salaryEntryIcon(SalaryEntryType.bonus),
            color: salaryEntryColor(SalaryEntryType.bonus),
            value: '+${fmtSom(s.bonus)}',
            valueColor: AppColors.success,
          ),
        if (s.reward > 0)
          MetricRow(
            label: 'Mukofot',
            icon: salaryEntryIcon(SalaryEntryType.reward),
            color: salaryEntryColor(SalaryEntryType.reward),
            value: '+${fmtSom(s.reward)}',
            valueColor: AppColors.success,
          ),
        if (s.fine > 0)
          MetricRow(
            label: 'Jarima',
            icon: salaryEntryIcon(SalaryEntryType.fine),
            color: salaryEntryColor(SalaryEntryType.fine),
            value: '−${fmtSom(s.fine)}',
            valueColor: AppColors.danger,
          ),
        if (s.carryIn.abs() >= 1)
          MetricRow(
            label:
                s.carryIn > 0 ? 'O\'tgan oydan qoldiq' : 'O\'tgan oydan qarz',
            icon: Icons.history_rounded,
            color: s.carryIn > 0 ? AppColors.success : AppColors.danger,
            value: s.carryIn > 0
                ? '+${fmtSom(s.carryIn)}'
                : '−${fmtSom(-s.carryIn)}',
            valueColor: s.carryIn > 0 ? AppColors.success : AppColors.danger,
          ),
        MetricRow(
          label: 'Hisoblangan',
          icon: Icons.functions_rounded,
          value: fmtSom(s.earned + s.carryIn),
          valueColor: context.colorTextPrimary,
        ),
        if (s.advances > 0)
          MetricRow(
            label: 'Avanslar',
            icon: salaryEntryIcon(SalaryEntryType.advance),
            color: salaryEntryColor(SalaryEntryType.advance),
            value: '−${fmtSom(s.advances)}',
          ),
        if (s.payouts > 0)
          MetricRow(
            label: 'Oylik berildi',
            icon: salaryEntryIcon(SalaryEntryType.salary),
            color: salaryEntryColor(SalaryEntryType.salary),
            value: '−${fmtSom(s.payouts)}',
          ),
      ],
      total: MetricTotalRow(
        label: bal.label,
        value: fmtSom(s.balance.abs()),
        color: bal.color,
      ),
    );
  }
}

/// Oylik hisobidagi bitta yozuv.
class SalaryEntryTile extends StatelessWidget {
  const SalaryEntryTile({super.key, required this.entry, this.onDelete});

  final SalaryEntry entry;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = entry;
    final color = salaryEntryColor(e.type);
    final at = DateTime.fromMillisecondsSinceEpoch(e.at);
    final plus =
        e.type == SalaryEntryType.bonus || e.type == SalaryEntryType.reward;
    final sub = [
      '${dayLabel(at)}, ${timeLabel(at)}',
      if (e.type.payout) e.method.label.toLowerCase(),
      if (e.byName.isNotEmpty) e.byName,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Row(
        children: [
          IconBubble(icon: salaryEntryIcon(e.type), color: color, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.type.label,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                if (e.note.isNotEmpty)
                  Text(
                    e.note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.colorTextPrimary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${plus ? '+' : '−'}${fmtSom(e.amount)}',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: plus
                  ? AppColors.success
                  : e.type == SalaryEntryType.fine
                      ? AppColors.danger
                      : context.colorTextPrimary,
            ),
          ),
          if (onDelete != null)
            IconButton(
              tooltip: 'O\'chirish',
              visualDensity: VisualDensity.compact,
              color: context.colorTextSecondary,
              icon: const Icon(Icons.more_vert_rounded),
              onPressed: onDelete,
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}
