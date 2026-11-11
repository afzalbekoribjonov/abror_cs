import 'package:flutter/material.dart';

import '../models/order.dart';
import '../models/order_item.dart';
import '../theme/app_colors.dart';
import 'ui_kit.dart';
import '../utils/delivery_stats.dart';
import '../utils/money.dart';
import '../utils/number_format.dart';
import '../utils/order_copy.dart';
import 'take_payment_sheet.dart';

/// Buyurtmaning tayyor bo'lgan qismini topshirish oynasi.
///
/// Bu yerda qarz yoki skidka so'ralmaydi: buyurtma hali tugamagan,
/// qolgan xizmatlar keyin yetkaziladi va pul o'shanda yakunlanadi.
/// Shu paytda olingan summa o'z sanasi bilan yoziladi - ya'ni bugungi
/// daromadga bugun olingani kiradi.
class PartialDeliverySheet extends StatefulWidget {
  const PartialDeliverySheet({
    super.key,
    required this.order,
    required this.items,
  });

  final Order order;

  /// Hozir topshirilayotgan xizmatlar.
  final List<OrderItem> items;

  @override
  State<PartialDeliverySheet> createState() => _PartialDeliverySheetState();
}

class _PartialDeliverySheetState extends State<PartialDeliverySheet> {
  final _amountCtrl = TextEditingController();
  String _method = cashPaymentLabel;
  String? _error;

  Order get _order => widget.order;

  /// Topshirilayotgan xizmatlarning umumiy narxi.
  double get _itemsTotal =>
      som(widget.items.fold<double>(0, (sum, i) => sum + som(i.price)));

  /// Butun buyurtma bo'yicha hali olinmagan pul.
  double get _remaining => _order.remainingAmount;

  /// Odatda shu qism uchun pul olinadi - lekin buyurtma bo'yicha
  /// qolgan qoldiqdan ko'p bo'lishi mumkin emas (oldindan to'langan
  /// bo'lishi mumkin).
  double get _suggested {
    final value = _itemsTotal < _remaining ? _itemsTotal : _remaining;
    return value < 0 ? 0 : value;
  }

  double get _entered => som(parseAmount(_amountCtrl.text));

  @override
  void initState() {
    super.initState();
    if (_suggested > 0) _amountCtrl.text = formatAmount(_suggested);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = _entered;
    if (amount < 0) {
      setState(() => _error = 'Summani to\'g\'ri kiriting');
      return;
    }
    if (amount > _remaining) {
      setState(() => _error = 'Buyurtma qoldig\'idan ko\'p bo\'lmasin');
      return;
    }
    Navigator.of(context).pop(TakePaymentResult(
      amount: amount,
      method: _method,
      forgiveRemainder: false,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final left =
        _order.items.where((i) => !i.isDelivered).length - widget.items.length;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tayyor qismini topshirish',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 3),
            Text(
              '${_order.code} · ${_order.customerName}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),

            // ---- Topshirilayotgan xizmatlar ----
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.colorSurfaceMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in widget.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_rounded,
                              size: 15, color: AppColors.success),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _itemLabel(item),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                fmtSom(item.price),
                                style: theme.textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 12),
                  LabelValueRow(
                    label: '${widget.items.length} ta xizmat',
                    value: fmtSom(_itemsTotal),
                    labelStyle: theme.textTheme.bodyMedium,
                    valueStyle: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            if (left > 0) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.hourglass_bottom_rounded,
                      size: 15, color: AppColors.warning),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '$left ta xizmat sexda qoladi - buyurtma hali '
                      'yopilmaydi.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 14),
            _row(theme, 'Buyurtma narxi', fmtSom(_order.totalPrice)),
            if (_order.totalReceived > 0)
              _row(theme, 'Avval to\'langan', fmtSom(_order.totalReceived),
                  color: AppColors.success),
            _row(theme, 'Qolgan summa', fmtSom(_remaining),
                color: AppColors.primary, bold: true),

            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: cashPaymentLabel,
                  label: Text(cashPaymentLabel),
                  icon: Icon(Icons.payments_outlined),
                ),
                ButtonSegment(
                  value: cardPaymentLabel,
                  label: Text(cardPaymentLabel),
                  icon: Icon(Icons.credit_card_rounded),
                ),
              ],
              selected: {_method},
              onSelectionChanged: (s) => setState(() => _method = s.first),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(),
              inputFormatters: const [ThousandsInputFormatter()],
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                labelText: 'Qabul qilingan summa',
                suffixText: 'so\'m',
                errorText: _error,
                helperText: 'Pul olinmasa 0 qoldiring',
                prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _submit,
              icon: const Icon(Icons.local_shipping_rounded, size: 18),
              label: Text('${widget.items.length} ta xizmat topshirildi'),
            ),
          ],
        ),
      ),
    );
  }

  String _itemLabel(OrderItem item) {
    final size = shortSizeLabel(item.hajm);
    return size.isEmpty ? item.productName : '${item.productName} ($size)';
  }

  Widget _row(ThemeData theme, String label, String value,
      {Color? color, bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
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
