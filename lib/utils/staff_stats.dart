import '../models/employee.dart';
import '../models/measure_unit.dart';
import '../models/order.dart';
import '../models/order_item.dart';
import '../models/order_status.dart';
import '../models/payroll.dart';
import '../models/work_section.dart';
import 'date_utils.dart';
import 'delivery_stats.dart';
import 'wash_stats.dart';

// ---------------------------------------------------------------------------
// Hajm
// ---------------------------------------------------------------------------

/// Ixcham son: "38", "38.5"; 100 dan katta bo'lsa butun - "148".
String compactNumber(double value) {
  if (value >= 100 || value == value.roundToDouble()) {
    return value.toStringAsFixed(0);
  }
  final text = value.toStringAsFixed(2);
  // "38.50" -> "38.5", "38.25" o'zgarmaydi.
  return text.replaceFirst(RegExp(r'0$'), '');
}

/// Hajmni o'z birligida yozadi: "48.5 m²", "12 m", "6 kg", "3 dona",
/// "2 ta kichik", "1 ta katta".
String formatUnitVolume(double value, MeasureUnit unit) {
  final n = compactNumber(value);
  return switch (unit) {
    MeasureUnit.kichik => '$n ta kichik',
    MeasureUnit.katta => '$n ta katta',
    _ => '$n ${unit.short}',
  };
}

/// Hajmlar ro'yxati bir qatorda: "48.5 m² · 6 kg · 2 ta kichik".
String volumeSummary(WashStats stats) =>
    stats.volumes.map((v) => formatUnitVolume(v.quantity, v.unit)).join(' · ');

extension WashStatsX on WashStats {
  /// Asosiy birlik (m²) bo'yicha jami - ro'yxatdagi katta raqam uchun.
  double get squareMeters => volumes
      .where((v) => v.unit == MeasureUnit.m2)
      .fold<double>(0, (sum, v) => sum + v.quantity);
}

// ---------------------------------------------------------------------------
// Yuvuvchi va qadoqlovchi
// ---------------------------------------------------------------------------

/// Bitta yuvuvchi (yoki qadoqlovchi)ning tanlangan davrdagi ishi.
class WorkerStats {
  WorkerStats({
    required this.employeeId,
    required this.name,
    required this.entries,
    required this.reworkEntries,
    required this.earnings,
    required this.payByEntry,
  });

  final String employeeId;
  final String name;

  /// Ishbayiga kiradigan bajarilgan ishlar - eng so'nggisi birinchi.
  final List<WorkLogEntry> entries;

  /// Qayta yuvishlar (faqat yuvishda) - hajm va ishbayiga kirmaydi.
  final List<WorkLogEntry> reworkEntries;

  /// Shu davrdagi ishbay jami.
  final double earnings;

  /// Har bir ish uchun yozilgan summa (ro'yxatda ko'rsatish uchun).
  final Map<WorkLogEntry, double> payByEntry;

  late final WashStats volume = aggregateWorkLog(entries);

  int get itemCount => entries.length;
  bool get isIdle => entries.isEmpty && reworkEntries.isEmpty;
}

