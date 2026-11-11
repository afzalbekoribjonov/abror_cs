import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/employee.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/utils/dashboard_stats.dart';

final _now = DateTime(2026, 10, 12, 15);
int _t(int hour, [int day = 12]) =>
    DateTime(2026, 10, day, hour).millisecondsSinceEpoch;

Map<String, Object?> _item(
  String status, {
  double quantity = 0,
  String unit = 'm2',
  int? deliveredAt,
  String name = 'Gilam',
}) =>
    {
      'productName': name,
      'hajm': quantity > 0 ? '$quantity m²' : '',
      'price': quantity * 10000,
      'status': status,
      if (quantity > 0) 'unit': unit,
      if (quantity > 0) 'quantity': quantity,
      if (deliveredAt != null) 'deliveredAt': deliveredAt,
    };

Order _order(
  int id,
  String status, {
  List<Map<String, Object?>> items = const [],
  List<Map<String, Object?>> history = const [],
  int? deadline,
  double total = 0,
  int createdAt = 0,
}) =>
    Order.fromMap('$id', {
      'customerName': 'Mijoz $id',
      'customerPhone': '998901234567',
      'status': status,
      'createdAt': createdAt == 0 ? _t(9) : createdAt,
      'totalPrice': total,
      if (deadline != null) 'deadline': deadline,
      'items': {
        for (var i = 0; i < items.length; i++) '${i + 1}': items[i],
      },
      'history': {
        for (var i = 0; i < history.length; i++) 'h$i': history[i],
      },
    });

Map<String, Object?> _move(
        String itemKey, String from, String to, String by, int at) =>
    {
      'type': 'item_status_changed',
      'byEmployeeId': by,
      'byName': by == 'e1' ? 'Ali Valiyev' : 'Vali Aliyev',
      'at': at,
      'fromStatus': from,
      'toStatus': to,
      'itemKey': itemKey,
      'itemProductName': 'Gilam',
    };

