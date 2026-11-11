import '../models/receipt_settings.dart';
import 'daily_report.dart';
import 'date_utils.dart';
import 'number_format.dart';
import 'phone.dart';
import 'receipt.dart';
import 'wash_stats.dart';

/// Kunlik yakuniy hisobotning qog'ozga tushadigan qatorlari.
///
/// Chek tor (58 mm da 32 belgi), shu sabab har bir qator o'lchab
/// chiqilgan: nom va summa bitta qatorga sig'masa summa pastga o'tadi,
/// uzun manzil esa ichkariga surilib bo'linadi - hech narsa kesilmaydi.
List<ReceiptPrintLine> dailyReportLines(
  DailyReport report,
  ReceiptSettings settings, {
  int width = 32,
  DateTime? printedAt,
}) {
  final out = <ReceiptPrintLine>[];
  final rule = '-' * width;

  void addRule() {
    if (out.isEmpty || out.last.text == rule) return;
    out.add(ReceiptPrintLine(rule));
  }

  void raw(String text, {bool bold = false}) {
    for (final line in receiptWrap(asciiSafe(text), width)) {
      out.add(ReceiptPrintLine(line, bold: bold));
    }
  }

  void center(
    String text, {
    bool bold = false,
    ReceiptTextScale scale = ReceiptTextScale.normal,
  }) {
    final effective = width ~/ scale.widthScale;
    for (final line in receiptWrap(asciiSafe(text), effective)) {
      out.add(ReceiptPrintLine(
        receiptAlign(line, effective, ReceiptAlign.center),
        scale: scale,
        bold: bold,
      ));
    }
  }

  /// Chapda nom, o'ngda summa. Sig'masa summa pastki qatorga o'tadi.
  void row(
    String label,
    String value, {
    ReceiptTextScale scale = ReceiptTextScale.normal,
    bool bold = false,
  }) {
    final effective = width ~/ scale.widthScale;
    final left = asciiSafe(label);
    final right = asciiSafe(value);
    if (left.length + right.length + 1 <= effective) {
      out.add(ReceiptPrintLine(receiptPad(left, right, effective),
          scale: scale, bold: bold));
      return;
    }
    for (final line in receiptWrap(left, effective)) {
      out.add(ReceiptPrintLine(line, scale: scale, bold: bold));
    }
    out.add(ReceiptPrintLine(receiptPad('', right, effective),
        scale: scale, bold: bold));
  }

  void section(String title) {
    addRule();
    raw(title, bold: true);
  }

  /// Ichkariga surilgan qator - uzun bo'lsa bo'linadi.
  void indent(String text, {int level = 1}) {
    final pad = '  ' * level;
    for (final line in receiptWrap(asciiSafe(text), width - pad.length)) {
      out.add(ReceiptPrintLine('$pad$line'));
    }
  }

  /// Bajarilgan ish bloki - xizmat TURI bo'yicha.
  ///
  /// Bitta tur bo'lsa bitta qatorga sig'adi. Bir nechta bo'lsa umumiy
  /// son yuqorida, turlari esa ichkariroqda alohida qatorlarda.
  void workBlock(String label, List<ProductWork> work, {required int level}) {
    if (work.isEmpty) return;
    void write(String text) =>
        level == 0 ? raw(text) : indent(text, level: level);

    if (work.length == 1) {
      // Bitta tur - ikki marta ikki nuqta qo'ymaymiz:
      // "Yuvdi: Gilam 7 ta - 96.5 m2".
      final p = work.single;
      final volume = p.volumeLabel;
      write('$label: ${p.productName} ${p.itemCount} ta'
          '${volume.isEmpty ? '' : ' - $volume'}');
      return;
    }
    final total = work.fold<int>(0, (sum, p) => sum + p.itemCount);
    write('$label: $total ta');
    for (final p in work) {
      indent(_productLine(p), level: level + 1);
    }
  }

  String money(double value) => fmtSom(value);

  // ------------------------------------------------------------ sarlavha
  final at = printedAt ?? DateTime.now();
  center('KUNLIK HISOBOT', bold: true);
  center(dayWithWeekdayLabel(report.day));
  center('Chop etildi: ${timeLabel(at)}');

  // ---------------------------------------------------------------- pul
  section('PUL');
  row('Naqd:', money(report.income.cash));
  row('Karta:', money(report.income.card));
  row('Jami tushum:', money(report.income.total));
  row('Chiqim:', money(report.expenseTotal));
  addRule();
  row('Sof foyda:', money(report.profit),
      scale: ReceiptTextScale.tall, bold: true);

  // ------------------------------------------------------ qarz, chegirma
  final hasDebtBlock =
      report.income.debtPaid > 0 || report.newDebt > 0 || report.discount > 0;
  if (hasDebtBlock) {
    section('QARZ VA CHEGIRMA');
    if (report.income.debtPaid > 0) {
      row('Qarzdan yopildi:', money(report.income.debtPaid));
    }
    if (report.newDebt > 0) row('Yangi qarz:', money(report.newDebt));
    if (report.discount > 0) row('Chegirma:', money(report.discount));
  }

  // ---------------------------------------------------- yangi buyurtmalar
  section('YANGI BUYURTMA - ${report.createdOrders.length} ta');
  if (report.createdOrders.isEmpty) {
    raw('Bugun yangi buyurtma yo\'q');
  } else {
    for (final order in report.createdOrders) {
      // Raqam va telefon bitta qatorda: "#412  +998 90 123 45 67".
      row(order.code, formatPhoneForDisplay(order.customerPhone));
    }
  }

  // ------------------------------------------------ yetgazilgan buyurtma
  section('YETGAZILGAN - ${report.deliveredOrders.length} ta');
  if (report.deliveredOrders.isEmpty) {
    raw('Bugun yetgazilgan buyurtma yo\'q');
  } else {
    for (final order in report.deliveredOrders) {
      row(order.code, money(order.totalPrice));
      indent(formatPhoneForDisplay(order.customerPhone));
      if (order.address.trim().isNotEmpty) indent(order.address.trim());
      if (order.debtAmount > 0) indent('Qarz: ${money(order.debtAmount)}');
    }
  }

  // ------------------------------------------------------------ xodimlar
  section('XODIMLAR');
  if (report.employees.isEmpty) {
    raw('Bugun faollik qayd etilmadi');
  } else {
    for (var i = 0; i < report.employees.length; i++) {
      final e = report.employees[i];
      if (i > 0) out.add(const ReceiptPrintLine(''));
      raw(e.name, bold: true);
      if (e.createdOrders > 0) {
        indent('Yangi buyurtma: ${e.createdOrders} ta');
      }
      // Xizmat turi bo'yicha: "Gilam: 8 ta - 96.5 m2".
      workBlock('Yuvdi', e.washed, level: 1);
      workBlock('Qadoqladi', e.packaged, level: 1);
      // Har biri alohida qatorda: ikkisini bitta qatorga siqsak, tor
      // qog'ozda "Yetgazdi:" va soni ajralib qolardi.
      if (e.delivery.pickedUpCount > 0) {
        indent('Olib keldi: ${e.delivery.pickedUpCount} ta');
      }
      if (e.delivery.deliveredCount > 0) {
        indent('Yetgazdi: ${e.delivery.deliveredCount} ta');
      }
      if (e.delivery.cashTotal > 0) {
        indent('Naqd: ${money(e.delivery.cashTotal)}');
      }
      if (e.delivery.cardTotal > 0) {
        indent('Karta: ${money(e.delivery.cardTotal)}');
      }
    }
  }

  // ------------------------------------------------------------ sex ishi
  if (report.washed.isNotEmpty || report.packaged.isNotEmpty) {
    section('SEX JAMI');
    workBlock('Yuvildi', report.washed, level: 0);
    workBlock('Qadoqlandi', report.packaged, level: 0);
  }

  // ------------------------------------------------------- qaytarilganlar
  if (report.returnedOrders.isNotEmpty) {
    section('QAYTARILGAN - ${report.returnedOrders.length} ta');
    for (final order in report.returnedOrders) {
      raw(order.code);
      final reason = order.returnReason?.trim() ?? '';
      indent(reason.isEmpty ? 'Sabab yozilmagan' : reason);
    }
    // Qayta ish sex hajmiga qo'shilmaydi - buni aniq yozib qo'yamiz,
    // aks holda raqamlar kam ko'rinib chalkashtirardi. Matn bitta
    // qatorga sig'adigan qilib qisqa olingan.
    indent('Qayta yuvish hajmga kirmaydi');
  }

  // -------------------------------------------------------------- oxiri
  final title = settings.title;
  if (title != null) {
    addRule();
    center(title);
  }

  return out;
}

/// "Gilam: 8 ta - 96.5 m2" - hajmi bo'lmasa faqat soni yoziladi.
String _productLine(ProductWork work) {
  final volume = work.volumeLabel;
  final count = '${work.itemCount} ta';
  return volume.isEmpty
      ? '${work.productName}: $count'
      : '${work.productName}: $count - $volume';
}
