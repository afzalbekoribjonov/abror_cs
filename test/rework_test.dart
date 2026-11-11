import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/utils/date_utils.dart';
import 'package:gilam_yuvish/utils/wash_stats.dart';

final _yesterday = DateTime(2026, 9, 24, 10, 0);
final _today = DateTime(2026, 9, 25, 10, 0);

Map<String, Object?> _move(
  String itemKey,
  String from,
  String to,
  DateTime at, {
  String by = 'e1',
}) =>
    {
      'type': 'item_status_changed',
      'byEmployeeId': by,
      'byName': 'Xodim',
      'at': at.millisecondsSinceEpoch,
      'fromStatus': from,
      'toStatus': to,
      'itemKey': itemKey,
      'itemProductName': 'Gilam',
    };

Order _order(
  List<Map<String, Object?>> items,
  List<Map<String, Object?>> history, {
  String status = 'yuvishda',
}) =>
    Order.fromMap('1', {
      'customerName': 'Mijoz',
      'customerPhone': '998901234567',
      'createdAt': _yesterday.millisecondsSinceEpoch,
      'status': status,
      'totalPrice': 100000,
      'items': {
        for (var i = 0; i < items.length; i++) '${i + 1}': items[i],
      },
      'history': {
        for (var i = 0; i < history.length; i++) 'h$i': history[i],
      },
    });

Map<String, Object?> _item(
  String name, {
  String status = 'yuvilmoqda',
  double quantity = 6,
  String unit = 'm2',
  int reworkCount = 0,
  bool delivered = false,
}) =>
    {
      'productName': name,
      'hajm': '2x3 m',
      'price': 50000,
      'status': status,
      'unit': unit,
      'quantity': quantity,
      if (reworkCount > 0) 'reworkCount': reworkCount,
      if (delivered) 'deliveredAt': _yesterday.millisecondsSinceEpoch,
    };

List<WorkLogEntry> _washedOn(Order order, DateTime day) => workLogForRange(
      [order],
      startOfDay(day),
      endOfDay(day),
      stage: WorkStage.yuvildi,
    );

