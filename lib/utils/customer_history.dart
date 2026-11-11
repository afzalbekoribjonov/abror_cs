import '../models/order.dart';
import 'phone.dart';

/// Mijozning saqlangan olib kelish manzili (GPS koordinatalari).
///
/// Manzil buyurtmaga emas, aslida MIJOZGA tegishli: bir mijoz bir necha
/// marta buyurtma bersa, uning uyi o'zgarmaydi. Shu sabab yangi
/// buyurtmada GPS qaytadan saqlanmaydi - eski buyurtmadagisi ishlatiladi.
class PickupLocation {
  const PickupLocation({
    required this.latitude,
    required this.longitude,
    required this.orderId,
    required this.savedAt,
  });

  final double latitude;
  final double longitude;

  /// Manzil qaysi buyurtmadan olingani - foydalanuvchiga tushuntirish uchun.
  final int orderId;

  /// Taxminiy saqlanish vaqti (buyurtma yaratilgan sana) - eng
  /// so'nggisini tanlash uchun.
  final int savedAt;

  @override
  bool operator ==(Object other) =>
      other is PickupLocation &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.orderId == orderId;

  @override
  int get hashCode => Object.hash(latitude, longitude, orderId);
}

/// Berilgan telefon raqamiga tegishli eng so'nggi saqlangan GPS manzil.
///
/// [excludeOrderId] - joriy buyurtmani hisobga olmaslik uchun: uning o'z
/// manzili alohida ishlatiladi, bu yerda faqat "eski buyurtmalardan
/// meros qolgan" manzil qidiriladi.
///
/// Ro'yxat allaqachon qurilma xotirasida (umumiy `orders` oqimi) bo'lgani
/// uchun qo'shimcha Firebase so'rovi ketmaydi.
PickupLocation? lastPickupLocationFor(
  List<Order> orders,
  String phone, {
  int? excludeOrderId,
}) {
  final target = normalizePhone(phone);
  if (target.isEmpty) return null;

  PickupLocation? best;
  for (final order in orders) {
    if (order.id == excludeOrderId) continue;
    if (!order.hasPickupLocation) continue;
    if (normalizePhone(order.customerPhone) != target) continue;

    // Eng so'nggi buyurtmadagi manzil eng ishonchlisi - mijoz ko'chib
    // o'tgan bo'lsa ham oxirgi holat saqlanadi.
    if (best == null || order.createdAt > best.savedAt) {
      best = PickupLocation(
        latitude: order.pickupLat!,
        longitude: order.pickupLng!,
        orderId: order.id,
        savedAt: order.createdAt,
      );
    }
  }
  return best;
}

/// Bitta mijozning to'liq buyurtmalar tarixi - telefon raqami bo'yicha
/// jamlangan.
class CustomerHistory {
  const CustomerHistory({
    required this.phone,
    required this.name,
    required this.address,
    required this.orders,
    required this.cancelledCount,
    required this.totalPrice,
    required this.totalPaid,
    required this.totalDebt,
    required this.totalDiscount,
  });

  /// Kanonik ("998XXXXXXXXX") raqam.
  final String phone;

  /// Eng so'nggi buyurtmadagi ism va manzil - mijoz nomini o'zgartirgan
  /// bo'lsa, oxirgisi ko'rsatiladi.
  final String name;
  final String address;

  /// Eng yangisi birinchi. Bekor qilinganlari ham shu ro'yxatda -
  /// ular sababi bilan ko'rinishi kerak.
  final List<Order> orders;

  /// Bekor qilingan buyurtmalar soni - pul hisobiga kirmaydi.
  final int cancelledCount;

  /// Barcha buyurtmalar narxi jami.
  final double totalPrice;

  /// Haqiqatda qabul qilingan pul (keyin yopilgan qarzlar bilan birga).
  final double totalPaid;

  /// Hozirgi yopilmagan qarz.
  final double totalDebt;

  /// Mijozga berilgan umumiy chegirma.
  final double totalDiscount;

  int get orderCount => orders.length;
  bool get hasDebt => totalDebt > 0;
  bool get isEmpty => orders.isEmpty;
}

/// Telefon raqami bo'yicha mijoz tarixini yig'adi. Raqam har qanday
/// formatda ("+998 90 ...", "901234567") berilishi mumkin - taqqoslash
/// kanonik ko'rinishda bajariladi.
///
/// Mijoz topilmasa `orders` bo'sh bo'lgan natija qaytadi (null emas) -
/// shunda ekran "topilmadi" holatini oddiy ko'rsatadi.
CustomerHistory customerHistoryFor(List<Order> orders, String phone) {
  final target = normalizePhone(phone);
  final matched = <Order>[];
  if (target.isNotEmpty) {
    for (final order in orders) {
      if (normalizePhone(order.customerPhone) == target) matched.add(order);
    }
  }
  // Eng yangi buyurtma birinchi - ro'yxat ham, ism/manzil ham shundan.
  matched.sort((a, b) => b.createdAt.compareTo(a.createdAt));

  var totalPrice = 0.0;
  var totalPaid = 0.0;
  var totalDebt = 0.0;
  var totalDiscount = 0.0;
  var cancelledCount = 0;
  for (final order in matched) {
    // Bekor qilingan buyurtma bajarilmagan - uning narxi na daromadga,
    // na qarzga kiradi. Faqat sanoqda ko'rinadi.
    if (order.isCancelled) {
      cancelledCount++;
      continue;
    }
    totalPrice += order.totalPrice;
    totalPaid += order.totalReceived;
    totalDebt += order.debtAmount;
    totalDiscount += order.discountAmount;
  }

  return CustomerHistory(
    phone: target,
    name: matched.isEmpty ? '' : matched.first.customerName,
    address: matched.isEmpty ? '' : matched.first.address,
    orders: matched,
    cancelledCount: cancelledCount,
    totalPrice: totalPrice,
    totalPaid: totalPaid,
    totalDebt: totalDebt,
    totalDiscount: totalDiscount,
  );
}
