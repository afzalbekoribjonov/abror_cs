import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/staff_access.dart';
import 'package:gilam_yuvish/utils/search_visibility.dart';

Order _order(
  String status,
  List<Map<String, Object?>> items, {
  Map<String, Object?> extra = const {},
}) =>
    Order.fromMap('7', {
      'customerName': 'Mijoz',
      'status': status,
      'deliveryType': 'olib_kelish',
      'items': {
        for (var i = 0; i < items.length; i++) '${i + 1}': items[i],
      },
      ...extra,
    });

Map<String, Object?> _item(String status, {bool delivered = false}) => {
      'productName': 'Gilam',
      'hajm': '6 m²',
      'price': 60000,
      'status': status,
      if (delivered) 'deliveredAt': 1,
    };

StaffAccess _access(List<String> sections) => StaffAccess.fromKeys(sections);

void main() {
  final items = [
    _item('yuvilmoqda'),
    _item('qayta_yuvildi'),
    _item('qadoqlashda'),
    _item('tayyor'),
    _item('tayyor', delivered: true),
  ];
  final order = _order('yuvishda', items);
  final assigned = _order('yuvishda', items, extra: {'deliveryDriverId': 'd1'});

  test('yuvuvchi faqat yuvishdagi xizmatlarni ko\'radi', () {
    final items = itemsVisibleInSearch(order, _access(['yuvish']));
    expect(items.map((i) => i.key), ['1', '2']);
    expect(isOrderVisibleInSearch(order, _access(['yuvish'])), isTrue);
  });

  test('qadoqlovchi faqat qadoqlashdagini', () {
    expect(
      itemsVisibleInSearch(order, _access(['qadoqlash'])).map((i) => i.key),
      ['3'],
    );
  });

  test('dastavchi tayyor va topshirilganlarni - o\'ziga biriktirilgan bo\'lsa',
      () {
    expect(
      itemsVisibleInSearch(assigned, _access(['yetgazma']), userId: 'd1')
          .map((i) => i.key),
      ['4', '5'],
    );
    expect(
      itemsVisibleInSearch(assigned, _access(['yetgazma']), userId: 'd2'),
      isEmpty,
    );
    expect(
      itemsVisibleInSearch(order, _access(['yetgazma']), userId: 'd1'),
      isEmpty,
    );
  });

  test('nazoratchi transport qismini to\'liq ko\'radi', () {
    expect(
      itemsVisibleInSearch(order, _access(['nazorat'])).map((i) => i.key),
      ['4', '5'],
    );
  });

  test('ikki bo\'limli xodim ikkalasini ham', () {
    expect(
      itemsVisibleInSearch(order, _access(['yuvish', 'qadoqlash']))
          .map((i) => i.key),
      ['1', '2', '3'],
    );
  });

  test('vakolati mos kelmasa hech narsa ko\'rinmaydi', () {
    expect(itemsVisibleInSearch(order, _access(['yangi'])), isEmpty);
    expect(isOrderVisibleInSearch(order, _access(['yangi'])), isFalse);
  });

  test('olib kelinadigan buyurtma - biriktirilgan dastavchiniki', () {
    final pickup =
        _order('olib_kelish', const [], extra: {'pickupDriverId': 'd1'});
    expect(
      isOrderVisibleInSearch(pickup, _access(['yetgazma']), userId: 'd1'),
      isTrue,
    );
    expect(
      isOrderVisibleInSearch(pickup, _access(['yetgazma']), userId: 'd2'),
      isFalse,
    );
    expect(isOrderVisibleInSearch(pickup, _access(['nazorat'])), isTrue);
    expect(isOrderVisibleInSearch(pickup, _access(['yuvish'])), isFalse);
  });

  test('bekor qilingan buyurtma xodimga ko\'rinmaydi', () {
    final cancelled = _order('bekor_qilindi', [_item('yuvilmoqda')]);
    expect(itemsVisibleInSearch(cancelled, _access(['yuvish'])), isEmpty);
    expect(isOrderVisibleInSearch(cancelled, _access(['yuvish'])), isFalse);
  });

  test('boshqaruvchi hammasini ko\'radi', () {
    expect(itemsVisibleInSearch(order, const StaffAccess.admin()).length, 5);
  });
}
