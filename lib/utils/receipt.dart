import '../models/item_status.dart';
import '../models/order.dart';
import '../models/order_status.dart';
import '../models/receipt_settings.dart';
import 'number_format.dart';
import 'order_copy.dart';
import 'phone.dart';

/// Chekdagi summa qatori: chapda nom, o'ngda summa.
class ReceiptLine {
  const ReceiptLine(
    this.label, {
    this.amount,
    this.scale = ReceiptTextScale.normal,
    this.bold = false,
  });

  final String label;

  /// null bo'lsa faqat nom chop etiladi.
  final String? amount;

  /// Qator harflarining kattaligi.
  final ReceiptTextScale scale;

  final bool bold;
}

/// Chekdagi bitta xizmat.
class ReceiptItem {
  const ReceiptItem({required this.name, this.size, this.amount});

  /// "1. Gilam"
  final String name;

  /// "3.45x4.80" - sozlamada o'chirilgan yoki o'lchanmagan bo'lsa null.
  final String? size;

  /// "165 600" - narxi yo'q bo'lsa null.
  final String? amount;
}

/// Qog'ozga tushadigan tayyor qator: matn allaqachon kerakli kenglikka
/// keltirilgan, faqat kattaligi alohida uzatiladi.
class ReceiptPrintLine {
  const ReceiptPrintLine(
    this.text, {
    this.scale = ReceiptTextScale.normal,
    this.bold = false,
  });

  final String text;
  final ReceiptTextScale scale;
  final bool bold;
}

/// Chop etiladigan chek - printerdan mustaqil tuzilma.
///
/// Shu sabab uni printersiz ham ko'rish mumkin: ilovadagi ko'rinish ham,
/// printerga yuboriladigan baytlar ham aynan shu tuzilmadan yasaladi.
class Receipt {
  const Receipt({
    required this.settings,
    required this.title,
    this.noteLines = const [],
    required this.orderLine,
    required this.customerLines,
    required this.items,
    required this.total,
    required this.summary,
    required this.paid,
    required this.footer,
    this.statusNote,
  });

