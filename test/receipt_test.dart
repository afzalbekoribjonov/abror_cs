import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/receipt_settings.dart';
import 'package:gilam_yuvish/utils/receipt.dart';

final _at = DateTime(2026, 9, 23, 14, 5).millisecondsSinceEpoch;

Order _order({
  required List<Map<String, Object?>> items,
  double total = 0,
  double discount = 0,
  double paid = 0,
}) {
  return Order.fromMap('21', {
    'customerName': 'Mijoz',
    'customerPhone': '998901234567',
    'status': 'yetgazildi',
    'createdAt': _at,
    'deliveredAt': _at,
    'totalPrice': total,
    'discountAmount': discount,
    if (paid > 0)
      'payments': {
        'a': {
          'amount': paid,
          'method': 'Naqd pul',
          'at': _at,
          'kind': 'delivery',
        },
      },
    'items': {
      for (var i = 0; i < items.length; i++) '${i + 1}': items[i],
    },
  });
}

Map<String, Object?> _item(String name, String hajm, double price) => {
      'itemId': '21/x',
      'productName': name,
      'hajm': hajm,
      'price': price,
    };

/// Chekdagi summani topadi: "Jami:            160 000 so'm" -> 160 000.
String? _amountOf(String text, String label) {
  for (final line in text.split('\n')) {
    if (!line.startsWith(label)) continue;
    return line.substring(label.length).trim();
  }
  return null;
}