/// Tanlangan davrdagi yuvuvchilar ([WorkStage.yuvildi]) yoki
/// qadoqlovchilar ([WorkStage.qadoqlandi]) ro'yxati.
///
/// Ish uni BAJARGAN xodimga yoziladi: yuvish - "Yuvildi" tugmasini
/// bosganga, qadoqlash - "Qadoqlandi" ni bosganga (xizmatni qo'shgan
/// yoki o'lchagan odamga emas).
///
/// Ro'yxatga kiradi: tegishli bo'lim vakolati bor faol xodimlar (ish
/// qilmagan bo'lsa ham - kim ishlamaganini ko'rish ham muhim) va shu
/// davrda haqiqatda ish qilgan har qanday odam (vakolati keyin olib
/// tashlangan xodim yoki boshqaruvchi - bajarilgan ish yo'qolmasligi
/// kerak).
///
/// Tartib: ishbay, keyin m², keyin xizmatlar soni bo'yicha kamayish.
List<WorkerStats> workerStatsFor({
  required List<Order> orders,
  required List<Employee> employees,
  required Payroll payroll,
  required DateTime start,
  required DateTime end,
  required WorkStage stage,
}) {
  final isWash = stage == WorkStage.yuvildi;
  final section = isWash ? WorkSection.yuvish : WorkSection.qadoqlash;
  final log = workLogForRange(orders, start, end, stage: stage);
  final rework =
      isWash ? rewashLogForRange(orders, start, end) : const <WorkLogEntry>[];

  final paidBy = <String, List<WorkLogEntry>>{};
  final reworkBy = <String, List<WorkLogEntry>>{};
  final names = <String, String>{};
  for (final e in log) {
    if (e.byEmployeeId.isEmpty) continue;
    (paidBy[e.byEmployeeId] ??= []).add(e);
    if (e.byName.isNotEmpty) names.putIfAbsent(e.byEmployeeId, () => e.byName);
  }
  for (final e in rework) {
    if (e.byEmployeeId.isEmpty) continue;
    (reworkBy[e.byEmployeeId] ??= []).add(e);
    if (e.byName.isNotEmpty) names.putIfAbsent(e.byEmployeeId, () => e.byName);
  }

  final ids = <String>{...paidBy.keys, ...reworkBy.keys};
  for (final emp in employees) {
    if (emp.fullName.isNotEmpty) names[emp.id] = emp.fullName;
    if (emp.active && emp.sections.contains(section)) ids.add(emp.id);
  }

  final result = <WorkerStats>[];
  for (final id in ids) {
    final paid = paidBy[id] ?? const <WorkLogEntry>[];
    final pay = <WorkLogEntry, double>{};
    var earnings = 0.0;
    for (final e in paid) {
      final amount = isWash
          ? payroll.washPay(e.item, e.at)
          : payroll.packPay(e.item, e.at);
      pay[e] = amount;
      earnings += amount;
    }
    result.add(WorkerStats(
      employeeId: id,
      name: (names[id] ?? '').isEmpty ? 'Xodim' : names[id]!,
      entries: paid,
      reworkEntries: reworkBy[id] ?? const [],
      earnings: earnings,
      payByEntry: pay,
    ));
  }

  result.sort((a, b) {
    final byPay = b.earnings.compareTo(a.earnings);
    if (byPay != 0) return byPay;
    final byArea = b.volume.squareMeters.compareTo(a.volume.squareMeters);
    if (byArea != 0) return byArea;
    final byCount = b.itemCount.compareTo(a.itemCount);
    if (byCount != 0) return byCount;
    final byRework = b.reworkEntries.length.compareTo(a.reworkEntries.length);
    return byRework != 0 ? byRework : a.name.compareTo(b.name);
  });
  return result;
}

/// Butun jamoa bo'yicha jami.
class WorkerTotals {
  WorkerTotals(List<WorkerStats> stats)
      : volume = aggregateWorkLog([for (final s in stats) ...s.entries]),
        earnings = stats.fold<double>(0, (sum, s) => sum + s.earnings),
        reworks = stats.fold<int>(0, (sum, s) => sum + s.reworkEntries.length),
        working = stats.where((s) => s.entries.isNotEmpty).length,
        total = stats.length;

  final WashStats volume;
  final double earnings;
  final int reworks;

  /// Shu davrda ish qilgan xodimlar soni.
  final int working;

  /// Ro'yxatdagi barcha xodimlar.
  final int total;
}

// ---------------------------------------------------------------------------
// Dastavchi
// ---------------------------------------------------------------------------