void main() {
  group('ish jarayoni', () {
    test('bosqichlar va hajm to\'g\'ri ajratiladi', () {
      final orders = [
        _order(1, 'olib_kelish'),
        _order(2, 'yuvishda', items: [
          _item('yuvilmoqda', quantity: 6),
          _item('qadoqlashda', quantity: 4.5),
          _item('tayyor', quantity: 3),
        ]),
        _order(3, 'yuvishda', items: [
          _item('qayta_yuvildi', quantity: 2),
        ]),
        // Xizmati hali qo'shilmagan sexdagi buyurtma ham yuvish ishiga
        // kiradi - aks holda "yo'qolib" qolardi.
        _order(4, 'yuvishda'),
        _order(5, 'yetgazishga_tayyor', items: [_item('tayyor', quantity: 10)]),
        // Topshirilgan va bekor qilinganlar faol emas.
        _order(6, 'yetgazildi', items: [_item('tayyor', quantity: 8)]),
        _order(7, 'bekor_qilindi'),
      ];

      final p = pipelineOf(orders, _now);

      expect(p.active.map((o) => o.id), unorderedEquals([1, 2, 3, 4, 5]));
      expect(p.pickup.map((o) => o.id), [1]);
      expect(p.washing.map((o) => o.id), unorderedEquals([2, 3, 4]));
      expect(p.packaging.map((o) => o.id), [2]);
      expect(p.ready.map((o) => o.id), unorderedEquals([2, 5]));
      expect(p.rework.map((o) => o.id), [3]);

      // Yuvish bosqichida: 6 m² (yuvilmoqda) + 2 m² (qayta yuvilmoqda).
      expect(p.washingVolume.itemCount, 2);
      expect(p.washingVolume.squareMeters, 8);
      expect(p.packagingVolume.squareMeters, 4.5);
      expect(p.readyVolume.squareMeters, 13);
      expect(p.reworkVolume.itemCount, 1);
    });

    test('topshirilgan xizmat bosqichlarga kirmaydi', () {
      final p = pipelineOf([
        _order(1, 'yuvishda', items: [
          _item('tayyor', quantity: 5, deliveredAt: _t(10)),
          _item('yuvilmoqda', quantity: 2),
        ]),
      ], _now);
      expect(p.ready, isEmpty);
      expect(p.washingVolume.squareMeters, 2);
    });

    test('muddati o\'tgani - faqat kechagi va undan oldingi sana', () {
      final p = pipelineOf([
        _order(1, 'yuvishda', deadline: _t(9, 11)),
        _order(2, 'yuvishda', deadline: _t(9, 12)), // bugun - hali o'tmagan
        _order(3, 'yuvishda', deadline: _t(9, 14)),
        _order(4, 'yuvishda', deadline: _t(9, 10)),
      ], _now);
      // Eng eski muddat birinchi.
      expect(p.overdue.map((o) => o.id), [4, 1]);
    });

    test('hajm birliklar bo\'yicha alohida jamlanadi', () {
      final v = volumeOfItems([
        Order.fromMap('1', {
          'items': {
            '1': _item('yuvilmoqda', quantity: 6),
            '2': _item('yuvilmoqda', quantity: 3, unit: 'dona'),
            '3': _item('yuvilmoqda'),
          },
        }),
      ].first.items);
      expect(v.itemCount, 3);
      expect(v.squareMeters, 6);
      expect(v.label, '6 m² · 3 dona');
    });
  });

  group('haftalik dinamika', () {
    test('har kun alohida: yuvilgan m² va tushum', () {
      final orders = [
        Order.fromMap('1', {
          'status': 'yetgazildi',
          'items': {'1': _item('tayyor', quantity: 10)},
          'history': {
            'h': _move('1', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(10, 10)),
          },
          'payments': {
            'p': {'amount': 120000, 'method': 'Naqd pul', 'at': _t(15, 10)},
          },
        }),
        Order.fromMap('2', {
          'status': 'yuvishda',
          'items': {'1': _item('qadoqlashda', quantity: 6)},
          'history': {
            'h': _move('1', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(11)),
          },
          'payments': {
            'p': {'amount': 50000, 'method': 'Karta', 'at': _t(12)},
          },
        }),
      ];
      final trend = trendOf(orders, _now);
      expect(trend.length, 7);
      expect(trend.first.day, DateTime(2026, 10, 6));
      expect(trend.last.day, DateTime(2026, 10, 12));

      final oct10 = trend.firstWhere((d) => d.day.day == 10);
      expect(oct10.washed.squareMeters, 10);
      expect(oct10.income, 120000);

      final today = trend.last;
      expect(today.washed.squareMeters, 6);
      expect(today.income, 50000);
    });

    test('ixcham yozuvlar', () {
      expect(compactSom(1250000), '1.3 mln');
      expect(compactSom(12500000), '13 mln');
      expect(compactSom(850000), '850 ming');
      expect(compactSom(700), '700');
      expect(compactQuantity(38), '38');
      expect(compactQuantity(38.25), '38.3');
      expect(weekdayShort(DateTime(2026, 10, 12)), 'Du');
      expect(weekdayShort(DateTime(2026, 10, 18)), 'Ya');
    });
  });

  group('kunlik ish', () {
    test('xodimlar bo\'yicha hajm va ish turi', () {
      final orders = [
        _order(1, 'yuvishda', items: [
          _item('qadoqlashda', quantity: 6),
          _item('tayyor', quantity: 4),
        ], history: [
          _move('1', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(10)),
          _move('2', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(11)),
          _move('2', 'qadoqlashda', 'tayyor', 'e2', _t(12)),
        ]),
        // Kecha yuvilgani bugungi hisobga kirmaydi.
        _order(2, 'yuvishda', items: [
          _item('qadoqlashda', quantity: 9)
        ], history: [
          _move('1', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(10, 11))
        ]),
      ];
      final employees = [
        Employee.fromMap('e1', {'firstName': 'Ali', 'lastName': 'Valiyev'}),
        Employee.fromMap('e2', {'firstName': 'Vali', 'lastName': 'Aliyev'}),
      ];

      final day = dashboardDayOf(
        orders: orders,
        expenses: const [],
        employees: employees,
        day: _now,
      );

      expect(day.washed.squareMeters, 10);
      expect(day.packaged.squareMeters, 4);

      final e1 = day.employees.firstWhere((w) => w.id == 'e1');
      final e2 = day.employees.firstWhere((w) => w.id == 'e2');
      expect(e1.name, 'Ali Valiyev');
      expect(e1.washed.squareMeters, 10);
      expect(e1.packLog, isEmpty);
      expect(e2.packaged.squareMeters, 4);
      // Ko'proq yuvgan xodim birinchi.
      expect(day.employees.first.id, 'e1');
    });

    test('qayta yuvishga qaytarish har safar alohida sanaladi', () {
      final order = _order(1, 'yuvishda', items: [
        _item('qayta_yuvildi', quantity: 6),
      ], history: [
        _move('1', 'qadoqlashda', 'qayta_yuvildi', 'e2', _t(10)),
        _move('1', 'qayta_yuvildi', 'qadoqlashda', 'e1', _t(11)),
        _move('1', 'qadoqlashda', 'qayta_yuvildi', 'e2', _t(12)),
        _move('1', 'qadoqlashda', 'qayta_yuvildi', 'e2', _t(12, 11)),
      ]);
      final log = reworkLogForRange(
          [order], DateTime(2026, 10, 12), DateTime(2026, 10, 12, 23, 59));
      expect(log.length, 2);
      // Eng so'nggisi birinchi.
      expect(log.first.at, _t(12));
    });
  });
}
