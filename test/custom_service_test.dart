import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/calculation_method.dart';
import 'package:gilam_yuvish/models/order_item.dart';
import 'package:gilam_yuvish/models/product.dart';
import 'package:gilam_yuvish/screens/new_order/cart_line.dart';

void main() {
  final custom = Product.custom(
    name: '  Parda ',
    method: CalculationMethod.metr,
    price: 15000,
    priceSmall: 0,
    priceLarge: 0,
  );

  test('qo\'lda kiritilgan xizmat alohida belgilanadi', () {
    expect(custom.isCustom, isTrue);
    expect(custom.name, 'Parda');
    expect(
      const Product(
        id: '-Nabc',
        name: 'Gilam',
        method: CalculationMethod.m2,
        price: 10000,
        priceSmall: 0,
        priceLarge: 0,
        createdAt: 1,
      ).isCustom,
      isFalse,
    );
  });

  test('narx ma\'lumoti xizmatning o\'zi bilan saqlanadi', () {
    final drafts = expandCartToDrafts([CartLine(product: custom, quantity: 2)]);
    expect(drafts, hasLength(2));
    final map = drafts.first.toFirebase(itemId: '5/1', createdBy: 'u1');
    expect(map['productId'], custom.id);
    expect(map['custom'], {
      'name': 'Parda',
      'method': 'metr',
      'price': 15000.0,
      'priceSmall': 0.0,
      'priceLarge': 0.0,
    });

    final item = OrderItem.fromMap('1', map);
    expect(item.customProduct, isNotNull);
    expect(item.customProduct!.id, custom.id);
    expect(item.customProduct!.method, CalculationMethod.metr);
    expect(item.customProduct!.price, 15000);
    expect(item.toMap()['custom'], map['custom']);
  });

  test('ro\'yxatdagi xizmatda narx ma\'lumoti yozilmaydi', () {
    const catalog = Product(
      id: '-Nabc',
      name: 'Gilam',
      method: CalculationMethod.dona,
      price: 30000,
      priceSmall: 0,
      priceLarge: 0,
      createdAt: 1,
    );
    final map =
        expandCartToDrafts([const CartLine(product: catalog, quantity: 1)])
            .single
            .toFirebase(itemId: '5/1', createdBy: 'u1');
    expect(map.containsKey('custom'), isFalse);
    expect(OrderItem.fromMap('1', map).customProduct, isNull);
  });
}
