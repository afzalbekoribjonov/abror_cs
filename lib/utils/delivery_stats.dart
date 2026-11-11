import '../models/order.dart';
import '../models/order_history_entry.dart';
import '../models/order_payment.dart';
import '../models/order_status.dart';
import 'date_utils.dart';

const cashPaymentLabel = 'Naqd pul';
const cardPaymentLabel = 'Karta';

/// Bitta xodimning bir kunlik dastavchik faoliyati: nechta buyurtma olib
/// keldi, nechtasini yetkazdi, va yetkazganlaridan qancha naqd/karta pul
/// qabul qildi.
class DeliveryStats {
  const DeliveryStats({
    this.pickedUpCount = 0,
    this.deliveredCount = 0,
    this.cashTotal = 0,
    this.cardTotal = 0,
  });

  final int pickedUpCount;
  final int deliveredCount;
  final double cashTotal;
  final double cardTotal;

  double get moneyTotal => cashTotal + cardTotal;

  DeliveryStats addPickup() => DeliveryStats(
        pickedUpCount: pickedUpCount + 1,
        deliveredCount: deliveredCount,
        cashTotal: cashTotal,
        cardTotal: cardTotal,
      );

  /// Buyurtma yetkazilgani sanoqqa qo'shiladi. Pul alohida hisoblanadi -
  /// u oldinroq ham olingan bo'lishi mumkin.
  DeliveryStats addDelivery() => DeliveryStats(
        pickedUpCount: pickedUpCount,
        deliveredCount: deliveredCount + 1,
        cashTotal: cashTotal,
        cardTotal: cardTotal,
      );

  /// Qabul qilingan pul - buyurtma sanoqqa qayta kirmaydi.
  DeliveryStats addMoney(String method, double amount) => DeliveryStats(
        pickedUpCount: pickedUpCount,
        deliveredCount: deliveredCount,
        cashTotal: cashTotal + (method == cashPaymentLabel ? amount : 0),
        cardTotal: cardTotal + (method == cardPaymentLabel ? amount : 0),
      );
}

/// Davr bo'yicha haqiqiy pul tushumi.
///
/// Ikki manbadan yig'iladi:
///  * shu davrda YETKAZILGAN buyurtmalarda olingan to'lov;
///  * shu davrda yopilgan QARZ to'lovlari - ular buyurtma qachon
///    yetkazilganidan qat'i nazar, aynan to'langan kunga yoziladi.
class IncomeTotals {
  const IncomeTotals({
    required this.cash,
    required this.card,
    required this.debtPaid,
  });

  final double cash;
  final double card;

  /// Yuqoridagi summaning qancha qismi eski qarzlardan yopilgani.
  final double debtPaid;

  double get total => cash + card;
}

IncomeTotals incomeForRange(List<Order> orders, DateTime start, DateTime end) {
  var cash = 0.0;
  var card = 0.0;
  var debtPaid = 0.0;

  for (final order in orders) {
    // Har bir to'lov aynan olingan kuniga hisoblanadi - oldindan
    // to'langani ham, topshirishdagisi ham, keyingi qarz to'lovi ham.
    for (final payment in order.payments) {
      if (!isWithinRange(payment.at, start, end)) continue;
      if (payment.kind == PaymentKind.debt) debtPaid += payment.amount;
      if (payment.method == cashPaymentLabel) {
        cash += payment.amount;
      } else if (payment.method == cardPaymentLabel) {
        card += payment.amount;
      }
    }
  }

  return IncomeTotals(cash: cash, card: card, debtPaid: debtPaid);
}

/// Buyurtmani "Olib kelish"dan "Yuvishda"ga o'tkazgan (qabul qilgan)
/// dastavchikning tarix yozuvi - alohida ustun sifatida saqlanmagani uchun
/// tarixdan qidiriladi.
OrderHistoryEntry? pickupEntryOf(Order order) {
  for (final h in order.history) {
    if (h.fromStatus == OrderStatus.olibKelish.key &&
        h.toStatus == OrderStatus.yuvishda.key) {
      return h;
    }
  }
  return null;
}

/// Buyurtmani yetkazib bergan xodimning tarix yozuvi.
OrderHistoryEntry? deliveryEntryOf(Order order) {
  for (final h in order.history) {
    if (h.toStatus == OrderStatus.yetgazildi.key) return h;
  }
  return null;
}

/// Berilgan kunda yetkazilgan buyurtmalar ro'yxati (eng so'nggisi birinchi) -
/// ixtiyoriy ravishda faqat bitta xodim yetkazganlari bilan cheklab.
List<Order> deliveredOn(
  List<Order> orders,
  DateTime day, {
  String? employeeId,
}) {
  final start = startOfDay(day);
  final end = endOfDay(day);
  final result = orders.where((o) {
    if (o.deliveredAt == null || !isWithinRange(o.deliveredAt!, start, end)) {
      return false;
    }
    if (employeeId == null) return true;
    return deliveryEntryOf(o)?.byEmployeeId == employeeId;
  }).toList();
  result.sort((a, b) => b.deliveredAt!.compareTo(a.deliveredAt!));
  return result;
}

/// Berilgan oraliqda yetkazilgan buyurtmalar (eng so'nggisi birinchi) -
/// ixtiyoriy ravishda faqat bitta xodim yetkazganlari bilan cheklab.
List<Order> deliveredBetween(
  List<Order> orders,
  DateTime start,
  DateTime end, {
  String? employeeId,
}) {
  final result = orders.where((o) {
    if (o.deliveredAt == null || !isWithinRange(o.deliveredAt!, start, end)) {
      return false;
    }
    if (employeeId == null) return true;
    return deliveryEntryOf(o)?.byEmployeeId == employeeId;
  }).toList();
  result.sort((a, b) => b.deliveredAt!.compareTo(a.deliveredAt!));
  return result;
}

/// Har bir xodimning berilgan ORALIQDAGI dastavchik statistikasi -
/// natijada bo'lmagan xodim uchun nol qiymatlar deb hisoblanadi.
Map<String, DeliveryStats> deliveryStatsByEmployee(
  List<Order> orders,
  DateTime start,
  DateTime end,
) {
  final result = <String, DeliveryStats>{};

  for (final order in orders) {
    final pickup = pickupEntryOf(order);
    if (pickup != null &&
        pickup.byEmployeeId.isNotEmpty &&
        isWithinRange(pickup.at, start, end)) {
      result[pickup.byEmployeeId] =
          (result[pickup.byEmployeeId] ?? const DeliveryStats()).addPickup();
    }
    if (order.deliveredAt != null &&
        isWithinRange(order.deliveredAt!, start, end)) {
      final empId = deliveryEntryOf(order)?.byEmployeeId;
      if (empId != null && empId.isNotEmpty) {
        result[empId] = (result[empId] ?? const DeliveryStats()).addDelivery();
      }
    }
    // Pulni kim qabul qilgan bo'lsa, o'sha xodimning qo'lida.
    for (final payment in order.payments) {
      if (payment.byEmployeeId.isEmpty) continue;
      if (!isWithinRange(payment.at, start, end)) continue;
      result[payment.byEmployeeId] =
          (result[payment.byEmployeeId] ?? const DeliveryStats())
              .addMoney(payment.method, payment.amount);
    }
  }
  return result;
}

/// Bitta xodimning berilgan kundagi statistikasi.
DeliveryStats deliveryStatsForEmployee(
  List<Order> orders,
  String employeeId,
  DateTime day,
) {
  return deliveryStatsByEmployee(
          orders, startOfDay(day), endOfDay(day))[employeeId] ??
      const DeliveryStats();
}
