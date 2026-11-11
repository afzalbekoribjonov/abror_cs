import 'package:flutter/material.dart';

import '../models/order.dart';
import '../models/order_status.dart';
import '../theme/app_colors.dart';
import '../utils/delivery_stats.dart';
import '../utils/money.dart';
import '../utils/number_format.dart';
import 'order_money_line.dart';
import 'shortfall_picker.dart';

/// Qabul qilingan to'lov haqidagi javob.
class TakePaymentResult {
  const TakePaymentResult({
    required this.amount,
    required this.method,
    required this.forgiveRemainder,
  });

  final double amount;
  final String method;

  /// true bo'lsa - qolgan qoldiq skidka qilinadi va qarz yopiladi.
  final bool forgiveRemainder;
}

/// Mijozdan pul qabul qilish oynasi.
///
/// Buyurtmaning istalgan bosqichida ochiladi va ikki xil ishlaydi:
///
///  * **Topshirishdan oldin** - oldindan yoki qisman to'lov. Xizmatlar
///    hali qo'shilmagan bo'lsa umumiy narx noma'lum, shu sabab summa
///    erkin kiritiladi. Qoldiq keyin topshirishda olinadi, ya'ni uni
///    hozir "qarz" deb belgilashning ma'nosi yo'q.
///
///  * **Topshirilgandan keyin** - qarzni yopish. Bu yerda qoldiqdan kam
///    summa kiritilsa, qolgani nima bo'lishi so'raladi: yana **qarz**
///    bo'lib turadimi yoki **skidka** qilinadimi.
class TakePaymentSheet extends StatefulWidget {
  const TakePaymentSheet({
    super.key,
    required this.order,
    required this.allowDiscount,
  });

  final Order order;

  /// "Skidka berish" vakolati. Yo'q bo'lsa qoldiq faqat qarz bo'la oladi.
  final bool allowDiscount;

  @override
  State<TakePaymentSheet> createState() => _TakePaymentSheetState();
}

class _TakePaymentSheetState extends State<TakePaymentSheet> {
  final _amountCtrl = TextEditingController();
  String _method = cashPaymentLabel;
  ShortfallKind _shortfallKind = ShortfallKind.debt;
  String? _error;

  Order get _order => widget.order;

  double get _remaining => _order.remainingAmount;

  bool get _knownTotal => _order.totalPrice > 0;

  /// Buyurtma topshirilgan - demak bu qarzni yopish.
  bool get _isSettlement => _order.status == OrderStatus.yetgazildi;

  double get _entered => parseAmount(_amountCtrl.text);

  /// Shu to'lovdan keyin ham yopilmay qoladigan summa.
  double get _shortfall {
    if (!_knownTotal) return 0;
    final diff = _remaining - som(_entered);
    return diff > 0 ? diff : 0;
  }

  @override
  void initState() {
    super.initState();
    // Odatda qolgan summa to'liq olinadi.
    if (_remaining > 0) _amountCtrl.text = formatAmount(_remaining);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (_amountCtrl.text.trim().isEmpty) {
      setState(() => _error = _isSettlement
          ? 'Summani kiriting. Pul olinmagan bo\'lsa 0 yozing.'
          : 'Summani kiriting');
      return;
    }
    final amount = som(_entered);
    if (amount < 0) {
      setState(() => _error = 'Summani to\'g\'ri kiriting');
      return;
    }
    if (_knownTotal && amount > _remaining) {
      setState(() => _error = 'Qolgan summadan ko\'p bo\'lmasin');
      return;
    }

    final forgive = _isSettlement &&
        _shortfall > 0 &&
        widget.allowDiscount &&
        _shortfallKind == ShortfallKind.discount;

    // Nol summa faqat bitta holatda ma'noli: qarzning HAMMASI skidka
    // qilinayotganda. Boshqa holatda hech narsa o'zgarmaydi - foydasiz
    // yozuv qolmasligi uchun qaytariladi.
    if (amount == 0 && !forgive) {
      setState(() => _error = _isSettlement
          ? 'Summa kiriting yoki qolganini "Skidka" qiling'
          : 'To\'lov summasini kiriting');
      return;
    }

    Navigator.of(context).pop(TakePaymentResult(
      amount: amount,
      method: _method,
      forgiveRemainder: forgive,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shortfall = _shortfall;
    final showShortfall = _isSettlement && shortfall > 0;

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
              _isSettlement ? 'Qarzni yopish' : 'To\'lov qabul qilish',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              '${_order.code} · ${_order.customerName}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            if (_knownTotal)
              OrderMoneyLine(order: _order, detailed: true)
            else
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Xizmatlar hali o\'lchanmagan - jami summa noma\'lum',
                  style: theme.textTheme.bodySmall,
                ),
              ),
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
            const SizedBox(height: 16),
            TextField(
              controller: _amountCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(),
              inputFormatters: const [ThousandsInputFormatter()],
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: 'Qabul qilingan summa',
                suffixText: 'so\'m',
                errorText: _error,
                helperText: _isSettlement && widget.allowDiscount
                    ? 'Qarzning hammasini skidka qilish uchun 0 yozing'
                    : null,
                helperMaxLines: 2,
                prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
              ),
            ),
            if (showShortfall) ...[
              const SizedBox(height: 16),
              ShortfallPicker(
                shortfall: shortfall,
                kind: _shortfallKind,
                allowDiscount: widget.allowDiscount,
                onChanged: (k) => setState(() => _shortfallKind = k),
                title: 'Qolgan qarz',
                debtSubtitle: 'Qarz bo\'lib turadi, keyin to\'lanadi',
              ),
            ],
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _submit,
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(
                showShortfall && _shortfallKind == ShortfallKind.discount
                    ? 'Qabul qilib, qolganini yopish'
                    : 'To\'lov qilindi',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
