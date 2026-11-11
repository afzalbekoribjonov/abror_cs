import '../models/order.dart';
import '../models/order_status.dart';
import 'delivery_sort.dart';
import 'driver_assignment.dart';

/// Nega aynan shu dastavchi tavsiya qilindi.
enum SuggestionReason {
  sameCustomer('Shu mijozning boshqa buyurtmasi unda'),
  nearby('Yaqin atrofda buyurtmasi bor'),
  pickedUp('Buyurtmani o\'zi olib kelgan'),
  visitedBefore('Bu mijozga oldin borgan'),
  leastLoaded('Eng kam yuklama');

  const SuggestionReason(this.label);

  final String label;
}

/// Tavsiya qilingan dastavchi va sababi.
class DriverSuggestion {
  const DriverSuggestion(this.driverId, this.reason, {this.distanceKm});

  final String driverId;
  final SuggestionReason reason;

  /// [SuggestionReason.nearby] uchun - eng yaqin ishigacha masofa.
  final double? distanceKm;

  String get label => distanceKm == null
      ? reason.label
      : '${reason.label} · ${formatDistance(distanceKm!)}';
}

/// Dastavchining hozirgi yuklamasi.
({int pickup, int delivery}) driverLoad(List<Order> orders, String driverId) {
  var pickup = 0;
  var delivery = 0;
  for (final o in orders) {
    if (o.status == OrderStatus.olibKelish && o.pickupDriverId == driverId) {
      pickup++;
    }
    if (isDeliveryStage(o) && o.deliveryDriverId == driverId) delivery++;
  }
  return (pickup: pickup, delivery: delivery);
}

/// Buyurtmaga hozir biriktirilgan (ishi tugamagan) dastavchilar.
Iterable<String> _activeDriversOf(Order o) sync* {
  if (o.status == OrderStatus.olibKelish && o.pickupDriverId.isNotEmpty) {
    yield o.pickupDriverId;
  }
  if (isDeliveryStage(o) && o.deliveryDriverId.isNotEmpty) {
    yield o.deliveryDriverId;
  }
}

/// Buyurtma(lar) uchun eng mos dastavchi. Tartib bo'yicha:
///
///  1. shu mijozning boshqa faol buyurtmasi kimda bo'lsa - bitta safarda;
///  2. hozirgi ishlaridan biri [nearbyKm] ichida bo'lgan eng yaqini;
///  3. yetkazishda - buyurtmani o'zi olib kelgan dastavchi;
///  4. mijozga oxirgi marta borgan dastavchi;
///  5. yuklamasi boshqalardan aniq kam bo'lgani.
///
/// Hech biri to'g'ri kelmasa null - tavsiya ko'rsatilmaydi.
DriverSuggestion? suggestDriver({
  required List<String> driverIds,
  required DriverStage stage,
  required List<Order> activeOrders,
  List<Order> targets = const [],
  String customerPhone = '',
  ({double lat, double lng})? location,
  List<Order> customerHistory = const [],
  double nearbyKm = 2,
}) {
  if (driverIds.isEmpty) return null;
  final candidates = driverIds.toSet();
  final targetIds = {for (final o in targets) o.id};
  final phones = {
    if (customerPhone.isNotEmpty) customerPhone,
    for (final o in targets)
      if (o.customerPhone.isNotEmpty) o.customerPhone,
  };
  final others = activeOrders
      .where((o) => !targetIds.contains(o.id) && !o.isCancelled)
      .toList();

  for (final o in others) {
    if (!phones.contains(o.customerPhone)) continue;
    for (final id in _activeDriversOf(o)) {
      if (candidates.contains(id)) {
        return DriverSuggestion(id, SuggestionReason.sameCustomer);
      }
    }
  }

  final point = location ?? _locationOf(targets);
  if (point != null) {
    String? best;
    double? bestKm;
    for (final o in others) {
      if (!o.hasPickupLocation) continue;
      final km =
          distanceKmBetween(point.lat, point.lng, o.pickupLat!, o.pickupLng!);
      if (km > nearbyKm || (bestKm != null && km >= bestKm)) continue;
      for (final id in _activeDriversOf(o)) {
        if (!candidates.contains(id)) continue;
        best = id;
        bestKm = km;
        break;
      }
    }
    if (best != null) {
      return DriverSuggestion(best, SuggestionReason.nearby,
          distanceKm: bestKm);
    }
  }

  if (stage == DriverStage.delivery && targets.isNotEmpty) {
    final first = targets.first.pickupDriverId;
    if (candidates.contains(first) &&
        targets.every((o) => o.pickupDriverId == first)) {
      return DriverSuggestion(first, SuggestionReason.pickedUp);
    }
  }

  if (phones.isNotEmpty) {
    final past = [...customerHistory, ...activeOrders]
        .where((o) =>
            phones.contains(o.customerPhone) && !targetIds.contains(o.id))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    for (final o in past) {
      for (final id in [o.deliveryDriverId, o.pickupDriverId]) {
        if (candidates.contains(id)) {
          return DriverSuggestion(id, SuggestionReason.visitedBefore);
        }
      }
    }
  }

  // Yuklamalar teng bo'lsa (masalan kun boshida) tavsiya tasodifiy
  // bo'lib qolardi - u holda hech kim tavsiya qilinmaydi.
  if (driverIds.length < 2) return null;
  final loads = {
    for (final id in driverIds)
      id: () {
        final l = driverLoad(activeOrders, id);
        return l.pickup + l.delivery;
      }(),
  };
  final min = loads.values.reduce((a, b) => a < b ? a : b);
  final least = [
    for (final e in loads.entries)
      if (e.value == min) e.key,
  ];
  return least.length == 1
      ? DriverSuggestion(least.single, SuggestionReason.leastLoaded)
      : null;
}

({double lat, double lng})? _locationOf(List<Order> orders) {
  for (final o in orders) {
    if (o.hasPickupLocation) return (lat: o.pickupLat!, lng: o.pickupLng!);
  }
  return null;
}
