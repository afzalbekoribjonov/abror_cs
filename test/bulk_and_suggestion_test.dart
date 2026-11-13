import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/utils/bulk_items.dart';
import 'package:gilam_yuvish/utils/driver_assignment.dart';
import 'package:gilam_yuvish/utils/driver_suggestion.dart';

Map<String, Object?> _item(
  String status, {
  String hajm = '6 m²',
  int? washStartedAt = 1,
  bool delivered = false,
}) =>
    {
      'productName': 'Gilam',
      'hajm': hajm,
      'price': hajm.isEmpty ? 0 : 60000,
      'status': status,
      if (washStartedAt != null) 'washStartedAt': washStartedAt,
      if (delivered) 'deliveredAt': 1,
    };

Order _order(
  int id,
  String status, {
  List<Map<String, Object?>> items = const [],
  String phone = '998900000000',
  String pickupDriver = '',
  String deliveryDriver = '',
  double? lat,
  double? lng,
  int createdAt = 0,
}) =>
    Order.fromMap('$id', {
      'customerName': 'Mijoz $id',
      'customerPhone': phone,
      'status': status,
      'deliveryType': 'olib_kelish',
      'createdAt': createdAt,
      if (pickupDriver.isNotEmpty) 'pickupDriverId': pickupDriver,
      if (deliveryDriver.isNotEmpty) 'deliveryDriverId': deliveryDriver,
      if (lat != null) 'pickupLat': lat,
      if (lng != null) 'pickupLng': lng,
      'items': {
        for (var i = 0; i < items.length; i++) '${i + 1}': items[i],
      },
    });

void main() {
  group('ommaviy belgilash', () {
    final order = _order(1, 'yuvishda', items: [
      _item('yuvilmoqda'), // 1 - o'lchangan
      _item('yuvilmoqda', washStartedAt: null), // 2 - eski "boshlanmagan" yozuv
      _item('yuvilmoqda', hajm: ''), // 3 - o'lchanmagan
      _item('qayta_yuvildi', washStartedAt: null), // 4 - qayta yuvish
      _item('qadoqlashda'), // 5
      _item('tayyor', delivered: true), // 6
    ]);

    test('yuvishdan faqat ishi boshlangan va o\'lchangani o\'tadi', () {
      expect(
        [
          for (final i in order.items)
            if (canBulkMarkWashed(order, i)) i.key,
        ],
        ['1', '2', '4'],
      );
    });

    test('qadoqlashdan faqat qadoqlashdagisi', () {
      expect(
        [
          for (final i in order.items)
            if (canBulkToReady(order, i)) i.key,
        ],
        ['5'],
      );
    });

    test('tanlovda faqat hali ham mos kelganlari qoladi', () {
      final groups = bulkSelection(
        [order],
        {'1/1', '1/2', '1/4', '9/1'},
        canBulkMarkWashed,
      );
      expect(groups, hasLength(1));
      expect(groups.single.items.map((i) => i.key), ['1', '2', '4']);
    });

    test('olib kelinayotgan buyurtma belgilanmaydi', () {
      final pickup = _order(2, 'olib_kelish', items: [_item('yuvilmoqda')]);
      expect(canBulkMarkWashed(pickup, pickup.items.single), isFalse);
    });
  });

  group('dastavchi tavsiyasi', () {
    const drivers = ['d1', 'd2', 'd3'];

    test('shu mijozning boshqa buyurtmasi kimda bo\'lsa - o\'sha', () {
      final active = [
        _order(1, 'yetgazishga_tayyor',
            phone: '998901111111',
            deliveryDriver: 'd2',
            items: [_item('tayyor')]),
      ];
      final s = suggestDriver(
        driverIds: drivers,
        stage: DriverStage.pickup,
        activeOrders: active,
        customerPhone: '998901111111',
      );
      expect(s?.driverId, 'd2');
      expect(s?.reason, SuggestionReason.sameCustomer);
    });

    test('yaqin atrofda ishi bor dastavchi', () {
      final active = [
        _order(1, 'olib_kelish',
            phone: '998902222222', pickupDriver: 'd1', lat: 40.0, lng: 71.0),
        _order(2, 'olib_kelish',
            phone: '998903333333', pickupDriver: 'd3', lat: 40.471, lng: 71.72),
      ];
      final s = suggestDriver(
        driverIds: drivers,
        stage: DriverStage.pickup,
        activeOrders: active,
        location: (lat: 40.4705, lng: 71.7205),
      );
      expect(s?.driverId, 'd3');
      expect(s?.reason, SuggestionReason.nearby);
      expect(s!.distanceKm, lessThan(0.5));
    });

    test('yetkazishda - olib kelgan dastavchi', () {
      final target = _order(5, 'yetgazishga_tayyor',
          pickupDriver: 'd3', items: [_item('tayyor')]);
      final s = suggestDriver(
        driverIds: drivers,
        stage: DriverStage.delivery,
        activeOrders: [target],
        targets: [target],
      );
      expect(s?.driverId, 'd3');
      expect(s?.reason, SuggestionReason.pickedUp);
    });

    test('mijozga oxirgi marta borgan dastavchi', () {
      final history = [
        _order(1, 'yetgazildi',
            phone: '998904444444', deliveryDriver: 'd1', createdAt: 10),
        _order(2, 'yetgazildi',
            phone: '998904444444', deliveryDriver: 'd2', createdAt: 20),
      ];
      final s = suggestDriver(
        driverIds: drivers,
        stage: DriverStage.pickup,
        activeOrders: const [],
        customerPhone: '998904444444',
        customerHistory: history,
      );
      expect(s?.driverId, 'd2');
      expect(s?.reason, SuggestionReason.visitedBefore);
    });

    test('yuklamasi aniq kam bo\'lgani; teng bo\'lsa tavsiya yo\'q', () {
      final busy = [
        _order(1, 'olib_kelish', phone: '1', pickupDriver: 'd1'),
        _order(2, 'olib_kelish', phone: '2', pickupDriver: 'd2'),
      ];
      final s = suggestDriver(
        driverIds: drivers,
        stage: DriverStage.pickup,
        activeOrders: busy,
      );
      expect(s?.driverId, 'd3');
      expect(s?.reason, SuggestionReason.leastLoaded);

      expect(
        suggestDriver(
          driverIds: drivers,
          stage: DriverStage.pickup,
          activeOrders: const [],
        ),
        isNull,
      );
    });

    test('faqat dastavchilar ro\'yxatidagilar tavsiya qilinadi', () {
      final active = [
        _order(1, 'olib_kelish', phone: '998905555555', pickupDriver: 'x9'),
      ];
      final s = suggestDriver(
        driverIds: const ['d1'],
        stage: DriverStage.pickup,
        activeOrders: active,
        customerPhone: '998905555555',
      );
      expect(s, isNull);
    });
  });
}
