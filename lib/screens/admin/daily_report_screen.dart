import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import '../../models/employee.dart';
import '../../models/expense.dart';
import '../../models/order.dart';
import '../../models/receipt_settings.dart';
import '../../services/employee_service.dart';
import '../../services/expense_service.dart';
import '../../services/order_service.dart';
import '../../services/printer_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/daily_report.dart';
import '../../utils/daily_report_receipt.dart';
import '../../utils/date_utils.dart';
import '../../utils/receipt.dart';

/// Kunlik yakuniy hisobot: ekranda jonli yozilib chiqadi, so'ng o'zi
/// printerga yuboriladi.
///
/// Ma'lumot oqimdan emas, SERVERDAN bir marta o'qiladi va muzlatib
/// qo'yiladi. Sababi: oqim avval keshdagi (eskirgan bo'lishi mumkin)
/// qiymatni beradi va server javobi keyinroq keladi - shu sababli
/// ilgari chekda ba'zan ma'lumot to'liq, ba'zan chala chiqardi. Endi
/// hisobot butun ma'lumot kelguncha kutadi, aloqa bo'lmasa esa
/// ogohlantiradi.
class DailyReportScreen extends StatefulWidget {
  const DailyReportScreen({super.key, required this.day});

  final DateTime day;

  @override
  State<DailyReportScreen> createState() => _DailyReportScreenState();
}

