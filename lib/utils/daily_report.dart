import '../models/employee.dart';
import '../models/expense.dart';
import '../models/order.dart';
import '../models/work_section.dart';
import 'date_utils.dart';
import 'delivery_stats.dart';
import 'wash_stats.dart';

/// Bitta xodimning bir kunlik natijasi.
///
/// Faqat haqiqatda bajarilgan ish ko'rsatiladi: nol qiymatlar chekka
/// chiqarilmaydi, ya'ni har bir xodim faqat o'z vakolati doirasida
/// qilgan ishi bilan ko'rinadi.
class EmployeeDay {
  const EmployeeDay({
    required this.id,
    required this.name,
    required this.sections,
    required this.createdOrders,
    required this.washed,
    required this.packaged,
    required this.delivery,
  });

  final String id;
  final String name;

  /// Xodimga berilgan bo'limlar - ro'yxatni tartiblash uchun.
  final Set<WorkSection> sections;

  /// Bugun ochgan yangi buyurtmalari.
  final int createdOrders;

  /// Yuvib, qadoqlashga o'tkazgan xizmatlari - tur bo'yicha.
  final List<ProductWork> washed;

  /// Qadoqlab, tayyor qilgan xizmatlari - tur bo'yicha.
  final List<ProductWork> packaged;

  /// Olib kelish / yetgazish va qo'lidagi pul.
  final DeliveryStats delivery;

  bool get isDriver =>
      delivery.pickedUpCount > 0 || delivery.deliveredCount > 0;

  bool get hasMoney => delivery.moneyTotal > 0;

  /// Bugun umuman biror ish qilganmi.
  bool get isEmpty =>
      createdOrders == 0 &&
      washed.isEmpty &&
      packaged.isEmpty &&
      !isDriver &&
      !hasMoney;

  /// Yuvgan xizmatlarining umumiy soni.
  int get washedCount => washed.fold<int>(0, (sum, p) => sum + p.itemCount);

  int get packagedCount => packaged.fold<int>(0, (sum, p) => sum + p.itemCount);
}

/// Kun oxirida chiqariladigan yakuniy hisobot ma'lumotlari.
class DailyReport {
  const DailyReport({
    required this.day,
    required this.income,
    required this.expenseTotal,
    required this.newDebt,
    required this.discount,
    required this.createdOrders,
    required this.deliveredOrders,
    required this.returnedOrders,
    required this.employees,
    required this.washed,
    required this.packaged,
  });

  final DateTime day;

  /// Bugun haqiqatda qabul qilingan pul (qaysi kuni olingani bo'yicha).
  final IncomeTotals income;
  final double expenseTotal;

  /// Bugun topshirilgan buyurtmalarda paydo bo'lgan yangi qarz.
  final double newDebt;

  /// Bugun berilgan chegirma.
  final double discount;

  final List<Order> createdOrders;
  final List<Order> deliveredOrders;

  /// Bugun mijozdan qaytarib olingan (qayta yuviladigan) buyurtmalar.
  final List<Order> returnedOrders;

  /// Faqat bugun ish qilgan xodimlar - dastavchiklar birinchi.
  final List<EmployeeDay> employees;

  /// Sexning umumiy ish hajmi - xizmat turi bo'yicha.
  final List<ProductWork> washed;
  final List<ProductWork> packaged;

  double get profit => income.total - expenseTotal;
}

