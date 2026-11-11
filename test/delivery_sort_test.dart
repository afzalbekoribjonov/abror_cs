import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/utils/delivery_sort.dart';

Order _order(
  int id, {
  required int createdDay,
  int? deadlineDay,
  double price = 100000,
  double? lat,
  double? lng,
}) =>
    Order.fromMap('$id', {
      'customerName': 'Mijoz $id',
      'customerPhone': '998901234567',
      'createdAt': DateTime(2026, 9, createdDay).millisecondsSinceEpoch,
      if (deadlineDay != null)
        'deadline': DateTime(2026, 9, deadlineDay).millisecondsSinceEpoch,
      'status': 'yetgazishga_tayyor',
      'totalPrice': price,
      if (lat != null) 'pickupLat': lat,
      if (lng != null) 'pickupLng': lng,
    });

List<int> _ids(List<Order> orders) => orders.map((o) => o.id).toList();

void main() {
  group('masofa hisobi', () {
    test('bir xil nuqtada masofa nol', () {
      expect(distanceKmBetween(41.3, 69.24, 41.3, 69.24), closeTo(0, 0.001));
    });

    test('Toshkent - Samarqand taxminan 270 km', () {
      final km = distanceKmBetween(41.2995, 69.2401, 39.6270, 66.9750);
      expect(km, closeTo(270, 15));
    });

    test('manzili saqlanmagan buyurtmaga masofa yo\'q', () {
      final order = _order(1, createdDay: 1);
      expect(distanceToOrder(order, 41.3, 69.24), isNull);
    });

    test('masofa o\'qiladigan ko\'rinishda yoziladi', () {
      expect(formatDistance(0.4), '400 m');
      expect(formatDistance(2.94), '2.9 km');
      expect(formatDistance(18.4), '18 km');
    });
  });

  group('tartiblash', () {
    final orders = [
      _order(1, createdDay: 10, deadlineDay: 20, price: 300000),
      _order(2, createdDay: 5, deadlineDay: 15, price: 100000),
      _order(3, createdDay: 15, price: 200000),
    ];

    test('"Barchasi" tartibni o\'zgartirmaydi', () {
      expect(_ids(sortOrders(orders, DeliverySort.none)), [1, 2, 3]);
    });

    test('sana - eng uzoq kutgani birinchi', () {
      expect(_ids(sortOrders(orders, DeliverySort.created)), [2, 1, 3]);
    });

    test('topshirish kuni - eng yaqini birinchi, muddatsizlari oxirida', () {
      expect(_ids(sortOrders(orders, DeliverySort.deadline)), [2, 1, 3]);
    });

    test('arzon va qimmat', () {
      expect(_ids(sortOrders(orders, DeliverySort.cheapest)), [2, 3, 1]);
      expect(_ids(sortOrders(orders, DeliverySort.expensive)), [1, 3, 2]);
    });

    test('masofa - yaqini birinchi, manzilsizlari oxirida', () {
      final sorted = sortOrders(
        orders,
        DeliverySort.distance,
        distances: {1: 8.2, 2: 1.4},
      );
      expect(_ids(sorted), [2, 1, 3]);
    });

    test('kirish ro\'yxati o\'zgarmaydi', () {
      sortOrders(orders, DeliverySort.expensive);
      expect(_ids(orders), [1, 2, 3]);
    });
  });
}
