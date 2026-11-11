import '../models/order.dart';
import '../models/order_status.dart';
import '../models/staff_access.dart';
import '../models/work_section.dart';

/// Dastavchi qaysi ish uchun biriktiriladi.
enum DriverStage {
  /// Mijozdan olib kelish.
  pickup('Olib kelish', 'Olib keluvchi'),

  /// Mijozga yetkazish.
  delivery('Yetkazish', 'Yetkazuvchi');

  const DriverStage(this.label, this.role);

  final String label;

  /// Buyurtma sahifasidagi nom ("Olib keluvchi: Ali").
  final String role;
}

/// Buyurtma yetkazish bosqichidami: hammasi tayyor yoki bir qismi
/// tayyor (qolgani hali sexda).
bool isDeliveryStage(Order order) =>
    order.status == OrderStatus.yetgazishgaTayyor || order.isPartlyReady;

/// Mijoz buyurtmani o'zi olib kelgan - odatda o'zi olib ketadi, ya'ni
/// dastavchi shart emas (lekin Nazorat xohlasa biriktirishi mumkin).
bool isWalkIn(Order order) => order.deliveryType == DeliveryType.oziKeldi;

String driverIdOf(Order order, DriverStage stage) =>
    stage == DriverStage.pickup ? order.pickupDriverId : order.deliveryDriverId;

String driverNameOf(Order order, DriverStage stage) =>
    stage == DriverStage.pickup
        ? order.pickupDriverName
        : order.deliveryDriverName;

/// Nazorat ro'yxatidagi buyurtmalar: shu bosqichdagi hammasi.
List<Order> ordersForStage(List<Order> orders, DriverStage stage) {
  final result = orders
      .where((o) => stage == DriverStage.pickup
          ? o.status == OrderStatus.olibKelish
          : isDeliveryStage(o))
      .toList();
  // Biriktirilmaganlari birinchi, keyin eng yaqin muddatlisi.
  result.sort((a, b) {
    final ua = needsDriver(a, stage) ? 0 : 1;
    final ub = needsDriver(b, stage) ? 0 : 1;
    if (ua != ub) return ua.compareTo(ub);
    final da = a.deadline ?? 1 << 62;
    final db = b.deadline ?? 1 << 62;
    if (da != db) return da.compareTo(db);
    return a.id.compareTo(b.id);
  });
  return result;
}

/// Shu bosqich uchun dastavchi biriktirilishi kerakmi.
///
/// O'zi kelgan mijozning tayyor buyurtmasi bunga kirmaydi - uni mijoz
/// odatda o'zi olib ketadi.
bool needsDriver(Order order, DriverStage stage) {
  if (driverIdOf(order, stage).isNotEmpty) return false;
  if (stage == DriverStage.pickup) {
    return order.status == OrderStatus.olibKelish;
  }
  return isDeliveryStage(order) && !isWalkIn(order);
}

/// Hali dastavchi biriktirilmagan buyurtmalar soni (ikkala bosqich).
int unassignedCount(List<Order> orders) => orders
    .where((o) =>
        needsDriver(o, DriverStage.pickup) ||
        needsDriver(o, DriverStage.delivery))
    .length;

/// Xodim barcha transport buyurtmalarini ko'radimi: boshqaruvchi va
/// Nazorat bo'limi xodimlari - ha. Oddiy dastavchi faqat o'ziga
/// biriktirilganlarni ko'radi.
bool seesAllTransport(StaffAccess access) =>
    access.isAdmin || access.has(WorkSection.nazorat);

/// Dastavchi shu buyurtmani Yetgazma bo'limida ko'radimi.
///
/// Olib kelish - faqat o'ziga biriktirilgan bo'lsa. Yetkazish - o'ziga
/// biriktirilgan, yoki dastavchisi yo'q va mijoz o'zi olib ketadigan
/// bo'lsa (uni kim bo'lsa ham topshira oladi). Topshirilganlari - o'ziga
/// biriktirilgan yoki o'zi topshirgan bo'lsa.
bool driverCanSee(Order order, String driverId) {
  if (driverId.isEmpty) return false;
  if (order.status == OrderStatus.olibKelish) {
    return order.pickupDriverId == driverId;
  }
  if (isDeliveryStage(order)) {
    if (order.deliveryDriverId.isEmpty) return isWalkIn(order);
    return order.deliveryDriverId == driverId;
  }
  return order.deliveryDriverId == driverId ||
      order.items.any((i) => i.deliveredBy == driverId);
}

/// Xodim buyurtmaning Yetgazma bo'limidagi qismini (olib kelinadigan,
/// tayyor va topshirilgan xizmatlarini) ko'radimi.
bool canSeeTransportPart(Order order, StaffAccess access, String userId) {
  if (seesAllTransport(access)) return true;
  return access.has(WorkSection.yetgazma) && driverCanSee(order, userId);
}

/// Yetgazma bo'limida ko'rinadigan buyurtmalar - xodimga qarab.
List<Order> transportVisible(
  List<Order> orders, {
  required StaffAccess access,
  required String userId,
}) {
  if (seesAllTransport(access)) return orders;
  return orders.where((o) => driverCanSee(o, userId)).toList();
}