/// Mijozga topshirilgan bitta xizmat: qachon, kim tomonidan.
class HandedItem {
  const HandedItem({
    required this.order,
    required this.item,
    required this.at,
    required this.byEmployeeId,
    required this.partial,
  });

  final Order order;
  final OrderItem item;
  final int at;
  final String byEmployeeId;

  /// Buyurtma to'liq yopilishidan oldin (qismlab) topshirilgan.
  final bool partial;
}

/// Tanlangan davrda topshirilgan barcha xizmatlar.
///
/// Har bir topshirilgan xizmatda topshirish vaqti va xodimi xizmatning
/// o'zida yozilgan. Eski (bunday maydonsiz) yozuvlarda esa xizmat
/// buyurtma "Yetgazildi" bo'lgan paytda, shu buyurtmani yopgan xodim
/// tomonidan topshirilgan hisoblanadi.
///
/// "Qismlab" - buyurtma yopilishidan OLDIN topshirilgan xizmat.
List<HandedItem> handedItemsInRange(
  List<Order> orders,
  DateTime start,
  DateTime end,
) {
  final result = <HandedItem>[];
  for (final order in orders) {
    final delivered = order.status == OrderStatus.yetgazildi;
    final closer = delivered ? deliveryEntryOf(order)?.byEmployeeId ?? '' : '';
    final closedAt = delivered ? order.deliveredAt : null;
    for (final item in order.items) {
      final int? at;
      final String by;
      if ((item.deliveredBy ?? '').isNotEmpty && item.deliveredAt != null) {
        at = item.deliveredAt;
        by = item.deliveredBy!;
      } else if (delivered) {
        at = closedAt;
        by = closer;
      } else {
        continue;
      }
      if (at == null || by.isEmpty || !isWithinRange(at, start, end)) {
        continue;
      }
      result.add(HandedItem(
        order: order,
        item: item,
        at: at,
        byEmployeeId: by,
        partial: closedAt == null || at < closedAt,
      ));
    }
  }
  result.sort((a, b) => b.at.compareTo(a.at));
  return result;
}

/// Bitta dastavchining tanlangan davrdagi ishi.
class DriverStats {
  DriverStats({
    required this.employeeId,
    required this.name,
    required this.money,
    required this.pickedUp,
    required this.delivered,
    required this.handed,
    required this.earnings,
  });

  final String employeeId;
  final String name;

  /// Olib kelgani, yetkazgani va shu davrda olgan puli (naqd/karta).
  final DeliveryStats money;

  /// Sexga olib kelgan buyurtmalari.
  final List<Order> pickedUp;

  /// To'liq yetkazib bergan buyurtmalari.
  final List<Order> delivered;

  /// Mijozga topshirgan xizmatlari (qismlab topshirilganlari bilan).
  final List<HandedItem> handed;

  /// Topshirilgan xizmatlar ulushidan ishbay.
  final double earnings;

  /// Topshirgan xizmatlarining umumiy narxi.
  double get handedValue =>
      handed.fold<double>(0, (sum, h) => sum + h.item.price);

  /// Qismlab topshirish holatlari (buyurtma bo'yicha).
  int get partialHandovers =>
      handed.where((h) => h.partial).map((h) => h.order.id).toSet().length;

  double get cash => money.cashTotal;
  double get card => money.cardTotal;
  double get moneyTotal => money.moneyTotal;

  bool get isIdle =>
      pickedUp.isEmpty &&
      delivered.isEmpty &&
      handed.isEmpty &&
      moneyTotal <= 0;
}

