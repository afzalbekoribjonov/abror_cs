/// Buyurtma bo'yicha qabul qilingan bitta to'lov.
///
/// Pul uch xil paytda kelishi mumkin: buyurtma qabul qilinayotganda
/// (oldindan), yetkazib berilganda, yoki keyinroq qarz yopilganda.
/// Uchalasi ham SHU ro'yxatga tushadi - shu sabab har bir so'm aynan
/// olingan kuniga hisoblanadi va daromad orqaga qarab o'zgarmaydi.
class OrderPayment {
  const OrderPayment({
    required this.key,
    required this.amount,
    required this.method,
    required this.at,
    required this.byEmployeeId,
    required this.byName,
    this.kind = PaymentKind.advance,
    this.toCashbox = false,
    this.toKassa = false,
  });

  factory OrderPayment.fromMap(String key, Map<dynamic, dynamic> map) {
    return OrderPayment(
      key: key,
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      method: map['method'] as String? ?? '',
      at: (map['at'] as num?)?.toInt() ?? 0,
      byEmployeeId: map['byEmployeeId'] as String? ?? '',
      byName: map['byName'] as String? ?? '',
      kind: PaymentKind.fromKey(map['kind'] as String?),
      toCashbox: map['toCashbox'] == true,
      toKassa: map['toKassa'] == true,
    );
  }

  final String key;
  final double amount;

  /// "Naqd pul" | "Karta".
  final String method;

  /// Pul aynan qachon olingani - daromad shu sanaga yoziladi.
  final int at;

  final String byEmployeeId;
  final String byName;
  final PaymentKind kind;

  /// Pulni xodim olgan va u xodimning kassaga topshirilmagan hisobiga
  /// tushgan. Boshqaruvchi olgan pul to'g'ridan-to'g'ri kassada.
  final bool toCashbox;

  /// Pulni boshqaruvchi olgan va u asosiy kassaga qo'shilgan. To'lov
  /// o'chirilsa kassadan ham ayiriladi.
  final bool toKassa;

  Map<String, Object?> toMap() => {
        'amount': amount,
        'method': method,
        'at': at,
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'kind': kind.key,
        if (toCashbox) 'toCashbox': true,
        if (toKassa) 'toKassa': true,
      };
}

/// To'lov qaysi bosqichda olingani - faqat ko'rsatish uchun, hisobga
/// ta'sir qilmaydi.
enum PaymentKind {
  advance('advance', 'Oldindan to\'lov'),
  delivery('delivery', 'Topshirishda'),
  debt('debt', 'Qarz to\'lovi');

  const PaymentKind(this.key, this.label);

  final String key;
  final String label;

  static PaymentKind fromKey(String? key) {
    for (final value in PaymentKind.values) {
      if (value.key == key) return value;
    }
    return PaymentKind.advance;
  }
}
