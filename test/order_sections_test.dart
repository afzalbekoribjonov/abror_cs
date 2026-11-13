import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/item_status.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/work_section.dart';
import 'package:gilam_yuvish/screens/new_order/yangi_screen.dart';
import 'package:gilam_yuvish/utils/order_sections.dart';

final _at = DateTime(2026, 9, 25, 9, 0).millisecondsSinceEpoch;

/// `status` - xizmat holati, `delivered` - topshirilganmi,
/// `started` - yuvish boshlanganmi.
Map<String, Object?> _item(
  String name, {
  String status = 'yuvilmoqda',
  bool delivered = false,
  bool started = false,
  double price = 50000,
  String hajm = '2x3 m',
}) =>
    {
      'itemId': '1/$name',
      'productName': name,
      'hajm': hajm,
      'price': price,
      'status': status,
      if (started) 'washStartedAt': _at,
      if (delivered) 'deliveredAt': _at,
    };

Order _order(List<Map<String, Object?>> items, {String status = 'yuvishda'}) =>
    Order.fromMap('1', {
      'customerName': 'Mijoz',
      'customerPhone': '998901234567',
      'createdAt': _at,
      'status': status,
      'totalPrice':
          items.fold<double>(0, (sum, i) => sum + (i['price'] as double? ?? 0)),
      'items': {
        for (var i = 0; i < items.length; i++) '${i + 1}': items[i],
      },
    });

