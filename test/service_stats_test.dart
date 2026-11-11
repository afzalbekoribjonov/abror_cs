import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/measure_unit.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/utils/dashboard_stats.dart';
import 'package:gilam_yuvish/utils/date_utils.dart';
import 'package:gilam_yuvish/utils/wash_stats.dart';

final _today = DateTime(2026, 11, 11);
int _at(int day, int hour) =>
    DateTime(2026, 11, day, hour).millisecondsSinceEpoch;

Map<String, Object?> _item(String name, String status,
        {double qty = 0, String unit = 'm2'}) =>
    {
      'productName': name,
      'status': status,
      'price': 10000,
      if (qty > 0) ...{'unit': unit, 'quantity': qty, 'hajm': '$qty'},
    };

Map<String, Object?> _move(String key, String to, int at) => {
      'type': 'item_status_changed',
      'toStatus': to,
      'itemKey': key,
      'at': at,
      'byEmployeeId': 'e1',
      'byName': 'Bobur',
    };

Order _order(
  int id, {
  required int createdAt,
  String status = 'yuvishda',
  String deliveryType = 'ozi_keldi',
  List<Map<String, Object?>> items = const [],
  List<Map<String, Object?>> history = const [],
}) =>
    Order.fromMap('$id', {
      'status': status,
      'deliveryType': deliveryType,
      'createdAt': createdAt,
      'items': {
        for (var i = 0; i < items.length; i++) '${i + 1}': items[i],
      },
      'history': {
        for (var i = 0; i < history.length; i++) 'h$i': history[i],
      },
    });

List<ServiceDayStats> _stats(List<Order> orders) {
  final start = startOfDay(_today);
  final end = endOfDay(_today);
  return serviceStatsOf(
    orders: orders,
    day: _today,
    washLog: workLogForRange(orders, start, end, stage: WorkStage.yuvildi),
    packLog: workLogForRange(orders, start, end, stage: WorkStage.qadoqlandi),
  );
}

void main() {
  test('o\'zi keltirilgan buyurtma bugun ham olingan, ham sexga kelgan', () {
    final s = _stats([
      _order(1, createdAt: _at(11, 9), items: [
        _item('Gilam', 'yuvilmoqda', qty: 6),
        _item('Gilam', 'yuvilmoqda', qty: 4.5),
      ], history: [
        {'type': 'order_created', 'toStatus': 'yuvishda', 'at': _at(11, 9)},
      ]),
    ]);
    expect(s, hasLength(1));
    expect(s.first.name, 'Gilam');
    expect(s.first.orders, 1);
    expect(s.first.orderedItems, 2);
    expect(s.first.arrived.itemCount, 2);
    expect(s.first.arrived.squareMeters, 10.5);
    expect(s.first.washed.isEmpty, isTrue);
  });

  test('olib kelinadigan buyurtma faqat qabul qilingan kuni sexga keladi', () {
    final orders = [
      // Kecha ochilgan, bugun olib kelingan.
      _order(2, createdAt: _at(10, 18), deliveryType: 'olib_kelish', items: [
        _item('Parda', 'yuvilmoqda', qty: 3, unit: 'kg'),
      ], history: [
        {'type': 'order_created', 'toStatus': 'olib_kelish', 'at': _at(10, 18)},
        {
          'type': 'status_changed',
          'fromStatus': 'olib_kelish',
          'toStatus': 'yuvishda',
          'at': _at(11, 10),
        },
      ]),
      // Bugun ochilgan, hali olib kelinmagan.
      _order(3,
          createdAt: _at(11, 11),
          status: 'olib_kelish',
          deliveryType: 'olib_kelish',
          items: [
            _item('Parda', 'yuvilmoqda'),
          ],
          history: [
            {
              'type': 'order_created',
              'toStatus': 'olib_kelish',
              'at': _at(11, 11)
            },
          ]),
    ];
    final parda = _stats(orders).single;
    expect(parda.orders, 1, reason: 'faqat bugun ochilgan #3');
    expect(parda.arrived.itemCount, 1, reason: 'faqat bugun olib kelingan #2');
    expect(parda.arrived.volumes.single.unit, MeasureUnit.kg);
  });

  test('yuvilgan va qadoqlangan hajm xizmat turi bo\'yicha jamlanadi', () {
    final s = _stats([
      _order(4, createdAt: _at(9, 9), items: [
        _item('Gilam', 'tayyor', qty: 12),
        _item('gilam ', 'qadoqlashda', qty: 8),
        _item('Ko\'rpa', 'qadoqlashda', qty: 2, unit: 'dona'),
      ], history: [
        _move('1', 'qadoqlashda', _at(11, 9)),
        _move('1', 'tayyor', _at(11, 12)),
        _move('2', 'qadoqlashda', _at(11, 10)),
        // Kechagi ish bugungi hisobga kirmaydi.
        _move('3', 'qadoqlashda', _at(10, 15)),
      ]),
    ]);
    final gilam = s.firstWhere((x) => x.name == 'Gilam');
    expect(gilam.washed.squareMeters, 20, reason: '"gilam " ham Gilam');
    expect(gilam.packaged.squareMeters, 12);
    expect(gilam.orders, 0, reason: 'buyurtma bugun ochilmagan');
    expect(s.any((x) => x.name == 'Ko\'rpa'), isFalse,
        reason: 'Ko\'rpada bugun hech qanday ish bo\'lmagan');
  });

  test('bekor qilingan buyurtma hisobga kirmaydi', () {
    final s = _stats([
      _order(5, createdAt: _at(11, 9), status: 'bekor_qilindi', items: [
        _item('Gilam', 'yuvilmoqda', qty: 6),
      ]),
    ]);
    expect(s, isEmpty);
  });

  test('eng faol xizmat birinchi turadi', () {
    final s = _stats([
      _order(6, createdAt: _at(11, 9), items: [_item('Palos', 'yuvilmoqda')]),
      _order(7, createdAt: _at(11, 9), items: [
        _item('Gilam', 'yuvilmoqda'),
        _item('Gilam', 'yuvilmoqda'),
      ]),
    ]);
    expect(s.map((x) => x.name), ['Gilam', 'Palos']);
  });
}