void main() {
  test('chek tuzilishi - chegirma va qarz bilan', () {
    final receipt = Receipt.fromOrder(
        _order(
          total: 160000,
          discount: 10000,
          paid: 130000,
          items: [
            _item('Gilam', '2×3 m (6 m²)', 60000),
            _item('Gilam', '1×4 m (4 m²)', 40000),
            _item('Yakandoz', '1 dona', 70000),
          ],
        ),
        const ReceiptSettings(
          titleText: 'Gilam yuvish',
          headerNote: 'Marg\'ilon sh.\n\n+998 90 000 00 00',
        ));

    final text = renderReceiptText(receipt);
    final lines = text.split('\n');

    expect(lines.first.trim(), 'Gilam yuvish');
    // Qo'shimcha qatorlar alohida chiqadi, bo'sh qator tashlanadi.
    expect(lines[1].trim(), 'Marg\'ilon sh.');
    expect(lines[2].trim(), '+998 90 000 00 00');
    expect(lines[3].trim(), '#21 - 23.09.2026 14:05');
    expect(text, contains('1. Gilam (2x3)'));
    expect(text, contains('2. Gilam (1x4)'));
    expect(text, contains('3. Yakandoz (1 dona)'));
    expect(lines.last.trim(), "E'tiboringiz uchun rahmat!");

    // Har bir qator qog'ozga sig'ishi kerak.
    for (final line in lines) {
      expect(line.length, lessThanOrEqualTo(32), reason: line);
    }
  });

  test('summa qatorlari tartibi: jami, qarzdorlik, chegirma, to\'langan', () {
    final receipt = Receipt.fromOrder(
      _order(
        total: 160000,
        discount: 10000,
        paid: 130000,
        items: [_item('Gilam', '2×3 m (6 m²)', 160000)],
      ),
      const ReceiptSettings(),
    );
    final text = renderReceiptText(receipt);

    expect(text.indexOf('Jami:'), lessThan(text.indexOf('Qarzdorlik:')));
    expect(text.indexOf('Qarzdorlik:'), lessThan(text.indexOf('Chegirma:')));
    expect(text.indexOf('Chegirma:'), lessThan(text.indexOf('To\'langan:')));
  });

  test('jami - qarzdorlik - chegirma = to\'langan', () {
    final receipt = Receipt.fromOrder(
      _order(
        total: 160000,
        discount: 10000,
        paid: 130000,
        items: [_item('Gilam', '2×3 m (6 m²)', 160000)],
      ),
      const ReceiptSettings(),
    );
    final text = renderReceiptText(receipt);

    expect(_amountOf(text, 'Jami:'), "160 000 so'm");
    // 160 000 - 10 000 chegirma = 150 000 to'lanishi kerak edi,
    // 130 000 olingan, demak 20 000 qarz.
    expect(_amountOf(text, 'Qarzdorlik:'), "20 000 so'm");
    expect(_amountOf(text, 'Chegirma:'), "10 000 so'm");
    expect(_amountOf(text, 'To\'langan:'), "130 000 so'm");
  });

  test('to\'langan summa - mijozdan olingan pul, oldindan olingani bilan', () {
    final order = Order.fromMap('21', {
      'status': 'yetgazildi',
      'createdAt': _at,
      'deliveredAt': _at,
      'totalPrice': 100000,
      'payments': {
        // Kecha oldindan olingan.
        'a': {'amount': 40000, 'method': 'Naqd pul', 'at': _at - 86400000},
        // Topshirishda olingan.
        'b': {'amount': 60000, 'method': 'Karta', 'at': _at},
      },
      'items': {
        '1': _item('Gilam', '2×3 m (6 m²)', 100000),
      },
    });
    final text =
        renderReceiptText(Receipt.fromOrder(order, const ReceiptSettings()));

    expect(_amountOf(text, 'To\'langan:'), "100 000 so'm");
    expect(text.contains('Qarzdorlik'), isFalse);
  });

  test('to\'liq to\'langanda qarz va chegirma qatorlari chiqmaydi', () {
    final receipt = Receipt.fromOrder(
      _order(
        total: 60000,
        paid: 60000,
        items: [_item('Gilam', '2×3 m (6 m²)', 60000)],
      ),
      const ReceiptSettings(),
    );
    final text = renderReceiptText(receipt);
    expect(text.contains('Chegirma'), isFalse);
    expect(text.contains('Qarzdorlik'), isFalse);
    expect(text, contains('Jami:'));
    expect(_amountOf(text, 'To\'langan:'), "60 000 so'm");
  });

  test('to\'langan qatori kattaroq chiqadi', () {
    final lines = receiptLines(
      Receipt.fromOrder(
        _order(
          total: 60000,
          paid: 60000,
          items: [_item('Gilam', '2×3 m (6 m²)', 60000)],
        ),
        const ReceiptSettings(),
      ),
    );
    final paid = lines.firstWhere((l) => l.text.startsWith('To\'langan:'));
    expect(paid.scale, ReceiptTextScale.tall);
    expect(paid.bold, isTrue);
    // Baland harf qatorga sig'adigan belgi sonini kamaytirmaydi -
    // nom va summa bitta qatorda qoladi.
    expect(paid.text.length, 32);

    final jami = lines.firstWhere((l) => l.text.startsWith('Jami:'));
    expect(jami.scale, ReceiptTextScale.normal);
  });

  test('"Katta" o\'lchamda summa pastki qatorga tushadi va sig\'adi', () {
    final lines = receiptLines(
      Receipt.fromOrder(
        _order(
          total: 215600,
          paid: 215600,
          items: [_item('Gilam', '2×3 m (6 m²)', 215600)],
        ),
        const ReceiptSettings(paidScale: ReceiptTextScale.large),
      ),
    );
    final big = lines.where((l) => l.scale == ReceiptTextScale.large).toList();
    expect(big.length, 2, reason: 'nom va summa alohida qatorda');
    for (final line in big) {
      // Eni ikki barobar bo'lgani uchun qatorga 16 belgi sig'adi.
      expect(line.text.length, lessThanOrEqualTo(16), reason: line.text);
    }
    expect(big.last.trimmed, "215 600 so'm");
  });

  test('sozlama qatorlarni o\'chira oladi', () {
    final receipt = Receipt.fromOrder(
      _order(
        total: 60000,
        paid: 40000,
        items: [_item('Gilam', '2×3 m (6 m²)', 60000)],
      ),
      const ReceiptSettings(
        showTotal: false,
        showDebt: false,
        showPaid: false,
        showOrderNumber: false,
        showOrderDate: false,
        numberItems: false,
        showItemSizes: false,
        showCurrency: false,
        footerText: '',
      ),
    );
    final text = renderReceiptText(receipt);
    expect(text.contains('Jami'), isFalse);
    expect(text.contains('Qarzdorlik'), isFalse);
    expect(text.contains('To\'langan'), isFalse);
    expect(text.contains('#21'), isFalse);
    expect(text.contains('1.'), isFalse);
    expect(text.contains('so\'m'), isFalse);
    expect(text, contains('Gilam'));
    // Ketma-ket ikkita ajratuvchi chiziq chiqmasligi kerak.
    expect(text.contains('${'-' * 32}\n${'-' * 32}'), isFalse);
  });

  group('topshirilmagan buyurtma cheki', () {
    /// Tayyor, lekin hali topshirilmagan buyurtma.
    Order ready(
            {double paid = 0, List<String> itemStatuses = const ['tayyor']}) =>
        Order.fromMap('21', {
          'customerName': 'Mijoz',
          'customerPhone': '998901234567',
          'createdAt': _at,
          'status': 'yetgazishga_tayyor',
          'totalPrice': 100000,
          if (paid > 0)
            'payments': {
              'a': {'amount': paid, 'method': 'Naqd pul', 'at': _at},
            },
          'items': {
            for (var i = 0; i < itemStatuses.length; i++)
              '${i + 1}': {
                'itemId': '21/${i + 1}',
                'productName': 'Gilam',
                'hajm': '2x3 m',
                'price': 100000 / itemStatuses.length,
                'status': itemStatuses[i],
              },
          },
        });

    test('qoldiq "Qarzdorlik" emas, "Qoldiq" deb yoziladi', () {
      final text = renderReceiptText(
          Receipt.fromOrder(ready(paid: 40000), const ReceiptSettings()));
      expect(text.contains('Qarzdorlik'), isFalse,
          reason: 'hali topshirilmagan - bu qarz emas');
      expect(_amountOf(text, 'Qoldiq:'), "60 000 so'm");
      expect(_amountOf(text, 'To\'langan:'), "40 000 so'm");
      expect(_amountOf(text, 'Jami:'), "100 000 so'm");
    });

    test('qisman to\'langan buyurtmada uchala summa ham chiqadi', () {
      final lines = receiptLines(
          Receipt.fromOrder(ready(paid: 40000), const ReceiptSettings()));
      final order = [
        for (final l in lines)
          if (l.text.startsWith('Jami:') ||
              l.text.startsWith('Qoldiq:') ||
              l.text.startsWith('To\'langan:'))
            l.text.split(':').first,
      ];
      expect(order, ['Jami', 'Qoldiq', 'To\'langan']);
    });

    test('bir qismi sexda bo\'lsa holat qatori chiqadi', () {
      final text = renderReceiptText(Receipt.fromOrder(
        ready(itemStatuses: ['tayyor', 'yuvilmoqda', 'qadoqlashda']),
        const ReceiptSettings(),
      ));
      expect(text, contains('Tayyor: 1 ta - Sexda: 2 ta'));
    });

    test('hammasi tayyor bo\'lsa holat qatori chiqmaydi', () {
      final text = renderReceiptText(Receipt.fromOrder(
        ready(itemStatuses: ['tayyor', 'tayyor']),
        const ReceiptSettings(),
      ));
      expect(text.contains('Sexda'), isFalse);
    });

    test('barcha qatorlar qog\'ozga sig\'adi', () {
      final lines = receiptLines(Receipt.fromOrder(
        ready(paid: 40000, itemStatuses: ['tayyor', 'yuvilmoqda']),
        const ReceiptSettings(),
      ));
      for (final line in lines) {
        expect(line.text.length, lessThanOrEqualTo(32 ~/ line.scale.widthScale),
            reason: line.text);
      }
    });
  });

  test('summa hech qachon kesilmaydi', () {
    final receipt = Receipt.fromOrder(
        _order(
          total: 1200000,
          paid: 1200000,
          items: [
            _item('Juda uzun nomli katta gilam mahsuloti', '2×3 m (6 m²)',
                1200000),
          ],
        ),
        const ReceiptSettings());
    final text = renderReceiptText(receipt);
    expect(text, contains('1 200 000'));
    for (final line in text.split('\n')) {
      expect(line.length, lessThanOrEqualTo(32), reason: line);
    }
  });

  test('asciiSafe begona belgilarni tozalaydi', () {
    expect(asciiSafe('Oʻzbek'), "O'zbek");
    expect(asciiSafe('2×3 m²'), '2x3 m2');
    expect(asciiSafe('Гилам'), '');
    expect(asciiSafe("E'tibor"), "E'tibor");
  });

  test('o\'lchanmagan xizmat narxsiz chiqadi', () {
    final receipt = Receipt.fromOrder(
        _order(
          total: 0,
          items: [_item('Palos', '', 0)],
        ),
        const ReceiptSettings());
    expect(receipt.items.single.amount, isNull);
    expect(renderReceiptText(receipt), contains('1. Palos'));
  });

  test('juda uzun nom qatorlarga bo\'linadi, hech narsa chiqib ketmaydi', () {
    final receipt = Receipt.fromOrder(
      _order(
        total: 1200000,
        paid: 1200000,
        items: [
          _item('Juda uzun nomli katta gilam mahsuloti', '3.45×4.80 m (16 m²)',
              1200000),
        ],
      ),
      const ReceiptSettings(),
    );
    final text = renderReceiptText(receipt);
    expect(text, contains('1 200 000'));
    expect(text, contains('Juda uzun'));
    for (final line in text.split('\n')) {
      expect(line.length, lessThanOrEqualTo(32), reason: line);
    }
  });

  test('uzun pastki matn ham sig\'adi', () {
    final receipt = Receipt.fromOrder(
      _order(total: 1000, paid: 1000, items: [_item('Gilam', '1 dona', 1000)]),
      const ReceiptSettings(
        footerText:
            'Bizni tanlaganingiz uchun katta rahmat, yana kutib qolamiz',
      ),
    );
    for (final line in renderReceiptText(receipt).split('\n')) {
      expect(line.length, lessThanOrEqualTo(32), reason: line);
    }
  });

  test('80 mm qog\'ozda ham qatorlar sig\'adi', () {
    final receipt = Receipt.fromOrder(
      _order(
        total: 165600,
        paid: 165600,
        items: [
          _item('Gilam 10.000', '3.45×4.80 m (16 m²)', 165600),
        ],
      ),
      const ReceiptSettings(),
    );
    for (final line in renderReceiptText(receipt, width: 48).split('\n')) {
      expect(line.length, lessThanOrEqualTo(48), reason: line);
    }
  });
}

extension on ReceiptPrintLine {
  String get trimmed => text.trim();
}