  /// Buyurtmadan chek yasaydi.
  ///
  /// Pul qismi ataylab hisoblab chiqariladi, saqlangan maydonlardan
  /// ko'chirilmaydi - shunda chekdagi raqamlar doim bir-biriga mos
  /// keladi:
  ///
  ///     Jami - Qarzdorlik - Chegirma = To'langan
  ///
  ///  * **Jami** - xizmatlarning umumiy narxi;
  ///  * **Qarzdorlik** - hali olinmagan qoldiq;
  ///  * **Chegirma** - kechirilgan, hech qachon olinmaydigan summa;
  ///  * **To'langan** - mijozdan haqiqatda qabul qilingan pul, ya'ni
  ///    barcha to'lovlar yig'indisi (oldindan olingani ham shu yerda).
  factory Receipt.fromOrder(Order order, ReceiptSettings settings) {
    final items = <ReceiptItem>[];
    for (var i = 0; i < order.items.length; i++) {
      final item = order.items[i];
      final size = shortSizeLabel(item.hajm);
      items.add(ReceiptItem(
        name: settings.numberItems
            ? '${i + 1}. ${item.productName}'
            : item.productName,
        size: settings.showItemSizes && size.isNotEmpty ? size : null,
        amount: settings.showItemPrices && item.price > 0
            ? formatAmount(item.price)
            : null,
      ));
    }

    String money(double value) => settings.showCurrency
        ? '${formatAmount(value)} so\'m'
        : formatAmount(value);

    // Topshirilmagan buyurtmada qoldiq - bu qarz emas, hali olinmagan
    // pul. Shu sabab nomi ham boshqacha yoziladi.
    final delivered = order.status == OrderStatus.yetgazildi;
    final remaining = order.remainingAmount;
    final summary = <ReceiptLine>[
      if (settings.showDebt && remaining > 0)
        ReceiptLine(
          delivered ? settings.debtLabel : settings.remainingLabel,
          amount: money(remaining),
        ),
      if (settings.showDiscount && order.discountAmount > 0)
        ReceiptLine(settings.discountLabel,
            amount: money(order.discountAmount)),
    ];

    // Buyurtma hali to'liq topshirilmagan bo'lsa - qaysi qismi tayyor,
    // qaysi biri sexda qolgani bitta qatorda yoziladi.
    final inWorkshop = order.items
        .where((i) => !i.isDelivered && i.status != ItemStatus.tayyor);
    final readyNow = order.deliverableItems.length;
    final statusNote = !delivered && inWorkshop.isNotEmpty
        ? 'Tayyor: $readyNow ta - Sexda: ${inWorkshop.length} ta'
        : null;

    final date = DateTime.fromMillisecondsSinceEpoch(
        order.deliveredAt ?? order.createdAt);
    final orderParts = <String>[
      if (settings.showOrderNumber) order.code,
      if (settings.showOrderDate) _dateLabel(date),
    ];

    return Receipt(
      settings: settings,
      title: settings.title,
      noteLines: settings.noteLines,
      orderLine: orderParts.isEmpty ? null : orderParts.join(' - '),
      customerLines: [
        if (settings.showCustomerName && order.customerName.isNotEmpty)
          order.customerName,
        if (settings.showCustomerPhone && order.customerPhone.isNotEmpty)
          formatPhoneForDisplay(order.customerPhone),
      ],
      items: items,
      statusNote: statusNote,
      total: settings.showTotal
          ? ReceiptLine(settings.totalLabel, amount: money(order.totalPrice))
          : null,
      summary: summary,
      paid: settings.showPaid
          ? ReceiptLine(
              settings.paidLabel,
              amount: money(order.totalReceived),
              scale: settings.paidScale,
              bold: true,
            )
          : null,
      footer: settings.footerText.trim().isEmpty
          ? null
          : settings.footerText.trim(),
    );
  }

  final ReceiptSettings settings;

  /// Chek sarlavhasi (nom) - sozlanmagan bo'lsa null.
  final String? title;

  /// Nom ostidagi qo'shimcha qatorlar (manzil, telefon va h.k.).
  final List<String> noteLines;
  final String? orderLine;
  final List<String> customerLines;
  final List<ReceiptItem> items;

  /// Buyurtma hali to'liq topshirilmaganda xizmatlardan keyin
  /// chiqadigan qisqa izoh: nechtasi tayyor, nechtasi sexda.
  final String? statusNote;

  /// Xizmatlardan keyingi birinchi qator.
  final ReceiptLine? total;

  /// Qarzdorlik va chegirma.
  final List<ReceiptLine> summary;

  /// Mijozdan olingan pul - chekdagi eng katta qator.
  final ReceiptLine? paid;

  final String? footer;
}

String _two(int v) => v.toString().padLeft(2, '0');

String _dateLabel(DateTime d) =>
    '${_two(d.day)}.${_two(d.month)}.${d.year} ${_two(d.hour)}:${_two(d.minute)}';

/// Termoprinter faqat oddiy lotin harflarini ishonchli chop etadi.
///
/// Turli xil apostroflar (oʻ, oʼ, o') bitta oddiy belgiga keltiriladi,
/// qolgan begona belgilar esa tushirib qoldiriladi - aks holda chekda
/// tushunarsiz belgilar chiqardi.
String asciiSafe(String input) {
  const replacements = {
    'ʻ': "'", // ʻ
    'ʼ': "'", // ʼ
    '‘': "'",
    '’': "'",
    '“': '"',
    '”': '"',
    '–': '-',
    '—': '-',
    '×': 'x',
    '·': '-',
    '²': '2',
    '…': '...',
  };

  final buffer = StringBuffer();
  for (final char in input.split('')) {
    final replaced = replacements[char];
    if (replaced != null) {
      buffer.write(replaced);
      continue;
    }
    final code = char.codeUnitAt(0);
    if (code >= 32 && code <= 126) buffer.write(char);
  }
  return buffer.toString();
}

