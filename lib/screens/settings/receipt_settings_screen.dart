import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/order.dart';
import '../../models/receipt_settings.dart';
import '../../services/printer_service.dart';
import '../../services/workspace.dart';
import '../../theme/app_colors.dart';
import '../../utils/receipt.dart';

/// Chek ko'rinishini sozlash - o'zgartirish darhol yuqoridagi namunada
/// ko'rinadi, ya'ni chop etishdan oldin natijani ko'rish mumkin.
///
/// Sozlama joriy filial uchun saqlanadi va shu filialning barcha
/// telefonlarida bir xil ishlaydi. Faqat boshqaruvchi uchun ochiq.
class ReceiptSettingsScreen extends StatefulWidget {
  const ReceiptSettingsScreen({super.key});

  @override
  State<ReceiptSettingsScreen> createState() => _ReceiptSettingsScreenState();
}

class _ReceiptSettingsScreenState extends State<ReceiptSettingsScreen> {
  final _service = PrinterService.instance;

  ReceiptSettings _settings = const ReceiptSettings();
  PaperWidth _paper = PaperWidth.mm58;
  bool _loading = true;
  bool _printing = false;

  final _titleCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _footerCtrl = TextEditingController();
  final _totalCtrl = TextEditingController();
  final _debtCtrl = TextEditingController();
  final _remainingCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _paidCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    // Chiqib ketishdan oldin yozilgan oxirgi o'zgarish yo'qolmasin.
    if (_saveTimer != null) _flush();
    _titleCtrl.dispose();
    _noteCtrl.dispose();
    _footerCtrl.dispose();
    _totalCtrl.dispose();
    _debtCtrl.dispose();
    _remainingCtrl.dispose();
    _discountCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = await _service.receiptSettings();
    final paper = await _service.paperWidth();
    if (!mounted) return;
    _fillControllers(settings);
    setState(() {
      _settings = settings;
      _paper = paper;
      _loading = false;
    });
  }

  void _fillControllers(ReceiptSettings s) {
    _titleCtrl.text = s.titleText;
    _noteCtrl.text = s.headerNote;
    _footerCtrl.text = s.footerText;
    _totalCtrl.text = s.totalLabel;
    _debtCtrl.text = s.debtLabel;
    _remainingCtrl.text = s.remainingLabel;
    _discountCtrl.text = s.discountLabel;
    _paidCtrl.text = s.paidLabel;
  }

  void _update(ReceiptSettings next) {
    setState(() => _settings = next);
    // Alohida "saqlash" tugmasi yo'q - lekin har bir harf uchun bazaga
    // yozilmaydi: yozish to'xtagach bir marta saqlanadi.
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _flush);
  }

  Timer? _saveTimer;

  void _flush() {
    _saveTimer?.cancel();
    _saveTimer = null;
    _service.saveReceiptSettings(_settings);
  }

  Future<void> _setPaper(PaperWidth width) async {
    await _service.setPaperWidth(width);
    if (!mounted) return;
    setState(() => _paper = width);
  }

  Future<void> _resetDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Standart ko\'rinish'),
        content: const Text(
          'Chek ko\'rinishi boshlang\'ich holatga qaytariladi. '
          'Davom etaymi?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Yo\'q'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ha'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    const defaults = ReceiptSettings();
    _fillControllers(defaults);
    _update(defaults);
  }

  Future<void> _printSample() async {
    setState(() => _printing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final outcome =
          await _service.printReceiptData(_sampleReceipt(_settings));
      messenger.showSnackBar(
        SnackBar(
          content: Text(outcome.message),
          backgroundColor:
              outcome == PrintOutcome.ok ? AppColors.success : AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chek ko\'rinishi')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Chek · ${Workspace.instance.branchName}'),
        actions: [
          IconButton(
            tooltip: 'Standart ko\'rinish',
            icon: const Icon(Icons.restart_alt_rounded),
            onPressed: _resetDefaults,
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          ..._buildPreview(context),
          const SizedBox(height: 24),
          ..._buildHeaderSection(context),
          const SizedBox(height: 20),
          ..._buildItemsSection(context),
          const SizedBox(height: 20),
          ..._buildMoneySection(context),
          const SizedBox(height: 20),
          ..._buildFooterSection(context),
          const SizedBox(height: 20),
          ..._buildPaperSection(context),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- namuna

  List<Widget> _buildPreview(BuildContext context) {
    final theme = Theme.of(context);
    return [
      Text('Namuna',
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      ReceiptPreview(receipt: _sampleReceipt(_settings), width: _paper.chars),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _printing ? null : _printSample,
          icon: _printing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.print_rounded, size: 18),
          label: Text(_printing ? 'Chiqarilmoqda...' : 'Namunani chiqarish'),
        ),
      ),
    ];
  }

  // ----------------------------------------------------------- sarlavha

  List<Widget> _buildHeaderSection(BuildContext context) {
    final theme = Theme.of(context);
    return [
      const _Title('Sarlavha'),
      ...ReceiptHeader.values.map(
        (header) => RadioListTile<ReceiptHeader>(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: header,
          groupValue: _settings.header,
          onChanged: (value) =>
              _update(_settings.copyWith(header: value ?? header)),
          title: Text(header.label),
          subtitle: Text(header.hint, style: theme.textTheme.bodySmall),
        ),
      ),
      if (_settings.header == ReceiptHeader.text) ...[
        const SizedBox(height: 6),
        TextField(
          controller: _titleCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nomi',
            prefixIcon: Icon(Icons.title_rounded),
          ),
          onChanged: (value) => _update(_settings.copyWith(titleText: value)),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _noteCtrl,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Qo\'shimcha qatorlar',
            hintText: 'Manzil\nTelefon raqami',
            prefixIcon: Icon(Icons.notes_rounded),
            alignLabelWithHint: true,
          ),
          onChanged: (value) => _update(_settings.copyWith(headerNote: value)),
        ),
      ],
      const SizedBox(height: 10),
      _AlignPicker(
        label: 'Sarlavha joylashuvi',
        value: _settings.headerAlign,
        onChanged: (v) => _update(_settings.copyWith(headerAlign: v)),
      ),
      const SizedBox(height: 10),
      _Toggle(
        title: 'Buyurtma raqami',
        subtitle: 'Masalan "#395"',
        value: _settings.showOrderNumber,
        onChanged: (v) => _update(_settings.copyWith(showOrderNumber: v)),
      ),
      _Toggle(
        title: 'Topshirilgan sana',
        value: _settings.showOrderDate,
        onChanged: (v) => _update(_settings.copyWith(showOrderDate: v)),
      ),
      _Toggle(
        title: 'Mijoz ismi',
        value: _settings.showCustomerName,
        onChanged: (v) => _update(_settings.copyWith(showCustomerName: v)),
      ),
      _Toggle(
        title: 'Mijoz telefoni',
        value: _settings.showCustomerPhone,
        onChanged: (v) => _update(_settings.copyWith(showCustomerPhone: v)),
      ),
    ];
  }

  // ---------------------------------------------------------- xizmatlar

  List<Widget> _buildItemsSection(BuildContext context) {
    return [
      const _Title('Xizmatlar'),
      _Toggle(
        title: 'Tartib raqami',
        subtitle: 'Masalan "1. Gilam"',
        value: _settings.numberItems,
        onChanged: (v) => _update(_settings.copyWith(numberItems: v)),
      ),
      _Toggle(
        title: 'O\'lchamlari',
        subtitle: 'Masalan "3.45x4.80"',
        value: _settings.showItemSizes,
        onChanged: (v) => _update(_settings.copyWith(showItemSizes: v)),
      ),
      _Toggle(
        title: 'Narxlari',
        value: _settings.showItemPrices,
        onChanged: (v) => _update(_settings.copyWith(showItemPrices: v)),
      ),
      _Toggle(
        title: 'Orasida bo\'sh qator',
        subtitle: 'Xizmatlar bir-biriga yopishib qolmaydi',
        value: _settings.spaceBetweenItems,
        onChanged: (v) => _update(_settings.copyWith(spaceBetweenItems: v)),
      ),
    ];
  }

  // ------------------------------------------------------------- summa

  List<Widget> _buildMoneySection(BuildContext context) {
    final theme = Theme.of(context);
    return [
      const _Title('Summalar'),
      _LabelRow(
        title: 'Jami',
        controller: _totalCtrl,
        enabled: _settings.showTotal,
        onToggle: (v) => _update(_settings.copyWith(showTotal: v)),
        onChanged: (v) => _update(_settings.copyWith(totalLabel: v)),
      ),
      _LabelRow(
        title: 'Qarzdorlik / qoldiq',
        subtitle: 'To\'lanmagan summa',
        controller: _debtCtrl,
        enabled: _settings.showDebt,
        onToggle: (v) => _update(_settings.copyWith(showDebt: v)),
        onChanged: (v) => _update(_settings.copyWith(debtLabel: v)),
      ),
      if (_settings.showDebt)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            controller: _remainingCtrl,
            onChanged: (v) => _update(_settings.copyWith(remainingLabel: v)),
            style: theme.textTheme.bodyMedium,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Topshirilmagan buyurtmada nomi',
              helperText: 'Hali topshirilmagan summa qarz emas',
            ),
          ),
        ),
      _LabelRow(
        title: 'Chegirma',
        controller: _discountCtrl,
        enabled: _settings.showDiscount,
        onToggle: (v) => _update(_settings.copyWith(showDiscount: v)),
        onChanged: (v) => _update(_settings.copyWith(discountLabel: v)),
      ),
      _LabelRow(
        title: 'To\'langan',
        subtitle: 'Mijozdan haqiqatda olingan pul',
        controller: _paidCtrl,
        enabled: _settings.showPaid,
        onToggle: (v) => _update(_settings.copyWith(showPaid: v)),
        onChanged: (v) => _update(_settings.copyWith(paidLabel: v)),
      ),
      if (_settings.showPaid) ...[
        const SizedBox(height: 6),
        Text('"To\'langan" qatorining kattaligi',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 6),
        SegmentedButton<ReceiptTextScale>(
          segments: [
            for (final scale in ReceiptTextScale.values)
              ButtonSegment(value: scale, label: Text(scale.label)),
          ],
          selected: {_settings.paidScale},
          showSelectedIcon: false,
          onSelectionChanged: (s) =>
              _update(_settings.copyWith(paidScale: s.first)),
        ),
      ],
      const SizedBox(height: 4),
      _Toggle(
        title: 'Summadan keyin "so\'m"',
        value: _settings.showCurrency,
        onChanged: (v) => _update(_settings.copyWith(showCurrency: v)),
      ),
    ];
  }

  // -------------------------------------------------------- pastki matn

  List<Widget> _buildFooterSection(BuildContext context) {
    return [
      const _Title('Pastki matn'),
      TextField(
        controller: _footerCtrl,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Matn',
          prefixIcon: Icon(Icons.short_text_rounded),
        ),
        onChanged: (value) => _update(_settings.copyWith(footerText: value)),
      ),
      const SizedBox(height: 12),
      _AlignPicker(
        label: 'Joylashuvi',
        value: _settings.footerAlign,
        onChanged: (v) => _update(_settings.copyWith(footerAlign: v)),
      ),
    ];
  }

  // ------------------------------------------------------------- qog'oz

  List<Widget> _buildPaperSection(BuildContext context) {
    return [
      const _Title('Qog\'oz'),
      SegmentedButton<PaperWidth>(
        segments: [
          for (final width in PaperWidth.values)
            ButtonSegment(value: width, label: Text(width.label)),
        ],
        selected: {_paper},
        showSelectedIcon: false,
        onSelectionChanged: (s) => _setPaper(s.first),
      ),
      const SizedBox(height: 14),
      _SliderRow(
        label: 'Oxiridagi bo\'sh joy',
        value: '${_settings.feedLines} qator',
        hint: 'Qog\'ozni qulay yirtib olish uchun.',
        sliderValue: _settings.feedLines.toDouble(),
        min: 0,
        max: 8,
        divisions: 8,
        onChanged: (value) =>
            _update(_settings.copyWith(feedLines: value.round())),
      ),
    ];
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(title),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// Summa qatori: chiqsinmi degan tugma + qanday nomlanishi.
class _LabelRow extends StatelessWidget {
  const _LabelRow({
    required this.title,
    required this.controller,
    required this.enabled,
    required this.onToggle,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Toggle(
          title: title,
          subtitle: subtitle,
          value: enabled,
          onChanged: onToggle,
        ),
        if (enabled)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: Theme.of(context).textTheme.bodyMedium,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Chekdagi nomi',
              ),
            ),
          ),
      ],
    );
  }
}

