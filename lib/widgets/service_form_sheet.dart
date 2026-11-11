import 'package:flutter/material.dart';

import '../models/calculation_method.dart';
import '../models/product.dart';
import '../theme/app_colors.dart';
import '../utils/number_format.dart';

/// Formada kiritilgan xizmat ma'lumoti.
class ServiceDraft {
  const ServiceDraft({
    required this.name,
    required this.method,
    required this.price,
    required this.priceSmall,
    required this.priceLarge,
    required this.saveToCatalog,
  });

  final String name;
  final CalculationMethod method;
  final double price;
  final double priceSmall;
  final double priceLarge;

  /// "Xizmatlar ro'yxatiga ham saqlansin" belgilangan.
  final bool saveToCatalog;
}

/// Xizmat kiritish oynasi: nomi, hisoblash usuli va shu usulga mos narx.
///
/// Boshqaruvchining xizmatlar ro'yxatida ham, buyurtmaga ro'yxatda yo'q
/// xizmatni qo'lda qo'shishda ham shu oyna ishlatiladi. [onSubmit]
/// qaytargan qiymat bilan oyna yopiladi.
class ServiceFormSheet extends StatefulWidget {
  const ServiceFormSheet({
    super.key,
    required this.title,
    required this.submitLabel,
    required this.onSubmit,
    this.initial,
    this.canSaveToCatalog = false,
  });

  final String title;
  final String submitLabel;
  final Future<Product?> Function(ServiceDraft draft) onSubmit;
  final Product? initial;

  /// "Ro'yxatga ham saqlash" belgisi ko'rsatilsinmi (faqat boshqaruvchi -
  /// ro'yxatni faqat u o'zgartira oladi).
  final bool canSaveToCatalog;

  @override
  State<ServiceFormSheet> createState() => _ServiceFormSheetState();
}

class _ServiceFormSheetState extends State<ServiceFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _nameCtrl = TextEditingController(text: widget.initial?.name);
  late final _priceCtrl = _amountCtrl(widget.initial?.price);
  late final _priceSmallCtrl = _amountCtrl(widget.initial?.priceSmall);
  late final _priceLargeCtrl = _amountCtrl(widget.initial?.priceLarge);
  late CalculationMethod _method =
      widget.initial?.method ?? CalculationMethod.dona;
  bool _saveToCatalog = false;
  bool _saving = false;

  static TextEditingController _amountCtrl(double? value) =>
      TextEditingController(
          text: value != null && value > 0 ? formatAmount(value) : '');

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _priceSmallCtrl.dispose();
    _priceLargeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final draft = ServiceDraft(
      name: _nameCtrl.text.trim(),
      method: _method,
      // Usulga tegishli bo'lmagan narx saqlanmaydi.
      price: _method.hasTwoSizes ? 0 : parseAmount(_priceCtrl.text),
      priceSmall: _method.hasTwoSizes ? parseAmount(_priceSmallCtrl.text) : 0,
      priceLarge: _method.hasTwoSizes ? parseAmount(_priceLargeCtrl.text) : 0,
      saveToCatalog: widget.canSaveToCatalog && _saveToCatalog,
    );
    try {
      final result = await widget.onSubmit(draft);
      if (mounted) Navigator.of(context).pop(result);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Saqlab bo\'lmadi. Qayta urinib ko\'ring.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameCtrl,
              autofocus: widget.initial == null,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Nomi',
                hintText: 'masalan: Gilam',
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Nomini kiriting' : null,
            ),
            const SizedBox(height: 16),
            Text('Hisoblash usuli', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: CalculationMethod.values.map((m) {
                final selected = _method == m;
                return ChoiceChip(
                  selected: selected,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _method = m),
                  avatar: Icon(
                    m.icon,
                    size: 17,
                    color: selected ? Colors.white : AppColors.primary,
                  ),
                  label: Text(m.label),
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : context.colorTextPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            if (_method.hasTwoSizes)
              Row(
                children: [
                  Expanded(
                    child: _PriceField(
                      controller: _priceSmallCtrl,
                      label: 'Kichik narxi',
                      suffix: 'so\'m',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PriceField(
                      controller: _priceLargeCtrl,
                      label: 'Katta narxi',
                      suffix: 'so\'m',
                      onSubmitted: _submit,
                    ),
                  ),
                ],
              )
            else
              _PriceField(
                controller: _priceCtrl,
                label: 'Narxi',
                suffix: _method.unitSymbol.isEmpty
                    ? 'so\'m'
                    : 'so\'m/${_method.unitSymbol}',
                onSubmitted: _submit,
              ),
            if (widget.canSaveToCatalog) ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                value: _saveToCatalog,
                onChanged: (v) => setState(() => _saveToCatalog = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Xizmatlar ro\'yxatiga ham saqlansin'),
              ),
            ],
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Text(widget.submitLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceField extends StatelessWidget {
  const _PriceField({
    required this.controller,
    required this.label,
    required this.suffix,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String suffix;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction:
          onSubmitted == null ? TextInputAction.next : TextInputAction.done,
      inputFormatters: const [ThousandsInputFormatter()],
      decoration: InputDecoration(labelText: label, suffixText: suffix),
      validator: (v) => parseAmount(v) <= 0 ? 'Narx kiriting' : null,
      onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
    );
  }
}
