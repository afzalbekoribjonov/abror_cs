import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'ui_kit.dart';
import '../utils/delivery_stats.dart';
import '../utils/number_format.dart';
import '../utils/payment_math.dart';
import 'shortfall_picker.dart';

export 'shortfall_picker.dart' show ShortfallKind;

class PaymentResult {
  const PaymentResult({
    required this.method,
    required this.amount,
    required this.debtAmount,
    required this.discountAmount,
  });

  final String method;
  final double amount;
  final double debtAmount;
  final double discountAmount;
}

/// Yetgazma bo'limida "Yetgazildi" bosilganda ochiladigan to'lov oynasi.
///
/// Kam summa kiritilsa farq avtomatik "skidka" deb yozilmaydi - dastavchik
/// uni aniq tanlaydi: **Qarz** (mijoz keyin to'laydi) yoki **Skidka**
/// (kechirildi). Skidka tanlash faqat tegishli vakolat bo'lganda ochiq.
class PaymentDialog extends StatefulWidget {
  const PaymentDialog({
    super.key,
    required this.orderTotal,
    required this.allowDiscount,
    this.alreadyPaid = 0,
    this.existingDiscount = 0,
  });

  /// Buyurtmaning umumiy narxi. 0 bo'lsa (xizmatlar hali o'lchanmagan)
  /// farqni hisoblashning ma'nosi yo'q - summa erkin kiritiladi.
  final double orderTotal;

  /// "Skidka berish" vakolati. Yo'q bo'lsa farq faqat qarz bo'la oladi.
  final bool allowDiscount;

  /// Mijoz oldindan to'lab qo'ygan summa. Bu yerda faqat QOLGAN pul
  /// so'raladi - allaqachon olingani qayta hisoblanmaydi.
  final double alreadyPaid;

  /// Buyurtmada allaqachon yozilgan chegirma.
  ///
  /// Buyurtma qaytarilib qayta topshirilganda yoki qarz yopishda skidka
  /// berilgan bo'lsa, u yo'qolib ketmasligi kerak: qoldiq shundan keyin
  /// hisoblanadi va natijaga ham qo'shib qaytariladi.
  final double existingDiscount;

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  String _method = cashPaymentLabel;
  final _amountCtrl = TextEditingController();
  ShortfallKind _shortfallKind = ShortfallKind.debt;
  String? _error;

  /// Barcha hisob shu yerda - butun so'mda va test bilan tekshirilgan
  /// (qarang: `DeliveryCalc`).
  late final DeliveryCalc _calc = DeliveryCalc(
    orderTotal: widget.orderTotal,
    existingDiscount: widget.existingDiscount,
    alreadyPaid: widget.alreadyPaid,
  );

  bool get _knownTotal => _calc.knownTotal;

  double get _entered => parseAmount(_amountCtrl.text);

  /// Hali to'lanmagan qoldiq - shu safar olinishi kerak bo'lgan summa.
  double get _due => _calc.due;

  /// Shu to'lovdan keyin ham yetmay qolgan qism.
  double get _shortfall => _calc.shortfall(_entered);

  @override
  void initState() {
    super.initState();
    // Odatda qolgan summa to'liq olinadi - maydon shunga to'ldiriladi,
    // dastavchik faqat kam olgan holatda o'zgartiradi.
    if (_knownTotal && _due > 0) {
      _amountCtrl.text = formatAmount(_due);
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    // Maydon butunlay bo'sh qolsa - bu tasodif bo'lishi mumkin. Pul
    // olinmagan bo'lsa ataylab 0 yozilishi kerak: shunda butun summa
    // bilmasdan qarzga yozilib ketmaydi.
    if (_due > 0 && _amountCtrl.text.trim().isEmpty) {
      setState(
          () => _error = 'Summani kiriting. Pul olinmagan bo\'lsa 0 yozing.');
      return;
    }

    final error = _calc.validate(_entered);
    if (error != null) {
      setState(() => _error = error);
      return;
    }

    // Skidka vakolati bo'lmasa farq faqat qarz bo'la oladi.
    final asDiscount =
        widget.allowDiscount && _shortfallKind == ShortfallKind.discount;
    final settlement = _calc.settle(_entered, asDiscount: asDiscount);
    Navigator.of(context).pop(PaymentResult(
      method: _method,
      amount: settlement.amount,
      debtAmount: settlement.debtAmount,
      // Avvalgi chegirma saqlanadi, yangisi ustiga qo'shiladi.
      discountAmount: settlement.discountAmount,
    ));
  }

  Widget _summaryRow(ThemeData theme, String label, String value,
      {Color? color}) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: LabelValueRow(
        label: label,
        value: value,
        labelStyle: theme.textTheme.bodyMedium,
        valueStyle: theme.textTheme.bodyMedium
            ?.copyWith(fontWeight: FontWeight.w800, color: color),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shortfall = _shortfall;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('To\'lov', style: theme.textTheme.titleMedium),
                ),
                IconButton(
                  tooltip: 'Yopish',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            if (_knownTotal) ...[
              const SizedBox(height: 2),
              _summaryRow(theme, 'Buyurtma narxi', fmtSom(widget.orderTotal)),
              if (widget.existingDiscount > 0)
                _summaryRow(
                  theme,
                  'Chegirma',
                  fmtSom(widget.existingDiscount),
                  color: AppColors.warning,
                ),
              if (widget.alreadyPaid > 0) ...[
                _summaryRow(
                  theme,
                  'Oldindan to\'langan',
                  fmtSom(widget.alreadyPaid),
                  color: AppColors.success,
                ),
                _summaryRow(
                  theme,
                  _due > 0 ? 'Qolgan summa' : 'Qoldiq yo\'q',
                  _due > 0 ? fmtSom(_due) : 'To\'liq to\'langan',
                  color: _due > 0 ? AppColors.primary : AppColors.success,
                ),
              ],
            ],
            const SizedBox(height: 12),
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
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                ThousandsInputFormatter(),
              ],
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: 'Qabul qilingan summa',
                suffixText: 'so\'m',
                helperText: _due > 0
                    ? 'Pul olinmagan bo\'lsa 0 yozing - qolgani qarz yoki '
                        'skidka bo\'ladi'
                    : null,
                helperMaxLines: 2,
              ),
            ),
            if (shortfall > 0) ...[
              const SizedBox(height: 16),
              ShortfallPicker(
                shortfall: shortfall,
                kind: _shortfallKind,
                allowDiscount: widget.allowDiscount,
                onChanged: (k) => setState(() => _shortfallKind = k),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 20),
            ElevatedButton(
                onPressed: _submit, child: const Text('Topshirildi')),
          ],
        ),
      ),
    );
  }
}
