import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/calculation_method.dart';
import '../../models/payroll.dart';
import '../../models/product.dart';
import '../../services/payroll_service.dart';
import '../../services/staff_report_sources.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../widgets/stream_error_view.dart';
import '../../widgets/ui_kit.dart';
import '../dashboard/dashboard_widgets.dart' show DashEmpty;

/// "Maosh" - ishbay narxlarini belgilash.
///
///  * Yuvuvchi va qadoqlovchi uchun har bir xizmatning eng kichik hajmiga
///    (1 m², 1 m, 1 kg, 1 dona; Kichik/Katta usulida har bir o'lcham uchun)
///    alohida summa;
///  * dastavchi uchun - topshirilgan har bir xizmat narxidan foiz.
///
/// Saqlangan narxlar **bugundan boshlab** amal qiladi - o'tgan kunlarda
/// bajarilgan ish eski narx bilan hisoblanib qoladi.
class PayrollScreen extends StatefulWidget {
  const PayrollScreen({
    super.key,
    this.sources = const StaffReportSources(),
    this.service,
  });

  /// Ma'lumot manbai (standart - Firebase).
  final StaffReportSources sources;

  /// Saqlash xizmati (sinovlarda almashtiriladi).
  final PayrollService? service;

  @override
  State<PayrollScreen> createState() => _PayrollScreenState();
}

/// Bitta xizmatning kiritish maydonlari.
class _RateFields {
  _RateFields(ProductRates r)
      : wash = TextEditingController(text: _init(r.wash)),
        washSmall = TextEditingController(text: _init(r.washSmall)),
        washLarge = TextEditingController(text: _init(r.washLarge)),
        pack = TextEditingController(text: _init(r.pack)),
        packSmall = TextEditingController(text: _init(r.packSmall)),
        packLarge = TextEditingController(text: _init(r.packLarge));

  static String _init(double v) => v > 0 ? formatAmount(v) : '';

  final TextEditingController wash;
  final TextEditingController washSmall;
  final TextEditingController washLarge;
  final TextEditingController pack;
  final TextEditingController packSmall;
  final TextEditingController packLarge;

  List<TextEditingController> get all =>
      [wash, washSmall, washLarge, pack, packSmall, packLarge];

  /// Bazadan kelgan qiymatlarni mavjud maydonlarga yozadi (maydonlar
  /// qayta yaratilmaydi - ular ekrandagi TextField'larga ulangan).
  void set(ProductRates r) {
    wash.text = _init(r.wash);
    washSmall.text = _init(r.washSmall);
    washLarge.text = _init(r.washLarge);
    pack.text = _init(r.pack);
    packSmall.text = _init(r.packSmall);
    packLarge.text = _init(r.packLarge);
  }

  ProductRates read() => ProductRates(
        wash: parseAmount(wash.text),
        washSmall: parseAmount(washSmall.text),
        washLarge: parseAmount(washLarge.text),
        pack: parseAmount(pack.text),
        packSmall: parseAmount(packSmall.text),
        packLarge: parseAmount(packLarge.text),
      );

  void dispose() {
    for (final c in all) {
      c.dispose();
    }
  }
}

class _PayrollScreenState extends State<PayrollScreen> {
  // Kechiktirilgan: faqat saqlashda kerak bo'ladi.
  late final PayrollService _service = widget.service ?? PayrollService();
  StreamSubscription<Payroll>? _paySub;
  StreamSubscription<List<Product>>? _productSub;

