import '../utils/firebase_map.dart';
import 'measure_unit.dart';
import 'order_item.dart';

/// Bitta xizmat (mahsulot) uchun ishbay narxlari - o'lchov birligining
/// eng kichik hajmiga (1 m², 1 m, 1 kg, 1 dona) to'lanadigan summa.
///
/// Kichik/Katta usulidagi xizmatlarda har bir o'lcham uchun alohida narx.
class ProductRates {
  const ProductRates({
    this.wash = 0,
    this.washSmall = 0,
    this.washLarge = 0,
    this.pack = 0,
    this.packSmall = 0,
    this.packLarge = 0,
  });

  factory ProductRates.fromMap(Map<dynamic, dynamic> map) {
    double v(String k) => (map[k] as num?)?.toDouble() ?? 0;
    return ProductRates(
      wash: v('wash'),
      washSmall: v('washSmall'),
      washLarge: v('washLarge'),
      pack: v('pack'),
      packSmall: v('packSmall'),
      packLarge: v('packLarge'),
    );
  }

  static const zero = ProductRates();

  /// Yuvuvchi uchun - birlik narxi.
  final double wash;
  final double washSmall;
  final double washLarge;

  /// Qadoqlovchi uchun - birlik narxi.
  final double pack;
  final double packSmall;
  final double packLarge;

  bool get isEmpty =>
      wash <= 0 &&
      washSmall <= 0 &&
      washLarge <= 0 &&
      pack <= 0 &&
      packSmall <= 0 &&
      packLarge <= 0;

  double washRateFor(MeasureUnit unit) => switch (unit) {
        MeasureUnit.kichik => washSmall,
        MeasureUnit.katta => washLarge,
        _ => wash,
      };

  double packRateFor(MeasureUnit unit) => switch (unit) {
        MeasureUnit.kichik => packSmall,
        MeasureUnit.katta => packLarge,
        _ => pack,
      };

  Map<String, Object?> toMap() => {
        if (wash > 0) 'wash': wash,
        if (washSmall > 0) 'washSmall': washSmall,
        if (washLarge > 0) 'washLarge': washLarge,
        if (pack > 0) 'pack': pack,
        if (packSmall > 0) 'packSmall': packSmall,
        if (packLarge > 0) 'packLarge': packLarge,
      };
}

/// Maosh sozlamalarining bitta versiyasi - [from] lahzasidan boshlab amal
/// qiladi.
///
/// Nima uchun versiya: boshqaruvchi narxni o'zgartirsa, o'tgan kunlarda
/// bajarilgan ish eski narx bilan hisoblanib qolishi shart. Aks holda
/// oy o'rtasida narx oshirilganda butun oyning ishbayisi orqaga qarab
/// o'zgarib ketardi.
class PayrollVersion {
  const PayrollVersion({
    required this.key,
    required this.from,
    required this.deliveryPercent,
    required this.rates,
    this.savedAt,
  });

  factory PayrollVersion.fromMap(String key, Map<dynamic, dynamic> map) {
    final rates = <String, ProductRates>{};
    for (final entry in asFirebaseMap(map['rates']).entries) {
      if (entry.value is! Map) continue;
      rates[entry.key] = ProductRates.fromMap(entry.value as Map);
    }
    return PayrollVersion(
      key: key,
      from: (map['from'] as num?)?.toInt() ?? 0,
      deliveryPercent: (map['deliveryPercent'] as num?)?.toDouble() ?? 0,
      rates: rates,
      savedAt: (map['savedAt'] as num?)?.toInt(),
    );
  }

  /// Bazadagi kalit: birinchi versiya "0", keyingilari "yyyymmdd".
  final String key;

  /// Shu lahzadan boshlab amal qiladi (millisecondsSinceEpoch).
  final int from;

  /// Dastavchiga topshirilgan har bir xizmat narxidan ulush (%).
  final double deliveryPercent;

  /// Xizmat (mahsulot) ID si bo'yicha ishbay narxlari.
  final Map<String, ProductRates> rates;

  /// Oxirgi marta qachon saqlangan.
  final int? savedAt;

  ProductRates ratesFor(String productId) =>
      rates[productId] ?? ProductRates.zero;

  Map<String, Object?> toMap() => {
        'from': from,
        'deliveryPercent': deliveryPercent,
        'rates': {
          for (final e in rates.entries)
            if (!e.value.isEmpty) e.key: e.value.toMap(),
        },
      };
}

/// Barcha versiyalar - ish bajarilgan lahzaga mos narxni topadi.
class Payroll {
  Payroll(List<PayrollVersion> versions)
      : versions = [...versions]..sort((a, b) => a.from.compareTo(b.from));

  static final empty = Payroll(const []);

  /// Eski versiyadan yangisiga.
  final List<PayrollVersion> versions;

  bool get isConfigured => versions.isNotEmpty;

  /// Hozir amaldagi (oxirgi) versiya.
  PayrollVersion? get current => versions.isEmpty ? null : versions.last;

  /// [at] lahzasida amal qilgan versiya. Birinchi versiyadan oldingi ish
  /// ham birinchi versiya bilan hisoblanadi - narxlar birinchi marta
  /// kiritilganda o'tgan ishlar ham hisobga tushishi uchun.
  PayrollVersion? versionAt(int at) {
    if (versions.isEmpty) return null;
    var found = versions.first;
    for (final v in versions) {
      if (v.from <= at) {
        found = v;
      } else {
        break;
      }
    }
    return found;
  }

  /// Yuvuvchiga shu xizmat uchun yoziladigan summa.
  double washPay(OrderItem item, int at) {
    final unit = item.unit;
    if (unit == null || item.quantity <= 0) return 0;
    final rate = versionAt(at)?.ratesFor(item.productId).washRateFor(unit) ?? 0;
    return rate * item.quantity;
  }

  /// Qadoqlovchiga shu xizmat uchun yoziladigan summa.
  double packPay(OrderItem item, int at) {
    final unit = item.unit;
    if (unit == null || item.quantity <= 0) return 0;
    final rate = versionAt(at)?.ratesFor(item.productId).packRateFor(unit) ?? 0;
    return rate * item.quantity;
  }

  /// Dastavchiga shu xizmatni topshirgani uchun ulush.
  double deliveryPay(OrderItem item, int at) {
    final percent = versionAt(at)?.deliveryPercent ?? 0;
    if (percent <= 0 || item.price <= 0) return 0;
    return item.price * percent / 100;
  }
}
