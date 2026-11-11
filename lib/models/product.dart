import 'calculation_method.dart';
import '../utils/number_format.dart';

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.method,
    required this.price,
    required this.priceSmall,
    required this.priceLarge,
    required this.createdAt,
  });

  /// Ro'yxatda yo'q, buyurtmaga qo'lda kiritilgan xizmat. Uning narxi
  /// xizmatning o'zida saqlanadi (qarang: `OrderItem.customProduct`).
  factory Product.custom({
    required String name,
    required CalculationMethod method,
    required double price,
    required double priceSmall,
    required double priceLarge,
  }) =>
      Product(
        id: '$customPrefix${DateTime.now().microsecondsSinceEpoch}',
        name: name.trim(),
        method: method,
        price: price,
        priceSmall: priceSmall,
        priceLarge: priceLarge,
        createdAt: 0,
      );

  factory Product.fromMap(String id, Map<dynamic, dynamic> map) {
    return Product(
      id: id,
      name: map['name'] as String? ?? '',
      method: CalculationMethod.fromKey(map['method'] as String? ?? ''),
      price: (map['price'] as num?)?.toDouble() ?? 0,
      priceSmall: (map['priceSmall'] as num?)?.toDouble() ?? 0,
      priceLarge: (map['priceLarge'] as num?)?.toDouble() ?? 0,
      createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String name;
  final CalculationMethod method;

  /// m2/dona/metr/kg usullari uchun - shu birlikning narxi.
  final double price;

  /// Faqat Kichik/Katta usuli uchun.
  final double priceSmall;
  final double priceLarge;

  final int createdAt;

  static const customPrefix = 'custom:';

  /// Qo'lda kiritilgan (ro'yxatda yo'q) xizmatmi.
  bool get isCustom => id.startsWith(customPrefix);

  /// Mahsulot ro'yxatida ko'rsatiladigan qisqa narx yorlig'i.
  String get priceLabel {
    if (method.hasTwoSizes) {
      return 'Kichik: ${formatAmount(priceSmall)} · Katta: ${fmtSom(priceLarge)}';
    }
    final unit = method.unitSymbol.isEmpty ? '' : '/${method.unitSymbol}';
    return '${fmtSom(price)}$unit';
  }

  /// Qo'lda kiritilgan xizmatning buyurtmaga yoziladigan narx ma'lumoti.
  Map<String, Object?> toPricingMap() => {
        'name': name,
        'method': method.key,
        'price': price,
        'priceSmall': priceSmall,
        'priceLarge': priceLarge,
      };

  Map<String, Object?> toMap() => {
        'name': name,
        'method': method.key,
        'price': price,
        'priceSmall': priceSmall,
        'priceLarge': priceLarge,
        'createdAt': createdAt,
      };
}