void main() {
  group('qayta yuvish hajmga qo\'shilmaydi', () {
    test('bir xizmat bir kunda ikki marta yuvilsa - bir marta sanaladi', () {
      final order = _order(
        [_item('Gilam', status: 'qadoqlashda')],
        [
          _move('1', 'yuvilmoqda', 'qadoqlashda', _today),
          // Qadoqlashdan qaytarildi va qaytadan yuvildi.
          _move('1', 'qadoqlashda', 'qayta_yuvildi', _today),
          _move('1', 'qayta_yuvildi', 'qadoqlashda', _today),
        ],
      );
      final entries = _washedOn(order, _today);
      expect(entries.length, 1);
      expect(aggregateWorkLog(entries).volumes.single.quantity, 6);
    });

    test('kecha yuvilib bugun qayta yuvilsa - bugun hech narsa qo\'shilmaydi',
        () {
      final order = _order(
        [_item('Gilam', status: 'qadoqlashda', reworkCount: 1)],
        [
          _move('1', 'yuvilmoqda', 'qadoqlashda', _yesterday),
          _move('1', 'qayta_yuvildi', 'qadoqlashda', _today),
        ],
      );
      expect(_washedOn(order, _today), isEmpty,
          reason: 'qayta ish yangi hajm emas');
      expect(_washedOn(order, _yesterday).length, 1,
          reason: 'kechagi hisob o\'zgarmaydi');
    });

    test('qadoqlash ham bir marta sanaladi', () {
      final order = _order(
        [_item('Gilam', status: 'tayyor')],
        [
          _move('1', 'qadoqlashda', 'tayyor', _yesterday),
          _move('1', 'qadoqlashda', 'tayyor', _today),
        ],
      );
      final today = workLogForRange(
        [order],
        startOfDay(_today),
        endOfDay(_today),
        stage: WorkStage.qadoqlandi,
      );
      expect(today, isEmpty);
    });

    test('har bir xizmat o\'zicha sanaladi', () {
      final order = _order(
        [
          _item('Gilam', status: 'qadoqlashda'),
          _item('Gilam', status: 'qadoqlashda', quantity: 4),
        ],
        [
          _move('1', 'yuvilmoqda', 'qadoqlashda', _today),
          _move('2', 'yuvilmoqda', 'qadoqlashda', _today),
          _move('1', 'qayta_yuvildi', 'qadoqlashda', _today),
        ],
      );
      final entries = _washedOn(order, _today);
      expect(entries.length, 2);
      expect(aggregateWorkLog(entries).volumes.single.quantity, 10);
    });
  });

  group('xizmat turi bo\'yicha jamlash', () {
    test('turlar soni bo\'yicha tartiblanadi', () {
      final order = _order(
        [
          _item('Gilam', status: 'qadoqlashda'),
          _item('Yakandoz', status: 'qadoqlashda', quantity: 1, unit: 'dona'),
          _item('Gilam', status: 'qadoqlashda', quantity: 4),
        ],
        [
          _move('1', 'yuvilmoqda', 'qadoqlashda', _today),
          _move('2', 'yuvilmoqda', 'qadoqlashda', _today),
          _move('3', 'yuvilmoqda', 'qadoqlashda', _today),
        ],
      );
      final products = aggregateByProduct(_washedOn(order, _today));

      expect(products.length, 2);
      expect(products.first.productName, 'Gilam');
      expect(products.first.itemCount, 2);
      expect(products.first.volumeLabel, '10 m²');
      expect(products.last.productName, 'Yakandoz');
      expect(products.last.volumeLabel, '1 dona');
    });

    test('ishi bo\'lmagan tur umuman qaytarilmaydi', () {
      expect(aggregateByProduct(const []), isEmpty);
    });

    test('o\'lchanmagan xizmat sanoqqa kiradi, hajmga kirmaydi', () {
      final order = _order(
        [_item('Palos', status: 'qadoqlashda', quantity: 0, unit: '')],
        [_move('1', 'yuvilmoqda', 'qadoqlashda', _today)],
      );
      final products = aggregateByProduct(_washedOn(order, _today));
      expect(products.single.itemCount, 1);
      expect(products.single.unmeasuredItems, 1);
      expect(products.single.volumeLabel, isEmpty);
    });
  });

  group('qaytarilgan buyurtma holati', () {
    test('qaytarilgan xizmat topshirilgan hisoblanmaydi', () {
      // Qaytarishdan keyingi holat: xizmat qayta yuvishda, topshirilgan
      // belgisi olib tashlangan.
      final order = _order(
        [_item('Gilam', status: 'qayta_yuvildi', reworkCount: 1)],
        [],
      );
      final item = order.items.single;
      expect(item.isDelivered, isFalse);
      expect(item.isRework, isTrue);
      expect(order.undeliveredItems.length, 1);
      expect(order.deliverableItems, isEmpty);
    });

    test('qaytarilgan buyurtma belgisi', () {
      final order = Order.fromMap('1', {
        'customerPhone': '998901234567',
        'createdAt': _yesterday.millisecondsSinceEpoch,
        'status': 'olib_kelish',
        'returnedAt': _today.millisecondsSinceEpoch,
        'returnReason': 'Dog\' qolgan',
        'returnCount': 1,
      });
      expect(order.wasReturned, isTrue);
      expect(order.isReturnPickup, isTrue,
          reason: 'dastavchik borib olib kelishi kerak');
      expect(order.returnReason, 'Dog\' qolgan');
    });

    test('sexga kirgach "olib kelish" belgisi o\'chadi', () {
      final order = Order.fromMap('1', {
        'customerPhone': '998901234567',
        'createdAt': _yesterday.millisecondsSinceEpoch,
        'status': 'yuvishda',
        'returnedAt': _today.millisecondsSinceEpoch,
        'returnCount': 1,
      });
      expect(order.wasReturned, isTrue);
      expect(order.isReturnPickup, isFalse);
    });

    test('bir qismi qaytsa, qolgani mijozda qoladi', () {
      final order = _order(
        [
          _item('Gilam', status: 'qayta_yuvildi', reworkCount: 1),
          _item('Gilam', status: 'tayyor', delivered: true),
        ],
        [],
      );
      expect(order.undeliveredItems.length, 1);
      expect(order.deliveredItemCount, 1);
      expect(order.isPartlyDelivered, isTrue);
    });
  });
}