void main() {
  group('bo\'lim bo\'yicha ajratish', () {
    final order = _order([
      _item('A', status: 'yuvilmoqda', started: true),
      _item('B', status: 'yuvilmoqda'),
      _item('C', status: 'qadoqlashda'),
      _item('D', status: 'tayyor'),
    ]);

    test('yuvish bo\'limi faqat yuvishdagilarni ko\'radi', () {
      final split = splitItemsForSection(order, WorkSection.yuvish);
      expect(split.current.map((i) => i.productName), ['A', 'B']);
      expect(split.noteLabel, contains('1 ta xizmat qadoqlash bo\'limida'));
      expect(split.noteLabel, contains('1 ta xizmat yetgazishga tayyor'));
    });

    test('qadoqlash bo\'limi faqat qadoqlanadiganini ko\'radi', () {
      final split = splitItemsForSection(order, WorkSection.qadoqlash);
      expect(split.current.map((i) => i.productName), ['C']);
      expect(split.noteLabel, contains('2 ta xizmat yuvish bo\'limida'));
    });

    test('yetgazma bo\'limi faqat tayyorini ko\'radi', () {
      final split = splitItemsForSection(order, WorkSection.yetgazma);
      expect(split.current.map((i) => i.productName), ['D']);
    });

    test('bo\'lim berilmasa hech narsa yashirilmaydi', () {
      final split = splitItemsForSection(order, null);
      expect(split.current.length, 4);
      expect(split.filtered, isFalse);
      expect(split.hasNote, isFalse);
    });
  });

  group('olib kelish bosqichi', () {
    test('bosqich bo\'yicha ajratilmaydi - hammasi olib kelinadi', () {
      final order = _order(
        [_item('A'), _item('B', status: 'qadoqlashda')],
        status: 'olib_kelish',
      );
      final split = splitItemsForSection(order, WorkSection.yetgazma);
      expect(split.current.map((i) => i.productName), ['A', 'B']);
      expect(split.hasNote, isFalse);
    });

    test('qaytarilganda faqat qaytayotgan xizmatlar ko\'rinadi', () {
      // Bittasi mijozda qoldi, bittasi qayta yuvishga qaytdi.
      final order = _order(
        [
          _item('A', status: 'qayta_yuvildi'),
          _item('B', status: 'tayyor', delivered: true),
        ],
        status: 'olib_kelish',
      );
      final split = splitItemsForSection(order, WorkSection.yetgazma);
      expect(split.current.map((i) => i.productName), ['A']);
      expect(split.noteLabel, contains('1 tasi topshirilgan'));
    });
  });

  test('topshirilgan xizmat hech bir bo\'limda ko\'rinmaydi', () {
    final order = _order([
      _item('A', status: 'tayyor', delivered: true),
      _item('B', status: 'yuvilmoqda'),
    ]);
    final wash = splitItemsForSection(order, WorkSection.yuvish);
    expect(wash.current.map((i) => i.productName), ['B']);
    expect(wash.noteLabel, contains('1 tasi topshirilgan'));

    final delivery = splitItemsForSection(order, WorkSection.yetgazma);
    expect(delivery.current, isEmpty);
  });

  group('bo\'lib topshirish holati', () {
    test('bir qismi tayyor bo\'lsa "deyarli tayyor"ga tushadi', () {
      final order = _order([
        _item('A', status: 'tayyor'),
        _item('B', status: 'yuvilmoqda'),
      ]);
      expect(order.isPartlyReady, isTrue);
      expect(order.deliverableItems.length, 1);
    });

    test('tayyor qismi topshirilgach ro\'yxatdan chiqadi', () {
      final order = _order([
        _item('A', status: 'tayyor', delivered: true),
        _item('B', status: 'yuvilmoqda'),
      ]);
      expect(order.isPartlyReady, isFalse,
          reason: 'hozir topshiriladigan narsa qolmadi');
      expect(order.isPartlyDelivered, isTrue);
      expect(order.undeliveredItems.length, 1);
    });

    test('hammasi tayyor bo\'lsa sexda emas - "tayyor" ro\'yxatida', () {
      final order = _order(
        [_item('A', status: 'tayyor'), _item('B', status: 'tayyor')],
        status: 'yetgazishga_tayyor',
      );
      expect(order.isPartlyReady, isFalse);
      expect(order.deliverableItems.length, 2);
    });
  });

  group('"Yangi" bo\'limi ro\'yxati', () {
    Order at(int id, DateTime created, {String status = 'yuvishda'}) =>
        Order.fromMap('$id', {
          'customerPhone': '998901234567',
          'createdAt': created.millisecondsSinceEpoch,
          'status': status,
        });

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 9);
    final later = DateTime(now.year, now.month, now.day, 14);
    final yesterday = today.subtract(const Duration(days: 1));

    test('faqat bugun ochilganlari, eng so\'nggisi birinchi', () {
      final list = todaysOrders([
        at(1, today),
        at(2, yesterday),
        at(3, later),
      ]);
      expect(list.map((o) => o.id), [3, 1]);
    });

    test('bekor qilingan buyurtma ro\'yxatga kirmaydi', () {
      final list = todaysOrders([
        at(1, today),
        at(2, later, status: 'bekor_qilindi'),
      ]);
      expect(list.map((o) => o.id), [1]);
    });

    test('bugun buyurtma bo\'lmasa ro\'yxat bo\'sh', () {
      expect(todaysOrders([at(1, yesterday)]), isEmpty);
    });
  });

  group('xizmat holati nomi', () {
    test('yuvish bosqichi doim "Yuvishda" - o\'lchangan bo\'lsa ham', () {
      final order = _order([_item('A')]);
      expect(itemStatusLabel(order.items.single), 'Yuvishda');
    });

    test('eski "boshlangan" yozuv ham "Yuvishda"', () {
      final order = _order([_item('A', started: true)]);
      expect(itemStatusLabel(order.items.single), 'Yuvishda');
    });

    test('o\'lchanmagan xizmat ham "Yuvishda"', () {
      final order = _order([_item('A', hajm: '', price: 0)]);
      expect(itemStatusLabel(order.items.single), 'Yuvishda');
    });

    test('qayta yuvishdagi xizmat - "Qayta yuvishda"', () {
      final order = _order([_item('A', status: 'qayta_yuvildi')]);
      expect(itemStatusLabel(order.items.single), 'Qayta yuvishda');
    });

    test('topshirilgan xizmat - "Topshirilgan"', () {
      final order = _order([_item('A', status: 'tayyor', delivered: true)]);
      expect(itemStatusLabel(order.items.single), 'Topshirilgan');
    });
  });
}
