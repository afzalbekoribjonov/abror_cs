import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/employee.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/utils/dispatcher_stats.dart';
import 'package:gilam_yuvish/utils/warehouse.dart';

final _now = DateTime(2026, 10, 6, 15, 0);
int _daysAgo(int days) =>
    DateTime(2026, 10, 6 - days, 12).millisecondsSinceEpoch;

Order _order(
  int id, {
  String status = 'yetgazishga_tayyor',
  int? deadlineDaysAgo,
  int? readyDaysAgo,
  int createdDaysAgo = 30,
}) =>
    Order.fromMap('$id', {
      'customerPhone': '998901234567',
      'status': status,
      'createdAt': _daysAgo(createdDaysAgo),
      if (deadlineDaysAgo != null) 'deadline': _daysAgo(deadlineDaysAgo),
      if (readyDaysAgo != null) 'readyAt': _daysAgo(readyDaysAgo),
    });

void main() {
  group('omborxonaga o\'tish qoidasi', () {
    test('11 kun kutgan tayyor buyurtma o\'tadi', () {
      final order = _order(1, readyDaysAgo: 11);
      expect(waitingDays(order, _now), 11);
      expect(shouldMoveToWarehouse(order, _now), isTrue);
    });

    test('roppa-rosa 10 kun kutgani hali o\'tmaydi', () {
      expect(shouldMoveToWarehouse(_order(1, readyDaysAgo: 10), _now), isFalse);
    });

    test('topshirish sanasi hali kelmagan bo\'lsa o\'tmaydi', () {
      // Uzoq oldin tayyor bo'lgan, lekin mijoz kelajakdagi sanaga
      // kelishgan.
      final order = _order(1, readyDaysAgo: 20, deadlineDaysAgo: -3);
      expect(waitingDays(order, _now), 0);
      expect(shouldMoveToWarehouse(order, _now), isFalse);
    });

    test('kech tayyor bo\'lgan buyurtma darhol omborga ketmaydi', () {
      // Muddat 15 kun oldin o'tgan, lekin sex 3 kun oldin tugatgan -
      // bu bizning kechikishimiz, hisob tayyor bo'lgan kundan.
      final order = _order(1, deadlineDaysAgo: 15, readyDaysAgo: 3);
      expect(waitingDays(order, _now), 3);
      expect(shouldMoveToWarehouse(order, _now), isFalse);
    });

    test('muddatdan 12 kun o\'tib olib ketilmagani o\'tadi', () {
      final order = _order(1, deadlineDaysAgo: 12, readyDaysAgo: 20);
      expect(waitingDays(order, _now), 12);
      expect(shouldMoveToWarehouse(order, _now), isTrue);
    });

    test('muddat ham, tayyor sanasi ham bo\'lmasa yaratilgan kundan', () {
      final order = _order(1, createdDaysAgo: 14);
      expect(waitingDays(order, _now), 14);
    });

    test('faqat "Tayyor" holatidagisi o\'tadi', () {
      for (final status in [
        'yuvishda',
        'olib_kelish',
        'yetgazildi',
        'omborxona',
        'bekor_qilindi',
      ]) {
        final order = _order(1, status: status, readyDaysAgo: 40);
        expect(shouldMoveToWarehouse(order, _now), isFalse, reason: status);
      }
    });

    test('nomzodlar ro\'yxati', () {
      final list = warehouseCandidates([
        _order(1, readyDaysAgo: 30),
        _order(2, readyDaysAgo: 2),
        _order(3, status: 'yuvishda', readyDaysAgo: 30),
      ], _now);
      expect(list.map((o) => o.id), [1]);
    });
  });

  group('omborxonadagi buyurtma', () {
    test('holati va topshirishga tayyorligi', () {
      final order = _order(1, status: 'omborxona');
      expect(order.isInWarehouse, isTrue);
      expect(order.isReadyToHandOver, isTrue,
          reason: 'omborxonadan ham topshiriladi');
      expect(order.status.label, 'Omborxonada');
    });

    test('oddiy tayyor buyurtma ham topshirishga tayyor', () {
      expect(_order(1).isReadyToHandOver, isTrue);
      expect(_order(1, status: 'yuvishda').isReadyToHandOver, isFalse);
    });
  });

  group('qidiruv qamrovi', () {
    final orders = [
      _order(1),
      _order(2, status: 'omborxona'),
    ];

    test('boshqa bo\'limda ID bo\'yicha omborxonadagi chiqmaydi', () {
      final result =
          scopeSearchResults(orders, warehouseOnly: false, byId: true);
      expect(result.map((o) => o.id), [1]);
    });

    test('boshqa bo\'limda telefon bo\'yicha omborxonadagi ham chiqadi', () {
      final result =
          scopeSearchResults(orders, warehouseOnly: false, byId: false);
      expect(result.map((o) => o.id), [1, 2]);
    });

    test('omborxona bo\'limida faqat omborxonadagilar', () {
      for (final byId in [true, false]) {
        final result =
            scopeSearchResults(orders, warehouseOnly: true, byId: byId);
        expect(result.map((o) => o.id), [2]);
      }
    });
  });

  group('dispetcherlar', () {
    final start = DateTime(2026, 10, 6);
    final end = DateTime(2026, 10, 6, 23, 59, 59);

    Employee emp(String id, String name,
            {List<String> sections = const ['yangi'], bool active = true}) =>
        Employee.fromMap(id, {
          'firstName': name,
          'lastName': '',
          'phone': '998900000000',
          'active': active,
          'sections': {for (final s in sections) s: true},
        });

    Order created(int id, String by,
            {int day = 6, double price = 100000, String status = 'yuvishda'}) =>
        Order.fromMap('$id', {
          'customerPhone': '998901234567',
          'status': status,
          'createdAt': DateTime(2026, 10, day, 10).millisecondsSinceEpoch,
          'createdBy': by,
          'createdByName': 'Admin',
          'totalPrice': price,
        });

    test('har bir xodim o\'z buyurtmalari bilan, ko\'pi birinchi', () {
      final stats = dispatcherStats(
        orders: [created(1, 'a'), created(2, 'b'), created(3, 'b')],
        employees: [emp('a', 'Ali'), emp('b', 'Bobur')],
        start: start,
        end: end,
      );
      expect(stats.map((s) => s.name), ['Bobur', 'Ali']);
      expect(stats.first.count, 2);
    });

    test('bugun buyurtma ochmagan dispetcher ham 0 bilan ko\'rinadi', () {
      final stats = dispatcherStats(
        orders: const [],
        employees: [emp('a', 'Ali')],
        start: start,
        end: end,
      );
      expect(stats.single.count, 0);
    });

    test('"Yangi" vakolati yo\'q xodim ro\'yxatga kirmaydi', () {
      final stats = dispatcherStats(
        orders: const [],
        employees: [
          emp('a', 'Ali', sections: ['yuvish'])
        ],
        start: start,
        end: end,
      );
      expect(stats, isEmpty);
    });

    test('nofaol xodim faqat buyurtmasi bo\'lsa chiqadi', () {
      final idle = dispatcherStats(
        orders: const [],
        employees: [emp('a', 'Ali', active: false)],
        start: start,
        end: end,
      );
      expect(idle, isEmpty);

      final busy = dispatcherStats(
        orders: [created(1, 'a')],
        employees: [emp('a', 'Ali', active: false)],
        start: start,
        end: end,
      );
      expect(busy.single.count, 1);
    });

    test('boshqaruvchi ochgan buyurtma ham hisobdan tushmaydi', () {
      final stats = dispatcherStats(
        orders: [created(1, 'admin-uid'), created(2, 'a')],
        employees: [emp('a', 'Ali')],
        start: start,
        end: end,
      );
      final total = stats.fold<int>(0, (sum, s) => sum + s.count);
      expect(total, 2, reason: 'jami son ro\'yxat yig\'indisiga teng');
      expect(stats.any((s) => !s.isEmployee && s.name == 'Admin'), isTrue);
    });

    test('davrdan tashqaridagi buyurtma sanalmaydi', () {
      final stats = dispatcherStats(
        orders: [created(1, 'a', day: 5), created(2, 'a')],
        employees: [emp('a', 'Ali')],
        start: start,
        end: end,
      );
      expect(stats.single.count, 1);
    });

    test('bekor qilingani sanaladi, lekin summaga kirmaydi', () {
      final stats = dispatcherStats(
        orders: [
          created(1, 'a', price: 100000),
          created(2, 'a', price: 50000, status: 'bekor_qilindi'),
        ],
        employees: [emp('a', 'Ali')],
        start: start,
        end: end,
      );
      final s = stats.single;
      expect(s.count, 2);
      expect(s.cancelledCount, 1);
      expect(s.totalPrice, 100000);
    });
  });
}