/// Chekning qog'ozga tushadigan qatorlari - ekrandagi namuna ham, printer
/// ham aynan shu qatorlardan foydalanadi.
///
/// [width] - oddiy harf bilan bir qatorga sig'adigan belgilar soni
/// (58 mm uchun 32, 80 mm uchun 48). Kattalashtirilgan qatorlarda u
/// avtomatik ravishda ikki barobar kamayadi.
List<ReceiptPrintLine> receiptLines(Receipt receipt, {int width = 32}) {
  final settings = receipt.settings;
  final out = <ReceiptPrintLine>[];
  final rule = '-' * width;

  // Ajratuvchi chiziq faqat kerak bo'lganda qo'yiladi: chekning boshida
  // ham, ketma-ket ikkitasi ham chiqmaydi.
  void addRule() {
    if (out.isEmpty || out.last.text == rule) return;
    out.add(ReceiptPrintLine(rule));
  }

  void addAligned(
    String text,
    ReceiptAlign align, {
    ReceiptTextScale scale = ReceiptTextScale.normal,
    bool bold = false,
  }) {
    final effective = width ~/ scale.widthScale;
    for (final line in receiptWrap(asciiSafe(text), effective)) {
      out.add(ReceiptPrintLine(receiptAlign(line, effective, align),
          scale: scale, bold: bold));
    }
  }

  // ---- Sarlavha ----
  final title = receipt.title;
  if (title != null && title.trim().isNotEmpty) {
    addAligned(title.trim(), settings.headerAlign, bold: true);
  }
  for (final line in receipt.noteLines) {
    addAligned(line, settings.headerAlign);
  }
  final orderLine = receipt.orderLine;
  if (orderLine != null && orderLine.isNotEmpty) {
    addAligned(orderLine, settings.headerAlign);
  }
  for (final line in receipt.customerLines) {
    addAligned(line, settings.headerAlign);
  }

  // ---- Xizmatlar ----
  if (receipt.items.isNotEmpty) {
    addRule();
    for (var i = 0; i < receipt.items.length; i++) {
      for (final line in _itemLines(receipt.items[i], width)) {
        out.add(ReceiptPrintLine(line));
      }
      final isLast = i == receipt.items.length - 1;
      if (settings.spaceBetweenItems && !isLast) {
        out.add(const ReceiptPrintLine(''));
      }
    }
  }

  // ---- Buyurtma holati ----
  final statusNote = receipt.statusNote;
  if (statusNote != null && statusNote.isNotEmpty) {
    addRule();
    addAligned(statusNote, ReceiptAlign.center);
  }

  // ---- Pul ----
  // Avval "Jami", keyin qarzdorlik va chegirma, eng oxirida esa mijozdan
  // olingan pul - u alohida chiziq bilan ajratiladi va kattaroq chiqadi.
  final money = <ReceiptLine>[
    if (receipt.total != null) receipt.total!,
    ...receipt.summary,
  ];
  if (money.isNotEmpty) {
    addRule();
    for (final line in money) {
      out.addAll(_rowLines(line, width));
    }
  }
  final paid = receipt.paid;
  if (paid != null) {
    addRule();
    out.addAll(_rowLines(paid, width));
  }

  // ---- Pastki matn ----
  final footer = receipt.footer;
  if (footer != null) {
    addRule();
    addAligned(footer, settings.footerAlign);
  }
  return out;
}

/// Faqat matn - sinov va nusxa olish uchun.
List<String> receiptTextLines(Receipt receipt, {int width = 32}) =>
    [for (final line in receiptLines(receipt, width: width)) line.text];