/// Kunlik hisobotni yig'adi.
///
/// Hamma raqam bitta manbadan - shu kunning oralig'idan - olinadi:
/// pul to'lov sanasi bo'yicha, sex ishi esa tarixdagi holat o'tishi
/// sanasi bo'yicha. Shu sabab chekdagi raqamlar "Daromad va faollik"
/// bo'limidagi o'sha kun bilan bir xil chiqadi.
DailyReport buildDailyReport({
  required List<Order> orders,
  required List<Expense> expenses,
  required List<Employee> employees,
  required DateTime day,
  DateTime? until,
}) {
  // [until] berilsa - kundan boshlab shu lahzagacha (masalan butun oy).
  final start = startOfDay(day);
  final end = until ?? endOfDay(day);

  final createdOrders = orders
      .where((o) => !o.isCancelled && isWithinRange(o.createdAt, start, end))
      .toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  final deliveredOrders = deliveredBetween(orders, start, end)
    ..sort((a, b) => a.deliveredAt!.compareTo(b.deliveredAt!));

  // Faqat tasdiqlangan chiqimlar - xodim yozib, hali tasdiqlanmagani
  // hisobotga tushmaydi.
  final expenseTotal = approvedExpenseTotal(
      expenses.where((e) => isWithinRange(e.spentAt, start, end)));

  final washLog = workLogForRange(orders, start, end, stage: WorkStage.yuvildi);
  final packLog =
      workLogForRange(orders, start, end, stage: WorkStage.qadoqlandi);
  final deliveryStats = deliveryStatsByEmployee(orders, start, end);

  // Xodim ismini ID bo'yicha topish. Ro'yxatda bo'lmagan ID (masalan
  // boshqaruvchi yoki o'chirilgan xodim) ham hisobotdan tushib
  // qolmasligi kerak - ismi tarix yozuvlaridan olinadi.
  final names = <String, String>{
    for (final e in employees) e.id: e.fullName,
  };
  final sections = <String, Set<WorkSection>>{
    for (final e in employees) e.id: e.sections,
  };
  void remember(String id, String name) {
    if (id.isEmpty) return;
    if (names.containsKey(id)) return;
    names[id] = name.trim().isEmpty ? 'Boshqaruvchi' : name.trim();
  }

  for (final order in orders) {
    for (final payment in order.payments) {
      if (isWithinRange(payment.at, start, end)) {
        remember(payment.byEmployeeId, payment.byName);
      }
    }
    for (final h in order.history) {
      if (isWithinRange(h.at, start, end)) remember(h.byEmployeeId, h.byName);
    }
  }

  int createdBy(String id) =>
      createdOrders.where((o) => o.createdBy == id).length;

  final ids = <String>{
    ...names.keys,
    ...deliveryStats.keys,
    ...washLog.map((e) => e.byEmployeeId),
    ...packLog.map((e) => e.byEmployeeId),
  }..removeWhere((id) => id.isEmpty);

  final days = <EmployeeDay>[];
  for (final id in ids) {
    final day = EmployeeDay(
      id: id,
      name: names[id] ?? 'Xodim',
      sections: sections[id] ?? const {},
      createdOrders: createdBy(id),
      washed: aggregateByProduct(
          washLog.where((e) => e.byEmployeeId == id).toList()),
      packaged: aggregateByProduct(
          packLog.where((e) => e.byEmployeeId == id).toList()),
      delivery: deliveryStats[id] ?? const DeliveryStats(),
    );
    if (!day.isEmpty) days.add(day);
  }

  // Dastavchiklar birinchi (ularda pul bor - eng muhimi), keyin qolganlar
  // ism bo'yicha.
  days.sort((a, b) {
    if (a.isDriver != b.isDriver) return a.isDriver ? -1 : 1;
    return a.name.compareTo(b.name);
  });

  return DailyReport(
    day: day,
    income: incomeForRange(orders, start, end),
    expenseTotal: expenseTotal,
    newDebt: deliveredOrders.fold<double>(0, (sum, o) => sum + o.debtAmount),
    discount:
        deliveredOrders.fold<double>(0, (sum, o) => sum + o.discountAmount),
    createdOrders: createdOrders,
    deliveredOrders: deliveredOrders,
    returnedOrders: orders
        .where((o) =>
            o.returnedAt != null && isWithinRange(o.returnedAt!, start, end))
        .toList()
      ..sort((a, b) => a.returnedAt!.compareTo(b.returnedAt!)),
    employees: days,
    washed: aggregateByProduct(washLog),
    packaged: aggregateByProduct(packLog),
  );
}
