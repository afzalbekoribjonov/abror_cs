import '../models/order.dart';
import '../models/order_status.dart';
import 'date_utils.dart';

/// Tayyor buyurtma necha kun olib ketilmasa omborxonaga o'tadi.
///
/// Chegara aniq shu kundan KEYIN: 10 kun kutilgan buyurtma hali
/// "Tayyor" da, 11-kuni esa omborxonada bo'ladi.
const warehouseAfterDays = 10;

/// Buyurtma necha kundan beri olib ketilishini kutmoqda.
///
/// Hisob boshlanadigan kun - ikkalasining KEYINROG'I:
///
///  * **topshirish sanasi** - mijoz shu kunga kelishgan, undan oldin
///    olib ketmagani kechikish emas;
///  * **sex ishi tugagan kun** - buyurtma kech tayyor bo'lgan bo'lsa,
///    bu bizning kechikishimiz, mijozniki emas. Aks holda kech tayyor
///    bo'lgan buyurtma "Tayyor" ga tushishi bilan omborxonaga ketib
///    qolardi.
///
/// Muddat belgilanmagan bo'lsa tayyor bo'lgan kundan, u ham bo'lmasa
/// (eski yozuvlar) yaratilgan kundan hisoblanadi.
int waitingDays(Order order, DateTime now) {
  final base = _baseDay(order);
  final days = startOfDay(now).difference(base).inDays;
  return days < 0 ? 0 : days;
}

DateTime _baseDay(Order order) {
  final candidates = <int>[
    if (order.deadline != null) order.deadline!,
    if (order.readyAt != null) order.readyAt!,
  ];
  final latest = candidates.isEmpty
      ? order.createdAt
      : candidates.reduce((a, b) => a > b ? a : b);
  return startOfDay(DateTime.fromMillisecondsSinceEpoch(latest));
}

/// Buyurtmani omborxonaga o'tkazish vaqti keldimi.
///
/// Faqat "Yetgazishga tayyor" holatidagisi o'tadi: sexda ishlanayotgan,
/// olib kelinishi kerak yoki allaqachon topshirilgan buyurtma
/// omborxonaga tushmaydi.
bool shouldMoveToWarehouse(Order order, DateTime now) =>
    order.status == OrderStatus.yetgazishgaTayyor &&
    waitingDays(order, now) > warehouseAfterDays;

/// Omborxonaga o'tkazilishi kerak bo'lgan buyurtmalar.
List<Order> warehouseCandidates(List<Order> orders, DateTime now) =>
    orders.where((o) => shouldMoveToWarehouse(o, now)).toList();

/// Qidiruv natijalarining qamrovi.
///
///  * Omborxona bo'limida ([warehouseOnly]) - faqat omborxonadagilar.
///  * Boshqa bo'limlarda ID bo'yicha ([byId]) omborxonadagilar
///    CHIQMAYDI - ular kundalik ishdan chiqarilgan.
///  * Telefon bo'yicha esa chiqadi ("Omborxonada" holati bilan): mijoz
///    kelganda uning buyurtmasi albatta topilishi va topshirilishi kerak.
List<Order> scopeSearchResults(
  List<Order> orders, {
  required bool warehouseOnly,
  required bool byId,
}) {
  if (warehouseOnly) return orders.where((o) => o.isInWarehouse).toList();
  if (byId) return orders.where((o) => !o.isInWarehouse).toList();
  return orders;
}
