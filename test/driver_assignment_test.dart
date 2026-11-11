import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/staff_access.dart';
import 'package:gilam_yuvish/utils/driver_assignment.dart';

Order _order(
  int id,
  String status, {
  String deliveryType = 'olib_kelish',
  String pickupDriver = '',
  String deliveryDriver = '',
  String? deliveredBy,
  int? deadline,
  List<String> itemStatuses = const [],
}) =>
    Order.fromMap('$id', {
      'customerName': 'Mijoz $id',
      'status': status,
      'deliveryType': deliveryType,
      if (pickupDriver.isNotEmpty) 'pickupDriverId': pickupDriver,
      if (deliveryDriver.isNotEmpty) 'deliveryDriverId': deliveryDriver,
      if (deadline != null) 'deadline': deadline,
      'items': {
        for (var i = 0; i < itemStatuses.length; i++)
          '${i + 1}': {
            'productName': 'Gilam',
            'hajm': '6 m²',
            'price': 60000,
            'status': itemStatuses[i],
            if (deliveredBy != null) 'deliveredAt': 1,
            if (deliveredBy != null) 'deliveredBy': deliveredBy,
          },
      },
    });

StaffAccess _access(List<String> sections) => StaffAccess.fromKeys(sections);

void main() {
  final driver = _access(['yetgazma']);

  group('dastavchi ko\'rinishi', () {
    test('olib kelish - faqat o\'ziga biriktirilgani', () {
      final mine = _order(1, 'olib_kelish', pickupDriver: 'd1');
      final other = _order(2, 'olib_kelish', pickupDriver: 'd2');
      final free = _order(3, 'olib_kelish');
      expect(driverCanSee(mine, 'd1'), isTrue);
      expect(driverCanSee(other, 'd1'), isFalse);
      expect(driverCanSee(free, 'd1'), isFalse);
    });

    test('tayyor - faqat o\'ziga biriktirilgani', () {
      final mine = _order(1, 'yetgazishga_tayyor',
          deliveryDriver: 'd1', itemStatuses: ['tayyor']);
      final free = _order(2, 'yetgazishga_tayyor', itemStatuses: ['tayyor']);
      expect(driverCanSee(mine, 'd1'), isTrue);
      expect(driverCanSee(mine, 'd2'), isFalse);
      expect(driverCanSee(free, 'd1'), isFalse);
    });

    test('o\'zi kelgan mijozning biriktirilmagan buyurtmasi hammaga', () {
      final walkIn = _order(1, 'yetgazishga_tayyor',
          deliveryType: 'ozi_keldi', itemStatuses: ['tayyor']);
      expect(driverCanSee(walkIn, 'd1'), isTrue);
      final assigned = _order(2, 'yetgazishga_tayyor',
          deliveryType: 'ozi_keldi',
          deliveryDriver: 'd2',
          itemStatuses: ['tayyor']);
      expect(driverCanSee(assigned, 'd1'), isFalse);
    });

    test('topshirilgan - o\'zi topshirgani yoki o\'ziga biriktirilgani', () {
      final byMe =
          _order(1, 'yetgazildi', deliveredBy: 'd1', itemStatuses: ['tayyor']);
      final mine = _order(2, 'yetgazildi',
          deliveryDriver: 'd1', deliveredBy: 'd2', itemStatuses: ['tayyor']);
      final others =
          _order(3, 'yetgazildi', deliveredBy: 'd2', itemStatuses: ['tayyor']);
      expect(driverCanSee(byMe, 'd1'), isTrue);
      expect(driverCanSee(mine, 'd1'), isTrue);
      expect(driverCanSee(others, 'd1'), isFalse);
    });

    test('foydalanuvchi ID bo\'sh bo\'lsa hech narsa ko\'rinmaydi', () {
      expect(driverCanSee(_order(1, 'olib_kelish'), ''), isFalse);
    });
  });

  test('boshqaruvchi va nazoratchi hammasini ko\'radi', () {
    final orders = [
      _order(1, 'olib_kelish', pickupDriver: 'd1'),
      _order(2, 'olib_kelish'),
    ];
    expect(
      transportVisible(orders, access: const StaffAccess.admin(), userId: ''),
      hasLength(2),
    );
    expect(
      transportVisible(orders, access: _access(['nazorat']), userId: 'x'),
      hasLength(2),
    );
    expect(
      transportVisible(orders, access: driver, userId: 'd1').map((o) => o.id),
      [1],
    );
  });

  group('biriktirilmaganlar', () {
    test('olib kelish va yetkazish sanaladi, o\'zi kelgani sanalmaydi', () {
      final orders = [
        _order(1, 'olib_kelish'),
        _order(2, 'olib_kelish', pickupDriver: 'd1'),
        _order(3, 'yetgazishga_tayyor', itemStatuses: ['tayyor']),
        _order(4, 'yetgazishga_tayyor',
            deliveryType: 'ozi_keldi', itemStatuses: ['tayyor']),
        _order(5, 'yetgazishga_tayyor',
            deliveryDriver: 'd1', itemStatuses: ['tayyor']),
        _order(6, 'yuvishda', itemStatuses: ['yuvilmoqda']),
      ];
      expect(unassignedCount(orders), 2);
      expect(needsDriver(orders[0], DriverStage.pickup), isTrue);
      expect(needsDriver(orders[2], DriverStage.delivery), isTrue);
      expect(needsDriver(orders[3], DriverStage.delivery), isFalse);
    });

    test('ro\'yxatda biriktirilmaganlari birinchi, keyin muddat', () {
      final orders = [
        _order(1, 'olib_kelish', pickupDriver: 'd1', deadline: 10),
        _order(2, 'olib_kelish', deadline: 30),
        _order(3, 'olib_kelish', deadline: 20),
        _order(4, 'yuvishda', itemStatuses: ['yuvilmoqda']),
      ];
      expect(
        ordersForStage(orders, DriverStage.pickup).map((o) => o.id),
        [3, 2, 1],
      );
    });
  });
}