class _AlignPicker extends StatelessWidget {
  const _AlignPicker({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final ReceiptAlign value;
  final ValueChanged<ReceiptAlign> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        SegmentedButton<ReceiptAlign>(
          segments: [
            for (final align in ReceiptAlign.values)
              ButtonSegment(value: align, label: Text(align.label)),
          ],
          selected: {value},
          showSelectedIcon: false,
          onSelectionChanged: (s) => onChanged(s.first),
        ),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.hint,
    required this.sliderValue,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String value;
  final String hint;
  final double sliderValue;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: theme.textTheme.bodyMedium),
            Text(value,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ],
        ),
        Text(hint, style: theme.textTheme.bodySmall),
        Slider(
          value: sliderValue.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// Chekning ekrandagi ko'rinishi - qog'ozdagidek bir xil kenglikdagi
/// harflar bilan. Kattalashtirilgan qatorlar ham xuddi printerdagidek
/// ikki barobar kattaroq chiziladi.
class ReceiptPreview extends StatelessWidget {
  const ReceiptPreview({super.key, required this.receipt, required this.width});

  final Receipt receipt;
  final int width;

  static const _fontSize = 11.0;
  static const _lineHeight = 1.35;

  @override
  Widget build(BuildContext context) {
    final lines = receiptLines(receipt, width: width);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colorBorder),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in lines) _buildLine(line),
            SizedBox(
                height: _fontSize * _lineHeight * receipt.settings.feedLines),
          ],
        ),
      ),
    );
  }

  Widget _buildLine(ReceiptPrintLine line) {
    final text = Text(
      line.text.isEmpty ? ' ' : line.text,
      maxLines: 1,
      softWrap: false,
      style: TextStyle(
        fontFamily: 'monospace',
        fontSize: _fontSize,
        height: _lineHeight,
        color: Colors.black,
        fontWeight: line.bold ? FontWeight.w700 : FontWeight.w400,
      ),
    );
    if (line.scale == ReceiptTextScale.normal) return text;

    // Kattalashtirilgan qator o'zidan ikki barobar ko'p joy egallaydi,
    // lekin kenglikni oshirmaydi - qog'ozda ham shunday.
    return SizedBox(
      height: _fontSize * _lineHeight * line.scale.heightScale,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Transform.scale(
          scaleX: line.scale.widthScale.toDouble(),
          scaleY: line.scale.heightScale.toDouble(),
          alignment: Alignment.centerLeft,
          child: text,
        ),
      ),
    );
  }
}

/// Sozlamalarni ko'rsatish uchun namuna buyurtma.
Receipt _sampleReceipt(ReceiptSettings settings) {
  final now = DateTime.now();
  final order = Order.fromMap('395', {
    'customerName': 'Movlon aka',
    'customerPhone': '998911234567',
    'status': 'yetgazildi',
    'createdAt': now.millisecondsSinceEpoch,
    'deliveredAt': now.millisecondsSinceEpoch,
    'totalPrice': 265600,
    'discountAmount': 10000,
    'payments': {
      'a': {
        'amount': 215600,
        'method': 'Naqd pul',
        'at': now.millisecondsSinceEpoch,
        'kind': 'delivery',
      },
    },
    'debtAmount': 40000,
    'items': {
      '1': {
        'productName': 'Gilam',
        'hajm': '2×3 m (6 m²)',
        'price': 60000,
      },
      '2': {
        'productName': 'Gilam 10.000',
        'hajm': '3.45×4.80 m (16.56 m²)',
        'price': 165600,
      },
      '3': {
        'productName': 'Yakandoz',
        'hajm': 'Kichik',
        'price': 40000,
      },
    },
  });
  return Receipt.fromOrder(order, settings);
}
