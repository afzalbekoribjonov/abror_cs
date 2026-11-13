import '../models/employee.dart';
import '../models/order.dart';
import '../models/order_payment.dart';
import '../models/order_status.dart';
import '../models/work_section.dart';
import 'date_utils.dart';
import 'money.dart';

/// Bitta dispetcherning (buyurtma qabul qiluvchining) tanlangan davrdagi
/// natijasi.
class DispatcherStat {
  const DispatcherStat({
    required this.id,
    required this.name,
    required this.phone,
    required this.orders,
    required this.isEmployee,
  });

  final String id;
  final String name;

  /// Xodim telefoni - ro'yxatda bo'lmagan yaratuvchida bo'sh.
  final String phone;

  /// Shu davrda ochgan buyurtmalari - eng so'nggisi birinchi.
  final List<Order> orders;

  /// Xodimlar ro'yxatidagi odammi (boshqaruvchi yoki o'chirilgan xodim
  /// emas).
  final bool isEmployee;

  int get count => orders.length;

  int get cancelledCount => orders.where((o) => o.isCancelled).length;

  /// Bekor qilinmagan buyurtmalar narxi jami.
  double get totalPrice => som(orders
      .where((o) => !o.isCancelled)
      .fold<double>(0, (sum, o) => sum + o.totalPrice));

  Iterable<Order> get _live => orders.where((o) => !o.isCancelled);

  /// Bekor qilinmagan buyurtmalardagi xizmatlar soni.
  int get itemCount => _live.fold<int>(0, (sum, o) => sum + o.items.length);

  /// Shu buyurtmalardan to'liq topshirilgani.
  int get deliveredCount =>
      _live.where((o) => o.status == OrderStatus.yetgazildi).length;

  /// Hali ish jarayonida turganlari (bekor qilinganlar kirmaydi).
  int get openCount => count - cancelledCount - deliveredCount;

  /// Shu buyurtmalar bo'yicha umuman kelgan pul: oldindan to'lov,
  /// topshirishdagi to'lov va keyin yopilgan qarzlar.
  double get receivedTotal =>
      som(orders.fold<double>(0, (sum, o) => sum + o.totalReceived));

  /// Shu buyurtmalar bo'yicha hali yopilmagan qarz.
  double get debtTotal =>
      som(_live.fold<double>(0, (sum, o) => sum + o.debtAmount));

  /// Dispetcherning O'ZI qabul qilgan oldindan to'lovlar.
  double get prepaidTaken => som(orders.fold<double>(
        0,
        (sum, o) =>
            sum +
            o.payments
                .where((p) =>
                    p.kind == PaymentKind.advance && p.byEmployeeId == id)
                .fold<double>(0, (s, p) => s + p.amount),
      ));

  /// Mijozdan olib kelinadigan buyurtmalar.
  int get pickupCount =>
      _live.where((o) => o.deliveryType == DeliveryType.olibKelish).length;

  /// Mijozning o'zi sexga olib kelgan buyurtmalar.
  int get selfCount =>
      _live.where((o) => o.deliveryType == DeliveryType.oziKeldi).length;
}

/// Dispetcherlar statistikasi.
///
/// Ro'yxatga kiradi:
///  * "Yangi" bo'limiga vakolati bor FAOL xodimlar - bu davrda buyurtma
///    ochmagan bo'lsa ham (0 bilan): kim ishlamaganini ko'rish ham muhim;
///  * shu davrda buyurtma ochgan har qanday boshqa odam (boshqaruvchi,
///    vakolati olib qo'yilgan yoki o'chirilgan xodim) - aks holda jami
///    son bilan ro'yxatdagilar yig'indisi mos kelmay qolardi.
///
/// Eng ko'p buyurtma ochgani birinchi turadi.
List<DispatcherStat> dispatcherStats({
  required List<Order> orders,
  required List<Employee> employees,
  required DateTime start,
  required DateTime end,
}) {
  final inRange = orders
      .where((o) => isWithinRange(o.createdAt, start, end))
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  final byCreator = <String, List<Order>>{};
  final creatorNames = <String, String>{};
  for (final order in inRange) {
    byCreator.putIfAbsent(order.createdBy, () => []).add(order);
    final name = order.createdByName.trim();
    if (name.isNotEmpty) creatorNames[order.createdBy] = name;
  }

  final result = <DispatcherStat>[];
  final listed = <String>{};

  for (final employee in employees) {
    final created = byCreator[employee.id] ?? const <Order>[];
    final canCreate =
        employee.active && employee.sections.contains(WorkSection.yangi);
    if (!canCreate && created.isEmpty) continue;
    listed.add(employee.id);
    result.add(DispatcherStat(
      id: employee.id,
      name: employee.fullName.isEmpty ? 'Xodim' : employee.fullName,
      phone: employee.phone,
      orders: created,
      isEmployee: true,
    ));
  }

  for (final entry in byCreator.entries) {
    if (listed.contains(entry.key)) continue;
    result.add(DispatcherStat(
      id: entry.key,
      name: creatorNames[entry.key] ?? 'Boshqaruvchi',
      phone: '',
      orders: entry.value,
      isEmployee: false,
    ));
  }

  result.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0 ? byCount : a.name.compareTo(b.name);
  });
  return result;
}
