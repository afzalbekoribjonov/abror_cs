import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/utils/order_copy.dart';

Order _order({required List<Map<String, Object?>> items, double total = 0}) {
  return Order.fromMap('21', {
    'customerName': 'Mijoz',
    'customerPhone': '998901234567',
    'status': 'yuvishda',
    'createdAt': 1,
    'totalPrice': total,
    'items': {
      for (var i = 0; i < items.length; i++) '${i + 1}': items[i],
    },
  });
}

void main() {
  test('xizmat qo\'shilmagan', () {
    final text = orderClipboardText(_order(items: []));
    expect(text, '#21\nHozircha xizmat qo\'shilmadi');
  });

  test('to\'liq o\'lchangan buyurtma', () {
    final text = orderClipboardText(_order(
      total: 140600,
      items: [
        {
          'itemId': '21/1',
          'productName': 'Gilam',
          'hajm': '3.1\u00d72.6 m (8.06 m\u00b2)',
          'price': 80600,
        },
        {
          'itemId': '21/2',
          'productName': 'Yakandoz',
          'hajm': 'Kichik',
          'price': 60000,
        },
      ],
    ));
    expect(
      text,
      '#21\n'
      '21/1 Gilam (3.1x2.6) - 80 600\n'
      '21/2 Yakandoz (kichik) - 60 000\n'
      'Jami: 140 600',
    );
  });

  test('o\'lchanmagan xizmat bo\'lsa jami yozilmaydi', () {
    final text = orderClipboardText(_order(
      total: 80600,
      items: [
        {
          'itemId': '21/1',
          'productName': 'Gilam',
          'hajm': '3.1\u00d72.6 m (8.06 m\u00b2)',
          'price': 80600,
        },
        {'itemId': '21/2', 'productName': 'Palos', 'hajm': '', 'price': 0},
      ],
    ));
    expect(
      text,
      '#21\n'
      '21/1 Gilam (3.1x2.6) - 80 600\n'
      '21/2 Palos',
    );
    expect(text.contains('Jami'), isFalse);
  });
}
