import 'order_item.dart';

/// Buyurtma ichidagi har bir mahsulotning o'z (order.status'dan mustaqil)
/// jarayon holati - har biri sexda alohida-alohida siljiydi.
enum ItemStatus {
  yuvilmoqda('yuvilmoqda', 'Yuvilmoqda'),
  qadoqlashda('qadoqlashda', 'Qadoqlashda'),
  tayyor('tayyor', 'Tayyor'),
  qaytaYuvildi('qayta_yuvildi', 'Qayta yuvildi');

  const ItemStatus(this.key, this.label);
  final String key;
  final String label;

  static ItemStatus fromKey(String key) {
    return ItemStatus.values.firstWhere(
      (s) => s.key == key,
      orElse: () => ItemStatus.yuvilmoqda,
    );
  }
}

/// Ro'yxatda ko'rsatiladigan holat nomi.
///
/// Navbatda turgan xizmat "Yuvishda", ish boshlangani "Yuvilmoqda".
/// O'lchanadigan xizmatda ish o'lchash bilan, dona bilan sanaladiganda
/// esa "Yuvish" tugmasi bilan boshlanadi.
String itemStatusLabel(OrderItem item) {
  if (item.isDelivered) return 'Topshirilgan';
  if (item.status == ItemStatus.yuvilmoqda && !item.isWashStarted) {
    return 'Yuvishda';
  }
  // Xizmat hozir qayta yuvilyapti - o'tgan zamon emas, joriy ish.
  if (item.status == ItemStatus.qaytaYuvildi) return 'Qayta yuvilmoqda';
  return item.status.label;
}
