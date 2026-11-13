import 'order_item.dart';

/// Buyurtma ichidagi har bir mahsulotning o'z (order.status'dan mustaqil)
/// jarayon holati - har biri sexda alohida-alohida siljiydi.
///
/// Yuvish bosqichi BITTA holat - "Yuvishda": xizmat sexga kelgandan
/// "Yuvildi" bosilguncha shu holatda turadi (o'lchash holatni
/// o'zgartirmaydi, alohida "yuvishni boshlash" bosqichi yo'q). Bazadagi
/// kalit tarixiy sababga ko'ra `yuvilmoqda` bo'lib qoladi - eski
/// yozuvlar bilan mos ishlashi uchun.
enum ItemStatus {
  yuvilmoqda('yuvilmoqda', 'Yuvishda'),
  qadoqlashda('qadoqlashda', 'Qadoqlashda'),
  tayyor('tayyor', 'Tayyor'),
  qaytaYuvildi('qayta_yuvildi', 'Qayta yuvishda');

  const ItemStatus(this.key, this.label);
  final String key;
  final String label;

  static ItemStatus fromKey(String key) {
    return ItemStatus.values.firstWhere(
      (s) => s.key == key,
      orElse: () => ItemStatus.yuvilmoqda,
    );
  }

  /// Yuvish bosqichimi (birinchi yoki qayta yuvish) - shu holatdan
  /// "Yuvildi" bilan qadoqlashga o'tadi.
  bool get isWashing =>
      this == ItemStatus.yuvilmoqda || this == ItemStatus.qaytaYuvildi;
}

/// Ro'yxatda ko'rsatiladigan holat nomi.
String itemStatusLabel(OrderItem item) {
  if (item.isDelivered) return 'Topshirilgan';
  return item.status.label;
}
