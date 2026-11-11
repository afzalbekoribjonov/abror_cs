import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/receipt_settings.dart';
import 'package:gilam_yuvish/utils/receipt.dart';

/// Chekning haqiqiy ko'rinishini konsolga chiqaradi - printersiz
/// tekshirish uchun.
void _show(String title, Receipt receipt) {
  final text = renderReceiptText(receipt);
  // ignore: avoid_print
  print('\n$title\n|${'-' * 32}|\n$text\n|${'-' * 32}|\n');
  for (final line in text.split('\n')) {
    expect(line.length, lessThanOrEqualTo(32), reason: line);
  }
}

Order _order(Map<String, Object?> items,
    {double total = 0, double discount = 0, double paid = 0}) {
  final at = DateTime(2026, 9, 23, 11, 1).millisecondsSinceEpoch;
  return Order.fromMap('395', {
    'customerName': 'Movlon aka',
    'customerPhone': '998911234567',
    'status': 'yetgazildi',
    'createdAt': DateTime(2026, 9, 23, 11, 1).millisecondsSinceEpoch,
    'deliveredAt': DateTime(2026, 9, 23, 11, 1).millisecondsSinceEpoch,
    'totalPrice': total,
    'discountAmount': discount,
    if (paid > 0)
      'payments': {
        'a': {'amount': paid, 'method': 'Naqd pul', 'at': at},
      },
    'items': items,
  });
}

void main() {
  test('qisqa nomli xizmatlar bitta qatorda', () {
    _show(
      'QISQA NOMLAR',
      Receipt.fromOrder(
        _order(
          total: 170000,
          discount: 10000,
          paid: 120000,
          {
            '1': {
              'productName': 'Gilam',
              'hajm': '2×3 m (6 m²)',
              'price': 60000
            },
            '2': {
              'productName': 'Gilam',
              'hajm': '1×4 m (4 m²)',
              'price': 40000
            },
            '3': {'productName': 'Yakandoz', 'hajm': '1 dona', 'price': 70000},
          },
        ),
        const ReceiptSettings(),
      ),
    );
  });

  test('uzun nomli xizmat o\'lchami pastki qatorga tushadi', () {
    _show(
      'UZUN NOM',
      Receipt.fromOrder(
        _order(
          total: 165600,
          paid: 165600,
          {
            '1': {
              'productName': 'Gilam 10.000',
              'hajm': '3.45×4.80 m (16.56 m²)',
              'price': 165600
            },
          },
        ),
        const ReceiptSettings(),
      ),
    );
  });

  test('tayyor, lekin hali topshirilmagan buyurtma', () {
    final at = DateTime(2026, 9, 29, 15, 40).millisecondsSinceEpoch;
    final order = Order.fromMap('402', {
      'customerName': 'Movlon aka',
      'customerPhone': '998911234567',
      'status': 'yuvishda',
      'createdAt': at,
      'totalPrice': 225600,
      'payments': {
        'a': {'amount': 100000, 'method': 'Naqd pul', 'at': at},
      },
      'items': {
        '1': {
          'productName': 'Gilam',
          'hajm': '3.45×4.80 m (16.56 m²)',
          'price': 165600,
          'status': 'tayyor',
        },
        '2': {
          'productName': 'Yakandoz',
          'hajm': 'Kichik',
          'price': 60000,
          'status': 'yuvilmoqda',
        },
      },
    });
    _show('TAYYOR QISMI', Receipt.fromOrder(order, const ReceiptSettings()));
  });

  test('mijoz ma\'lumoti yoqilgan holat', () {
    _show(
      'MIJOZ BILAN',
      Receipt.fromOrder(
        _order(
          total: 165600,
          paid: 100000,
          {
            '1': {
              'productName': 'Gilam 10.000',
              'hajm': '3.45×4.80 m (16.56 m²)',
              'price': 165600
            },
          },
        ),
        const ReceiptSettings(
          showCustomerName: true,
          showCustomerPhone: true,
          spaceBetweenItems: false,
        ),
      ),
    );
  });
}