/// Summa qatori. Nom va summa bitta qatorga sig'masa, summa pastki
/// qatorga o'ngga tekislanib tushadi - hech qachon kesilmaydi.
List<ReceiptPrintLine> _rowLines(ReceiptLine line, int width) {
  final scale = line.scale;
  final effective = width ~/ scale.widthScale;
  final label = asciiSafe(line.label);
  final amount = line.amount == null ? null : asciiSafe(line.amount!);

  ReceiptPrintLine make(String text) =>
      ReceiptPrintLine(text, scale: scale, bold: line.bold);

  if (amount == null) {
    return [for (final l in receiptWrap(label, effective)) make(l)];
  }
  if (label.length + amount.length + 1 <= effective) {
    return [make(receiptPad(label, amount, effective))];
  }
  return [
    for (final l in receiptWrap(label, effective)) make(l),
    make(receiptPad('', amount, effective)),
  ];
}

/// Bitta xizmatning qatorlari.
///
/// Hammasi bitta qatorga sig'sa - bitta qator. Sig'masa, o'lcham pastki
/// qatorga tushadi: aks holda uzun nom summani qatordan surib chiqarib,
/// chek tartibsiz ko'rinardi.
List<String> _itemLines(ReceiptItem item, int width) {
  final name = asciiSafe(item.name);
  final size = item.size == null ? null : asciiSafe(item.size!);
  final amount = item.amount == null ? null : asciiSafe(item.amount!);

  final oneLine = size == null ? name : '$name ($size)';

  if (amount == null) return receiptWrap(oneLine, width);

  // Hammasi sig'sa - bitta qator.
  if (oneLine.length + amount.length + 1 <= width) {
    return [receiptPad(oneLine, amount, width)];
  }

  // Sig'masa: nom (kerak bo'lsa bir necha qatorga), so'ng o'lcham va
  // summa alohida qatorda.
  return [
    ...receiptWrap(name, width),
    receiptPad(size == null ? '' : '   ($size)', amount, width),
  ];
}

/// Matnni qatorga sig'adigan bo'laklarga bo'ladi - so'zlar buzilmaydi.
/// Bitta so'zning o'zi sig'masa, u majburan bo'linadi.
List<String> receiptWrap(String text, int width) {
  if (text.length <= width) return [text];

  final lines = <String>[];
  var current = '';
  for (final word in text.split(' ')) {
    if (current.isEmpty) {
      current = word;
    } else if (current.length + 1 + word.length <= width) {
      current = '$current $word';
    } else {
      lines.add(current);
      current = word;
    }
  }
  if (current.isNotEmpty) lines.add(current);

  final out = <String>[];
  for (final line in lines) {
    var rest = line;
    while (rest.length > width) {
      out.add(rest.substring(0, width));
      rest = rest.substring(width);
    }
    if (rest.isNotEmpty) out.add(rest);
  }
  return out;
}

/// Matnni qatorda kerakli tomonga suradi.
String receiptAlign(String text, int width, ReceiptAlign align) {
  if (text.length >= width) return text;
  switch (align) {
    case ReceiptAlign.left:
      return text;
    case ReceiptAlign.center:
      return '${' ' * ((width - text.length) ~/ 2)}$text';
    case ReceiptAlign.right:
      return '${' ' * (width - text.length)}$text';
  }
}

/// Chapda nom, o'ngda summa. Summa hech qachon kesilmaydi.
String receiptPad(String left, String right, int width) {
  final space = width - right.length - 1;
  final trimmed =
      left.length > space && space > 0 ? left.substring(0, space) : left;
  final gap = width - trimmed.length - right.length;
  return '$trimmed${' ' * (gap < 1 ? 1 : gap)}$right';
}

/// To'liq matn ko'rinishi - sinov va tekshiruv uchun.
String renderReceiptText(Receipt receipt, {int width = 32}) =>
    receiptTextLines(receipt, width: width).join('\n');
