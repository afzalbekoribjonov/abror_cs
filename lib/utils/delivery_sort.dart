import 'dart:math' as math;

import '../models/order.dart';

/// Yetgazma ro'yxatini qanday tartibda ko'rsatish.
enum DeliverySort {
  none('Barchasi'),
  created('Sana'),
  deadline('Topshirish kuni'),
  distance('Masofa'),
  cheapest('Arzon'),
  expensive('Eng qimmat');

  const DeliverySort(this.label);

  final String label;

  /// Faqat shu tartibda joylashuv (GPS) kerak bo'ladi.
  bool get needsLocation => this == DeliverySort.distance;
}

/// Ikki nuqta orasidagi masofa (kilometrda).
///
/// Haversine formulasi - internet ham, xarita xizmati ham kerak emas,
/// hammasi telefonning o'zida hisoblanadi.
double distanceKmBetween(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  const earthRadiusKm = 6371.0088;
  double toRad(double deg) => deg * math.pi / 180;

  final dLat = toRad(lat2 - lat1);
  final dLng = toRad(lng2 - lng1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(toRad(lat1)) *
          math.cos(toRad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * earthRadiusKm * math.asin(math.min(1, math.sqrt(a)));
}

/// Buyurtmagacha bo'lgan masofa - manzili saqlanmagan bo'lsa null.
double? distanceToOrder(Order order, double fromLat, double fromLng) {
  if (!order.hasPickupLocation) return null;
  return distanceKmBetween(
      fromLat, fromLng, order.pickupLat!, order.pickupLng!);
}

/// "2.9 km" yoki yaqin masofada "400 m".
String formatDistance(double km) {
  if (km < 1) return '${(km * 1000).round()} m';
  if (km < 10) return '${km.toStringAsFixed(1)} km';
  return '${km.round()} km';
}

/// Ro'yxatni tanlangan tartibda qaytaradi.
///
/// Kirish ro'yxati o'zgartirilmaydi. Ma'lumoti yo'q buyurtmalar (masalan
/// muddati belgilanmagani yoki manzili saqlanmagani) har doim oxirida
/// turadi - aks holda ular ro'yxat boshini egallab qolardi.
List<Order> sortOrders(
  List<Order> orders,
  DeliverySort sort, {
  Map<int, double> distances = const {},
}) {
  final result = [...orders];
  switch (sort) {
    case DeliverySort.none:
      break;
    case DeliverySort.created:
      // Eng uzoq kutgani birinchi.
      result.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    case DeliverySort.deadline:
      result.sort((a, b) => _compareNullableInt(a.deadline, b.deadline));
    case DeliverySort.distance:
      result.sort(
          (a, b) => _compareNullableDouble(distances[a.id], distances[b.id]));
    case DeliverySort.cheapest:
      result.sort((a, b) => a.totalPrice.compareTo(b.totalPrice));
    case DeliverySort.expensive:
      result.sort((a, b) => b.totalPrice.compareTo(a.totalPrice));
  }
  return result;
}

int _compareNullableInt(int? a, int? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return a.compareTo(b);
}

int _compareNullableDouble(double? a, double? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return a.compareTo(b);
}
