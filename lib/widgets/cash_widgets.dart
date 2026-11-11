import 'package:flutter/material.dart';

import '../models/cash.dart';
import '../theme/app_colors.dart';
import '../utils/date_utils.dart';
import '../utils/money.dart';
import '../utils/number_format.dart';
import 'ui_kit.dart';

/// Naqd va karta summasini kiritish oynasi - kassaga topshirish
/// (xodim) va pulni qabul qilib olish (boshqaruvchi) uchun.
///
/// Maydonlar boshida to'liq qoldiq bilan to'ldiriladi - odatda hammasi
/// topshiriladi. Qoldiqdan ko'p summa kiritib bo'lmaydi.
Future<({double cash, double card})?> showCashAmountSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required String confirmLabel,
  required CashBalance balance,
}) {
  return showModalBottomSheet<({double cash, double card})>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CashAmountSheet(
      title: title,
      subtitle: subtitle,
      confirmLabel: confirmLabel,
      balance: balance,
    ),
  );
}

class _CashAmountSheet extends StatefulWidget {
  const _CashAmountSheet({
    required this.title,
    this.subtitle,
    required this.confirmLabel,
    required this.balance,
  });

  final String title;
  final String? subtitle;
  final String confirmLabel;
  final CashBalance balance;

  @override
  State<_CashAmountSheet> createState() => _CashAmountSheetState();
}

class _CashAmountSheetState extends State<_CashAmountSheet> {
  late final _cashCtrl = TextEditingController(
      text: widget.balance.cash > 0 ? formatAmount(widget.balance.cash) : '');
  late final _cardCtrl = TextEditingController(
      text: widget.balance.card > 0 ? formatAmount(widget.balance.card) : '');
  String? _error;

  @override
  void dispose() {
    _cashCtrl.dispose();
    _cardCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final cash = som(parseAmount(_cashCtrl.text));
    final card = som(parseAmount(_cardCtrl.text));
    String? error;
    if (cash < 0 || card < 0) {
      error = 'Summani to\'g\'ri kiriting';
    } else if (!hasMoney(cash) && !hasMoney(card)) {
      error = 'Summa kiriting';
    } else if (cash > som(widget.balance.cash)) {
      error = 'Naqd pul qo\'ldagidan ko\'p bo\'lmasin';
    } else if (card > som(widget.balance.card)) {
      error = 'Karta summasi qo\'ldagidan ko\'p bo\'lmasin';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop((cash: cash, card: card));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: theme.textTheme.titleMedium),
          if (widget.subtitle != null) ...[
            const SizedBox(height: 2),
            Text(widget.subtitle!, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 18),
          _AmountField(
            controller: _cashCtrl,
            label: 'Naqd pul',
            icon: Icons.payments_rounded,
            max: widget.balance.cash,
          ),
          const SizedBox(height: 12),
          _AmountField(
            controller: _cardCtrl,
            label: 'Karta',
            icon: Icons.credit_card_rounded,
            max: widget.balance.card,
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _submit,
            icon: const Icon(Icons.check_rounded),
            label: Text(widget.confirmLabel),
          ),
        ],
      ),
    );
  }
}

class _AmountField extends StatelessWidget {
  const _AmountField({
    required this.controller,
    required this.label,
    required this.icon,
    required this.max,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final double max;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(),
      inputFormatters: const [ThousandsInputFormatter()],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        suffixText: 'so\'m',
        helperText: 'Qo\'lda: ${fmtSom(max)}',
      ),
    );
  }
}

/// Naqd / karta / jami - uchta ustun.
class CashSplit extends StatelessWidget {
  const CashSplit({
    super.key,
    required this.cash,
    required this.card,
    this.onDark = false,
  });

  final double cash;
  final double card;

  /// Rangli (gradient) fon ustida - oq matn.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      color: onDark ? Colors.white70 : null,
    );
    final valueStyle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w800,
      color: onDark ? Colors.white : null,
    );

    Widget cell(String label, double value) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: labelStyle),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(fmtSom(value), style: valueStyle),
              ),
            ],
          ),
        );

    return Row(
      children: [
        cell('Naqd', cash),
        const SizedBox(width: 10),
        cell('Karta', card),
        const SizedBox(width: 10),
        cell('Jami', cash + card),
      ],
    );
  }
}

/// Kassaga topshirish yozuvi - tarix ro'yxatlari uchun.
class HandoverTile extends StatelessWidget {
  const HandoverTile({
    super.key,
    required this.handover,
    this.showEmployee = false,
    this.trailing,
  });

  final Handover handover;
  final bool showEmployee;
  final Widget? trailing;

  static Color colorOf(HandoverStatus status) {
    switch (status) {
      case HandoverStatus.pending:
        return AppColors.warning;
      case HandoverStatus.confirmed:
        return AppColors.success;
      case HandoverStatus.rejected:
        return AppColors.danger;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = colorOf(handover.status);
    final at = DateTime.fromMillisecondsSinceEpoch(
        handover.decidedAt ?? handover.createdAt);
    final parts = [
      if (hasMoney(handover.cash)) 'Naqd ${fmtSom(handover.cash)}',
      if (hasMoney(handover.card)) 'Karta ${fmtSom(handover.card)}',
    ];
    final status =
        handover.direct ? 'Boshqaruvchi qabul qildi' : handover.status.label;
    final reason = handover.decisionNote?.trim() ?? '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colorSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colorBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              handover.isPending
                  ? Icons.hourglass_top_rounded
                  : handover.status == HandoverStatus.confirmed
                      ? Icons.check_rounded
                      : Icons.close_rounded,
              size: 19,
              color: color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  showEmployee
                      ? (handover.employeeName.isEmpty
                          ? 'Xodim'
                          : handover.employeeName)
                      : fmtSom(handover.total),
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(parts.join(' · '), style: theme.textTheme.bodySmall),
                Text(
                  '$status · ${dayLabel(at)} ${timeLabel(at)}'
                  '${reason.isEmpty ? '' : ' · $reason'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Boshqaruvchi uchun: tasdiq kutayotgan topshirish so'rovi.
class HandoverRequestCard extends StatelessWidget {
  const HandoverRequestCard({
    super.key,
    required this.handover,
    required this.onConfirm,
    required this.onReject,
  });

  final Handover handover;
  final VoidCallback onConfirm;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = DateTime.fromMillisecondsSinceEpoch(handover.createdAt);
    final note = handover.note?.trim() ?? '';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.hourglass_top_rounded,
                  size: 18, color: AppColors.warning),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${handover.employeeName.isEmpty ? 'Xodim' : handover.employeeName} '
                  'kassaga topshirmoqda',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(timeLabel(at), style: theme.textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 10),
          CashSplit(cash: handover.cash, card: handover.card),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Izoh: $note', style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onReject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 15),
                  ),
                  child: const OneLineLabel('Rad etish'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: onConfirm,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 15),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const OneLineLabel('Pulni oldim'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