/// Dastavchilar ro'yxati - Yetgazma vakolati bor faol xodimlar va shu
/// davrda haqiqatda olib kelgan, yetkazgan yoki xizmat topshirgan har
/// qanday odam (vakolati keyin olib tashlangan bo'lsa ham).
///
/// Tartib: olgan puli, keyin topshirilgan xizmatlar narxi bo'yicha.
List<DriverStats> driverStatsFor({
  required List<Order> orders,
  required List<Employee> employees,
  required Payroll payroll,
  required DateTime start,
  required DateTime end,
}) {
  final money = deliveryStatsByEmployee(orders, start, end);
  final handed = handedItemsInRange(orders, start, end);

  final pickedUp = <String, List<Order>>{};
  final delivered = <String, List<Order>>{};
  final names = <String, String>{};
  void name(String id, String? value) {
    if (id.isEmpty || value == null || value.trim().isEmpty) return;
    names.putIfAbsent(id, () => value.trim());
  }

  for (final order in orders) {
    final pickup = pickupEntryOf(order);
    if (pickup != null &&
        pickup.byEmployeeId.isNotEmpty &&
        isWithinRange(pickup.at, start, end)) {
      (pickedUp[pickup.byEmployeeId] ??= []).add(order);
      name(pickup.byEmployeeId, pickup.byName);
    }
    if (order.deliveredAt != null &&
        isWithinRange(order.deliveredAt!, start, end)) {
      final entry = deliveryEntryOf(order);
      if (entry != null && entry.byEmployeeId.isNotEmpty) {
        (delivered[entry.byEmployeeId] ??= []).add(order);
        name(entry.byEmployeeId, entry.byName);
      }
    }
    for (final payment in order.payments) {
      name(payment.byEmployeeId, payment.byName);
    }
  }
  for (final h in handed) {
    name(h.byEmployeeId, h.item.deliveredByName);
  }

  // Faqat pul olgan (masalan oldindan to'lov olgan dispetcher) odam
  // dastavchi emas - u "Dispetcherlar" sahifasida ko'rinadi.
  final ids = <String>{
    ...pickedUp.keys,
    ...delivered.keys,
    ...handed.map((h) => h.byEmployeeId),
  };
  for (final emp in employees) {
    if (emp.fullName.isNotEmpty) names[emp.id] = emp.fullName;
    if (emp.active && emp.sections.contains(WorkSection.yetgazma)) {
      ids.add(emp.id);
    }
  }
  ids.removeWhere((id) => id.isEmpty);

  final result = <DriverStats>[];
  for (final id in ids) {
    final mine = handed.where((h) => h.byEmployeeId == id).toList();
    final earnings = mine.fold<double>(
        0, (sum, h) => sum + payroll.deliveryPay(h.item, h.at));
    result.add(DriverStats(
      employeeId: id,
      name: (names[id] ?? '').isEmpty ? 'Xodim' : names[id]!,
      money: money[id] ?? const DeliveryStats(),
      pickedUp: (pickedUp[id] ?? [])
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      delivered: (delivered[id] ?? [])
        ..sort((a, b) => b.deliveredAt!.compareTo(a.deliveredAt!)),
      handed: mine,
      earnings: earnings,
    ));
  }

  result.sort((a, b) {
    final byMoney = b.moneyTotal.compareTo(a.moneyTotal);
    if (byMoney != 0) return byMoney;
    final byValue = b.handedValue.compareTo(a.handedValue);
    if (byValue != 0) return byValue;
    final byWork = (b.pickedUp.length + b.delivered.length)
        .compareTo(a.pickedUp.length + a.delivered.length);
    return byWork != 0 ? byWork : a.name.compareTo(b.name);
  });
  return result;
}

/// Kunlar bo'yicha guruhlash (eng yangi kun birinchi) - oylik ko'rinishda
/// batafsil sahifadagi ro'yxat uchun.
List<MapEntry<DateTime, List<T>>> groupByDay<T>(
  List<T> items,
  int Function(T item) atOf,
) {
  final map = <DateTime, List<T>>{};
  for (final item in items) {
    final day = startOfDay(DateTime.fromMillisecondsSinceEpoch(atOf(item)));
    (map[day] ??= []).add(item);
  }
  return map.entries.toList()..sort((a, b) => b.key.compareTo(a.key));
}