class _DailyReportScreenState extends State<DailyReportScreen>
    with SingleTickerProviderStateMixin {
  final _orderService = OrderService();

  /// Yozilish tezligi - butun hisobot shu vaqt ichida chiqadi.
  static const _typeDuration = Duration(milliseconds: 4500);

  late final AnimationController _typer = AnimationController(
    vsync: this,
    duration: _typeDuration,
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed) _printWhenReady();
    });

  final _scrollController = ScrollController();

  DailyReport? _report;
  List<ReceiptPrintLine>? _lines;
  ReceiptSettings _settings = const ReceiptSettings();
  int _width = 32;

  /// Ma'lumot yuklanmoqda yoki xatolik bo'ldi.
  bool _loading = true;
  String? _loadError;

  /// Aloqa yo'q - ma'lumot keshdan olingan bo'lishi mumkin.
  bool _offline = false;

  bool _printing = false;
  bool _printed = false;
  String? _outcome;
  bool _outcomeOk = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typer.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Hisobotni serverdan to'liq o'qib, yig'adi.
  ///
  /// Uchala manba ham (buyurtmalar, chiqimlar, xodimlar) bir vaqtda
  /// so'raladi va HAMMASI kelguncha kutiladi - chala hisobot chop
  /// etilmasligi uchun.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final connected = await _isConnected();
      final results = await Future.wait([
        _orderService.fetchPeriodOrders(
            startOfDay(widget.day), endOfDay(widget.day)),
        ExpenseService()
            .fetchExpensesBetween(startOfDay(widget.day), endOfDay(widget.day)),
        EmployeeService().fetchEmployees(),
        PrinterService.instance.receiptSettings(),
        PrinterService.instance.paperChars(),
      ]);
      if (!mounted) return;

      final report = buildDailyReport(
        orders: results[0] as List<Order>,
        expenses: results[1] as List<Expense>,
        employees: results[2] as List<Employee>,
        day: widget.day,
      );
      final settings = results[3] as ReceiptSettings;
      final width = results[4] as int;

      setState(() {
        _loading = false;
        _offline = !connected;
        _settings = settings;
        _width = width;
        _report = report;
        _lines = dailyReportLines(report, settings, width: width);
      });
      _typer.forward(from: 0);
      _followText();
    } catch (e, st) {
      debugPrint('Kunlik hisobotni yig\'ib bo\'lmadi: $e\n$st');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError =
            'Ma\'lumotlarni olib bo\'lmadi. Aloqani tekshirib, qayta urining.';
      });
    }
  }

  /// Firebase bilan aloqa bormi - `.info/connected` xizmat tugunidan.
  ///
  /// Aloqa bo'lmasa `get()` keshdan javob beradi: hisobot chiqadi,
  /// lekin ma'lumot eskirgan bo'lishi mumkinligi aytiladi.
  Future<bool> _isConnected() async {
    try {
      final snapshot = await FirebaseDatabase.instance
          .ref('.info/connected')
          .get()
          .timeout(const Duration(seconds: 5));
      return snapshot.value == true;
    } catch (_) {
      return false;
    }
  }

  /// Matn yozilgan sari ro'yxat o'zi pastga suriladi.
  ///
  /// Kuzatuvchi faqat bir marta qo'shiladi - "Qayta urinish" bosilganda
  /// ikkinchi marta ulanib, har bir kadrda ikki marta ishlamasligi kerak.
  bool _following = false;

  void _followText() {
    if (_following) return;
    _following = true;
    _typer.addListener(() {
      if (!_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  Future<void> _printWhenReady() async {
    if (_printed || _printing) return;
    _printed = true;
    await _print();
  }

  Future<void> _print() async {
    final lines = _lines;
    final report = _report;
    if (lines == null || report == null || _printing) return;
    setState(() {
      _printing = true;
      _outcome = null;
    });
    final outcome = await PrinterService.instance.printLines(
      // Qog'oz eni sozlamada o'zgartirilgan bo'lsa, qatorlar aynan
      // printer eniga qarab qaytadan o'lchanadi.
      (width) => width == _width
          ? lines
          : dailyReportLines(report, _settings, width: width),
      settings: _settings,
    );
    if (!mounted) return;
    setState(() {
      _printing = false;
      _outcome = outcome.message;
      _outcomeOk = outcome == PrintOutcome.ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bugungi hisobot')),
      body: _loading
          ? const _LoadingView()
          : _loadError != null
              ? _ErrorView(message: _loadError!, onRetry: _load)
              : _buildReport(context),
    );
  }

  Widget _buildReport(BuildContext context) {
    final lines = _lines!;
    return Column(
      children: [
        if (_offline)
          const _Notice(
            icon: Icons.cloud_off_rounded,
            color: AppColors.warning,
            text: 'Aloqa yo\'q - ma\'lumot eskirgan bo\'lishi mumkin.',
          ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: EdgeInsets.fromLTRB(
                16, 16, 16, 8 + MediaQuery.of(context).padding.bottom),
            child: AnimatedBuilder(
              animation: _typer,
              builder: (context, _) => _ReportPaper(
                lines: lines,
                progress: _typer.value,
                width: _width,
              ),
            ),
          ),
        ),
        _BottomBar(
          printing: _printing,
          outcome: _outcome,
          outcomeOk: _outcomeOk,
          onPrint: _print,
        ),
      ],
    );
  }
}

/// Ma'lumot serverdan yig'ilayotgan payt.
///
/// Chek aniq bo'lishi kerak, shu sabab hisobot hamma manba kelguncha
/// ko'rsatilmaydi - bu bir necha soniya olishi mumkin.
class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 18),
            Text(
              'Ma\'lumotlar yangilanmoqda',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Hisobot to\'liq va aniq bo\'lishi uchun barcha ma\'lumot '
              'serverdan qaytadan o\'qilmoqda.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded,
                size: 42, color: AppColors.danger),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Qayta urinish'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ekran tepasidagi qisqa ogohlantirish qatori.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: color.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Chekning ekrandagi ko'rinishi - qog'ozdagidek bir xil kenglikdagi
/// harflar bilan, yozilib borayotgan qismi bilan birga.
class _ReportPaper extends StatelessWidget {
  const _ReportPaper({
    required this.lines,
    required this.progress,
    required this.width,
  });

  final List<ReceiptPrintLine> lines;

  /// 0..1 - yozilish darajasi.
  final double progress;
  final int width;

  static const _fontSize = 11.0;
  static const _lineHeight = 1.4;

  @override
  Widget build(BuildContext context) {
    // Har bir qator + qator oxiri bitta "belgi" deb sanaladi.
    final total = lines.fold<int>(0, (sum, l) => sum + l.text.length + 1);
    final visible = (total * progress).round();
    final done = progress >= 1;

    final widgets = <Widget>[];
    var consumed = 0;
    for (final line in lines) {
      final length = line.text.length + 1;
      if (visible >= consumed + length) {
        widgets.add(_line(line, line.text, false));
      } else if (visible > consumed) {
        widgets
            .add(_line(line, line.text.substring(0, visible - consumed), true));
        break;
      } else {
        break;
      }
      consumed += length;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colorBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topLeft,
        child: SizedBox(
          // Qog'oz eni doim bir xil bo'lishi uchun - matn qisqa bo'lsa
          // ham chek torayib ketmaydi.
          width: _fontSize * 0.6 * width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ...widgets,
              if (!done) const _Cursor(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(ReceiptPrintLine line, String text, bool partial) {
    final child = Text(
      text.isEmpty ? ' ' : text,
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
    if (line.scale == ReceiptTextScale.normal) return child;
    return SizedBox(
      height: _fontSize * _lineHeight * line.scale.heightScale,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Transform.scale(
          scaleX: line.scale.widthScale.toDouble(),
          scaleY: line.scale.heightScale.toDouble(),
          alignment: Alignment.centerLeft,
          child: child,
        ),
      ),
    );
  }
}

/// Yozilayotganini bildiruvchi miltillovchi kursor.
class _Cursor extends StatefulWidget {
  const _Cursor();

  @override
  State<_Cursor> createState() => _CursorState();
}

class _CursorState extends State<_Cursor> with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _blink,
      child: Container(width: 7, height: 13, color: Colors.black87),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.printing,
    required this.outcome,
    required this.outcomeOk,
    required this.onPrint,
  });

  final bool printing;
  final String? outcome;
  final bool outcomeOk;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: context.colorSurface,
        border: Border(top: BorderSide(color: context.colorBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (outcome != null) ...[
            Row(
              children: [
                Icon(
                  outcomeOk
                      ? Icons.check_circle_rounded
                      : Icons.error_outline_rounded,
                  size: 17,
                  color: outcomeOk ? AppColors.success : AppColors.danger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    outcome!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: outcomeOk ? AppColors.success : AppColors.danger,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          ElevatedButton.icon(
            onPressed: printing ? null : onPrint,
            icon: printing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.print_rounded, size: 18),
            label: Text(printing
                ? 'Chop etilmoqda...'
                : outcome == null
                    ? 'Chop etish'
                    : 'Qayta chiqarish'),
          ),
        ],
      ),
    );
  }
}
