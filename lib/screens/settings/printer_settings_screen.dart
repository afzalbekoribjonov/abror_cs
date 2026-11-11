import 'package:flutter/material.dart';

import '../../services/printer_service.dart';
import '../../theme/app_colors.dart';

/// Chek printerini tanlash va tekshirish.
///
/// Printer telefon sozlamalarida oldindan ulangan (juftlashtirilgan)
/// bo'lishi kerak - bu yerda faqat qaysi biri ishlatilishi tanlanadi.
class PrinterSettingsScreen extends StatefulWidget {
  const PrinterSettingsScreen({super.key});

  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  final _service = PrinterService.instance;

  SavedPrinter? _selected;
  PaperWidth _paper = PaperWidth.mm58;
  List<SavedPrinter>? _devices;
  bool _loading = true;
  bool _testing = false;
  String? _notice;

  /// Printer tanlanganmi - ekran yopilganda chaqiruvchiga qaytariladi.
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final saved = await _service.savedPrinter();
    final paper = await _service.paperWidth();
    if (!mounted) return;
    setState(() {
      _selected = saved;
      _paper = paper;
      _loading = false;
    });
  }

  Future<void> _loadDevices() async {
    setState(() {
      _loading = true;
      _notice = null;
    });

    if (!await _service.ensurePermission()) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _notice = 'Bluetooth uchun ruxsat berilmadi. Telefon sozlamalaridan '
            '"Yaqin atrofdagi qurilmalar" ruxsatini yoqing.';
      });
      return;
    }
    if (!await _service.bluetoothEnabled()) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _notice = 'Bluetooth o\'chirilgan. Uni yoqib, qaytadan urining.';
      });
      return;
    }

    final devices = await _service.pairedPrinters();
    if (!mounted) return;
    setState(() {
      _devices = devices;
      _loading = false;
      _notice = devices.isEmpty
          ? 'Ulangan qurilma topilmadi. Printerni yoqib, telefon Bluetooth '
              'sozlamalaridan ulang (PIN: 0000), so\'ng qaytadan urining.'
          : null;
    });
  }

  Future<void> _select(SavedPrinter printer) async {
    await _service.savePrinter(printer);
    if (!mounted) return;
    setState(() {
      _selected = printer;
      _devices = null;
      _changed = true;
    });
  }

  Future<void> _forget() async {
    await _service.forgetPrinter();
    if (!mounted) return;
    setState(() => _selected = null);
  }

  Future<void> _setPaper(PaperWidth width) async {
    await _service.setPaperWidth(width);
    if (!mounted) return;
    setState(() => _paper = width);
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final outcome = await _service.printTest();
      messenger.showSnackBar(
        SnackBar(
          content: Text(outcome.message),
          backgroundColor:
              outcome == PrintOutcome.ok ? AppColors.success : AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Chek printeri')),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, 24 + MediaQuery.of(context).padding.bottom),
          children: [
            // Web versiyada printer tanlanmaydi - chek brauzerning chop
            // etish oynasi orqali chiqadi.
            if (PrinterService.usesBrowser)
              const _BrowserPrintCard()
            else ...[
              _SelectedCard(
                printer: _selected,
                onForget: _selected == null ? null : _forget,
              ),
              const SizedBox(height: 14),
              ..._bluetoothSection(theme),
            ],
            const SizedBox(height: 22),
            Text('Qog\'oz eni',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            SegmentedButton<PaperWidth>(
              segments: [
                for (final width in PaperWidth.values)
                  ButtonSegment(value: width, label: Text(width.label)),
              ],
              selected: {_paper},
              onSelectionChanged: (s) => _setPaper(s.first),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: (_selected == null && !PrinterService.usesBrowser) ||
                        _testing
                    ? null
                    : _test,
                icon: _testing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.receipt_long_rounded, size: 18),
                label: Text(_testing ? 'Yuborilmoqda...' : 'Sinov cheki'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Bluetooth printerni tanlash - faqat telefonda.
  List<Widget> _bluetoothSection(ThemeData theme) {
    return [
      if (_notice != null) ...[
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: AppColors.warning.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(_notice!, style: theme.textTheme.bodySmall),
        ),
        const SizedBox(height: 14),
      ],
      if (_loading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator()),
        )
      else ...[
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _loadDevices,
            icon: const Icon(Icons.bluetooth_searching_rounded, size: 18),
            label: Text(_selected == null
                ? 'Printerni tanlash'
                : 'Boshqa printer tanlash'),
          ),
        ),
        if (_devices != null && _devices!.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Ulangan qurilmalar',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ..._devices!.map(
            (device) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading:
                    const Icon(Icons.print_rounded, color: AppColors.primary),
                title: Text(device.name),
                subtitle: Text(device.mac, style: theme.textTheme.bodySmall),
                trailing: _selected?.mac == device.mac
                    ? const Icon(Icons.check_circle_rounded,
                        color: AppColors.success)
                    : const Icon(Icons.chevron_right_rounded),
                onTap: () => _select(device),
              ),
            ),
          ),
        ],
      ],
    ];
  }
}

/// Web versiyada printer o'rniga ko'rsatiladigan izoh.
class _BrowserPrintCard extends StatelessWidget {
  const _BrowserPrintCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.print_rounded, color: AppColors.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Brauzer orqali chop etiladi',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    'Chek chiqarilganda brauzerning chop etish oynasi '
                    'ochiladi - undan qurilmaga ulangan istalgan printerni '
                    'tanlaysiz. Chek printerida (termoprinter) qog\'oz '
                    'o\'lchamini pastda tanlangan en bilan bir xil qilib '
                    'qo\'ying va "Hoshiyalar: yo\'q" ni tanlang.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedCard extends StatelessWidget {
  const _SelectedCard({required this.printer, required this.onForget});

  final SavedPrinter? printer;
  final VoidCallback? onForget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chosen = printer;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colorBorder),
      ),
      child: Row(
        children: [
          Icon(
            chosen == null ? Icons.print_disabled_rounded : Icons.print_rounded,
            color:
                chosen == null ? context.colorTextSecondary : AppColors.primary,
            size: 26,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chosen?.name ?? 'Printer tanlanmagan',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  chosen?.mac ?? 'Chek chiqarish uchun printerni tanlang',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (onForget != null)
            IconButton(
              tooltip: 'Bekor qilish',
              icon: const Icon(Icons.close_rounded, size: 19),
              onPressed: onForget,
            ),
        ],
      ),
    );
  }
}