  Payroll? _payroll;
  List<Product>? _products;
  Object? _error;
  final _fields = <String, _RateFields>{};
  final _percentCtrl = TextEditingController();
  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    _paySub?.cancel();
    _productSub?.cancel();
    _paySub = widget.sources.payroll().listen((p) {
      if (!mounted) return;
      setState(() {
        _payroll = p;
        _error = null;
        // Foydalanuvchi tahrirlayotgan bo'lsa, maydonlar ustidan
        // yozilmaydi - aks holda kiritilgan raqam yo'qolib qolardi.
        if (!_dirty) _fill();
      });
    }, onError: _onError);
    _productSub = widget.sources.products().listen((list) {
      if (!mounted) return;
      setState(() {
        // Qo'lda kiritilgan (bir martalik) xizmatlar ro'yxatda bo'lmaydi.
        _products = list.where((p) => !p.isCustom).toList();
        _error = null;
        if (!_dirty) _fill();
      });
    }, onError: _onError);
  }

  void _onError(Object e) {
    debugPrint('Maosh sahifasi oqimi: $e');
    if (mounted) setState(() => _error = e);
  }

  @override
  void dispose() {
    _paySub?.cancel();
    _productSub?.cancel();
    for (final f in _fields.values) {
      f.dispose();
    }
    _percentCtrl.dispose();
    super.dispose();
  }

  void _fill() {
    final payroll = _payroll;
    final products = _products;
    if (payroll == null || products == null) return;
    final current = payroll.current;
    final ids = {for (final p in products) p.id};
    // O'chirilgan xizmatlarning maydonlari kadr chizilgandan KEYIN yo'q
    // qilinadi - hozir ular hali ekrandagi TextField'larga ulangan.
    final removed = _fields.keys.where((id) => !ids.contains(id)).toList();
    final stale = [for (final id in removed) _fields.remove(id)!];
    if (stale.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final f in stale) {
          f.dispose();
        }
      });
    }
    for (final p in products) {
      final rates = current?.ratesFor(p.id) ?? ProductRates.zero;
      final existing = _fields[p.id];
      if (existing == null) {
        _fields[p.id] = _RateFields(rates);
      } else {
        existing.set(rates);
      }
    }
    final percent = current?.deliveryPercent ?? 0;
    _percentCtrl.text = percent > 0 ? _formatPercent(percent) : '';
  }

  static String _formatPercent(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  double? get _percent {
    final text = _percentCtrl.text.replaceAll(',', '.').trim();
    if (text.isEmpty) return 0;
    return double.tryParse(text);
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _save() async {
    final payroll = _payroll;
    if (payroll == null || _saving) return;
    final percent = _percent;
    final messenger = ScaffoldMessenger.of(context);
    if (percent == null || percent < 0 || percent > 100) {
      messenger.showSnackBar(const SnackBar(
        content: Text('Dastavchi ulushi 0 dan 100 % gacha bo\'lishi kerak'),
      ));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await _service.save(
        current: payroll,
        deliveryPercent: percent,
        rates: {for (final e in _fields.entries) e.key: e.value.read()},
      );
      if (!mounted) return;
      setState(() => _dirty = false);
      messenger.showSnackBar(SnackBar(
        content: Text(payroll.isConfigured
            ? 'Saqlandi - yangi narxlar bugundan boshlab amal qiladi'
            : 'Saqlandi - ishbay barcha ishlar uchun hisoblanadi'),
      ));
    } catch (e) {
      debugPrint('Maoshni saqlab bo\'lmadi: $e');
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Saqlab bo\'lmadi. Qayta urining.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('O\'zgarishlar saqlanmagan'),
        content: const Text('Kiritilgan narxlar yo\'qoladi. Chiqasizmi?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Qolish'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Chiqish'),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final loading = _payroll == null || _products == null;
    final Widget body;
    if (_error != null && loading) {
      body = StreamErrorView(
        error: _error!,
        onRetry: () {
          widget.sources.retry();
          setState(() => _error = null);
          _listen();
        },
      );
    } else if (loading) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = _buildBody(context);
    }
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          setState(() => _dirty = false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Maosh')),
        body: body,
        bottomNavigationBar: loading
            ? null
            : SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: ElevatedButton.icon(
                    onPressed: _dirty && !_saving ? _save : null,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.2, color: Colors.white),
                          )
                        : Icon(_dirty
                            ? Icons.save_rounded
                            : Icons.check_circle_rounded),
                    label: Text(_saving
                        ? 'Saqlanmoqda...'
                        : (_dirty ? 'Saqlash' : 'Saqlangan')),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final products = _products!;
    final current = _payroll!.current;
    final savedAt = current?.savedAt;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        AppCard(
          padding: const EdgeInsets.all(14),
          color: AppColors.primary.withValues(alpha: 0.05),
          borderColor: AppColors.primary.withValues(alpha: 0.25),
          radius: 16,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconBubble(
                icon: Icons.lightbulb_outline_rounded,
                color: AppColors.primary,
                size: 34,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ishbay qanday hisoblanadi',
                        style: theme.textTheme.titleSmall),
                    const SizedBox(height: 3),
                    Text(
                      'Yuvuvchi va qadoqlovchiga har bir xizmatning eng kichik '
                      'hajmi (1 m², 1 m, 1 kg yoki 1 dona) uchun pul yoziladi. '
                      'Ish "Yuvildi" yoki "Qadoqlandi" tugmasini bosgan '
                      'xodimga yoziladi. Dastavchiga mijozga topshirgan har '
                      'bir xizmat narxidan ulush yoziladi. Yangi narxlar '
                      'bugundan boshlab amal qiladi - o\'tgan kunlar hisobi '
                      'o\'zgarmaydi.',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (savedAt != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Oxirgi o\'zgarish: '
                        '${dayLabel(DateTime.fromMillisecondsSinceEpoch(savedAt))}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const SectionTitle(
          title: 'Dastavchi ulushi',
          subtitle: 'Topshirilgan har bir xizmat narxidan',
        ),
        AppCard(
          padding: const EdgeInsets.all(14),
          radius: 16,
          child: Row(
            children: [
              const IconBubble(
                icon: Icons.local_shipping_rounded,
                color: AppColors.statusDelivered,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Masalan 5 % bo\'lsa, 200 000 so\'mlik gilamni topshirgan '
                  'dastavchiga 10 000 so\'m yoziladi.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 92,
                child: TextField(
                  key: const ValueKey('payroll-percent'),
                  controller: _percentCtrl,
                  enabled: !_saving,
                  textAlign: TextAlign.center,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    LengthLimitingTextInputFormatter(5),
                  ],
                  onChanged: (_) => _markDirty(),
                  style: theme.textTheme.titleMedium,
                  decoration: const InputDecoration(
                    hintText: '0',
                    suffixText: '%',
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        SectionTitle(
          title: 'Yuvish va qadoqlash narxlari',
          subtitle: '${products.length} ta xizmat · so\'mda',
        ),
        if (products.isEmpty)
          const DashEmpty(
            icon: Icons.inventory_2_outlined,
            text: 'Avval "Xizmatlar" bo\'limida xizmat qo\'shing',
          )
        else ...[
          ResponsiveCards(
            minCardWidth: 380,
            maxColumns: 2,
            children: [
              for (final p in products)
                _ProductRateCard(
                  product: p,
                  fields: _fields[p.id]!,
                  enabled: !_saving,
                  onChanged: _markDirty,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 16, color: context.colorTextSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Buyurtmaga qo\'lda kiritilgan (ro\'yxatda yo\'q) xizmatlar '
                  'uchun ishbay yozilmaydi.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ProductRateCard extends StatelessWidget {
  const _ProductRateCard({
    required this.product,
    required this.fields,
    required this.enabled,
    required this.onChanged,
  });

  final Product product;
  final _RateFields fields;
  final bool enabled;
  final VoidCallback onChanged;

  String get _unitHint => switch (product.method) {
        CalculationMethod.m2 => '1 m² uchun',
        CalculationMethod.metr => '1 metr uchun',
        CalculationMethod.kg => '1 kg uchun',
        CalculationMethod.dona => '1 dona uchun',
        CalculationMethod.kichikKatta => 'har bir dona uchun',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final twoSizes = product.method.hasTwoSizes;

    Widget field(TextEditingController c, String label,
            {IconData? icon, Color? color}) =>
        _MoneyField(
          ctrl: c,
          label: label,
          icon: icon,
          color: color,
          enabled: enabled,
          onChanged: onChanged,
        );

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBubble(
                icon: product.method.icon,
                color: AppColors.primary,
                size: 34,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      '${product.method.label} · $_unitHint',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (twoSizes) ...[
            const _RoleLabel(
                icon: Icons.local_laundry_service_rounded,
                label: 'Yuvuvchi',
                color: AppColors.statusWashing),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: field(fields.washSmall, 'Kichik')),
                const SizedBox(width: 10),
                Expanded(child: field(fields.washLarge, 'Katta')),
              ],
            ),
            const SizedBox(height: 12),
            const _RoleLabel(
                icon: Icons.inventory_2_rounded,
                label: 'Qadoqlovchi',
                color: AppColors.statusReadyDelivery),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: field(fields.packSmall, 'Kichik')),
                const SizedBox(width: 10),
                Expanded(child: field(fields.packLarge, 'Katta')),
              ],
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: field(fields.wash, 'Yuvuvchi',
                      icon: Icons.local_laundry_service_rounded,
                      color: AppColors.statusWashing),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: field(fields.pack, 'Qadoqlovchi',
                      icon: Icons.inventory_2_rounded,
                      color: AppColors.statusReadyDelivery),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _RoleLabel extends StatelessWidget {
  const _RoleLabel({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(color: color, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _MoneyField extends StatelessWidget {
  const _MoneyField({
    required this.ctrl,
    required this.label,
    required this.enabled,
    required this.onChanged,
    this.icon,
    this.color,
  });

  final TextEditingController ctrl;
  final String label;
  final IconData? icon;
  final Color? color;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelColor = color ?? context.colorTextSecondary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(children: [
            if (icon != null)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Icon(icon, size: 15, color: labelColor),
                ),
              ),
            TextSpan(text: label),
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(
            color: labelColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          enabled: enabled,
          keyboardType: TextInputType.number,
          inputFormatters: const [
            ThousandsInputFormatter(allowDecimal: false),
          ],
          onChanged: (_) => onChanged(),
          style: theme.textTheme.titleSmall,
          decoration: const InputDecoration(
            hintText: '0',
            suffixText: "so'm",
            isDense: true,
          ),
        ),
      ],
    );
  }
}
