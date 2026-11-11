import 'package:flutter/material.dart';

import '../models/order.dart';
import '../models/order_status.dart';
import '../theme/app_colors.dart';
import 'ui_kit.dart';
import '../utils/number_format.dart';

/// Buyurtma kartasidagi pul holati: to'langan va qolgan summa.
///
/// Ro'yxatdagi kartada bir qatorda ixcham ko'rinadi, buyurtma ichida esa
/// chegirma va qarzdorlik bilan birga to'liq yoziladi.
class OrderMoneyLine extends StatelessWidget {
  const OrderMoneyLine({super.key, required this.order, this.detailed = false});

  final Order order;

  /// true - buyurtma ichidagi to'liq ko'rinish.
  final bool detailed;

  /// Pul haqida ko'rsatadigan narsa bormi.
  static bool hasSomethingToShow(Order order) =>
      order.totalPrice > 0 ||
      order.totalReceived > 0 ||
      order.discountAmount > 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final paid = order.totalReceived;
    final remaining = order.remainingAmount;
    final overpaid = order.overpaidAmount;
    final delivered = order.status == OrderStatus.yetgazildi;

    if (!detailed) {
      // Ro'yxatdagi karta - faqat eng kerakli ikki raqam.
      if (paid <= 0 && remaining <= 0) return const SizedBox.shrink();
      return Row(
        children: [
          Icon(Icons.payments_outlined,
              size: 14, color: context.colorTextSecondary),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              [
                if (paid > 0) 'To\'landi: ${formatAmount(paid)}',
                if (remaining > 0) 'Qoldi: ${formatAmount(remaining)}',
                if (remaining <= 0 && paid > 0) 'To\'liq to\'langan',
              ].join('  ·  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: remaining > 0
                    ? (delivered
                        ? AppColors.danger
                        : context.colorTextSecondary)
                    : AppColors.success,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        _row(context, 'Buyurtma narxi', fmtSom(order.totalPrice)),
        if (order.discountAmount > 0)
          _row(context, 'Chegirma', fmtSom(order.discountAmount),
              color: AppColors.warning),
        _row(context, 'To\'landi', fmtSom(paid), color: AppColors.success),
        if (remaining > 0)
          _row(
            context,
            delivered ? 'Qarzdorlik' : 'Qoldi',
            fmtSom(remaining),
            color: delivered ? AppColors.danger : null,
            bold: true,
          ),
        if (overpaid > 0)
          _row(context, 'Ortiqcha to\'langan', fmtSom(overpaid),
              color: AppColors.accent),
        if (remaining <= 0 && overpaid <= 0 && paid > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                const Icon(Icons.check_circle_rounded,
                    size: 15, color: AppColors.success),
                const SizedBox(width: 6),
                Text(
                  'To\'liq to\'langan',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    Color? color,
    bool bold = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: LabelValueRow(
        label: label,
        value: value,
        labelStyle: theme.textTheme.bodyMedium,
        valueStyle: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
