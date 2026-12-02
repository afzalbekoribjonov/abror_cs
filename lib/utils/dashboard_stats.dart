import '../models/employee.dart';
import '../models/expense.dart';
import '../models/item_status.dart';
import '../models/measure_unit.dart';
import '../models/order.dart';
import '../models/order_item.dart';
import '../models/order_status.dart';
import 'daily_report.dart';
import 'date_utils.dart';
import 'delivery_stats.dart';
import 'money.dart';
import 'wash_stats.dart';

// ---------------------------------------------------------------------------
// Ish jarayoni - hozirgi faol buyurtmalar
// ---------------------------------------------------------------------------

/// Bir guruh xizmatning hajmi: soni va birliklar bo'yicha jami
/// (masalan 14 ta xizmat · 86.5 m² · 3 dona).
class ItemVolume {
  const ItemVolume({required this.itemCount, required this.volumes});

  static const empty = ItemVolume(itemCount: 0, volumes: []);

  final int itemCount;
  final List<WashVolume> volumes;

  bool get isEmpty => itemCount == 0;

  /// Asosiy birlik (m²) bo'yicha jami - kartadagi katta raqam uchun.
  double get squareMeters => volumes
      .where((v) => v.unit == MeasureUnit.m2)
      .fold<double>(0, (sum, v) => sum + v.quantity);

  /// "86.5 m² · 3 dona · 12 kg". Hajmi bo'lmasa bo'sh.
  String get label =>
      volumes.map((v) => formatVolume(v.quantity, v.unit)).join(' · ');
}

/// Xizmatlarni birlik bo'yicha jamlaydi. O'lchanmagan xizmatlar sonda
/// hisoblanadi, hajmda emas.
ItemVolume volumeOfItems(Iterable<OrderItem> items) {
  final byUnit = <MeasureUnit, ({double quantity, int count})>{};
  var count = 0;
  for (final item in items) {
    count++;
    final unit = item.unit;
    if (unit == null || item.quantity <= 0) continue;
    final current = byUnit[unit];
    byUnit[unit] = (
      quantity: (current?.quantity ?? 0) + item.quantity,
      count: (current?.count ?? 0) + 1,
    );
  }
  return ItemVolume(
    itemCount: count,
    volumes: [
      for (final unit in MeasureUnit.values)
        if ((byUnit[unit]?.quantity ?? 0) > 0)
          WashVolume(
            unit: unit,
            quantity: byUnit[unit]!.quantity,
            itemCount: byUnit[unit]!.count,
          ),
    ],
  );
}

/// Ish jarayonidagi (topshirilmagan, bekor qilinmagan) buyurtmami.
/// Omborxonadagilar bu yerga kirmaydi - ular alohida ko'rsatiladi.
bool isActiveOrder(Order order) =>
    order.status == OrderStatus.olibKelish ||
    order.status == OrderStatus.ishniBoshlash ||
    order.status == OrderStatus.yuvishda ||
    order.status == OrderStatus.yetgazishgaTayyor;

/// Xizmat hozir yuvish bosqichidami (navbatda, yuvilmoqda yoki qayta
/// yuvilmoqda).
bool _inWashing(OrderItem i) =>
    !i.isDelivered &&
    (i.status == ItemStatus.yuvilmoqda || i.status == ItemStatus.qaytaYuvildi);

bool _inPackaging(OrderItem i) =>
    !i.isDelivered && i.status == ItemStatus.qadoqlashda;

bool _isReady(OrderItem i) => !i.isDelivered && i.status == ItemStatus.tayyor;

/// Hozirgi ish jarayonining to'liq holati.
class DashboardPipeline {
  const DashboardPipeline({
    required this.active,
    required this.pickup,
    required this.washing,
    required this.packaging,
    required this.ready,
    required this.rework,
    required this.overdue,
    required this.washingVolume,
    required this.packagingVolume,
    required this.readyVolume,
    required this.reworkVolume,
  });

  /// Barcha faol buyurtmalar.
  final List<Order> active;

  /// Mijozdan olib kelinishi kerak.
  final List<Order> pickup;

  /// Kamida bitta xizmati yuvish bosqichida (yoki xizmati hali
  /// qo'shilmagan, sexdagi buyurtma).
  final List<Order> washing;

  /// Kamida bitta xizmati qadoqlanmoqda.
  final List<Order> packaging;

  /// Kamida bitta xizmati tayyor va topshirilmagan.
  final List<Order> ready;

  /// Qayta yuvilayotgan xizmati bor.
  final List<Order> rework;

  /// Topshirish muddati o'tib ketgan.
  final List<Order> overdue;

  final ItemVolume washingVolume;
  final ItemVolume packagingVolume;
  final ItemVolume readyVolume;
  final ItemVolume reworkVolume;

  /// Faol buyurtmalarning umumiy narxi.
  double get activeTotal =>
      som(active.fold<double>(0, (sum, o) => sum + o.totalPrice));

  /// Faol buyurtmalardagi hali olinmagan pul.
  double get activeRemaining =>
      som(active.fold<double>(0, (sum, o) => sum + o.remainingAmount));
}

DashboardPipeline pipelineOf(List<Order> orders, DateTime now) {
  final active = orders.where(isActiveOrder).toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final today = startOfDay(now);

  final washingItems = <OrderItem>[];
  final packagingItems = <OrderItem>[];
  final readyItems = <OrderItem>[];
  final reworkItems = <OrderItem>[];
  final washing = <Order>[];
  final packaging = <Order>[];
  final ready = <Order>[];
  final rework = <Order>[];
  final overdue = <Order>[];

  for (final order in active) {
    final inWorkshop = order.status.isInWorkshop ||
        order.status == OrderStatus.yetgazishgaTayyor;
    if (inWorkshop) {
      final w = order.items.where(_inWashing).toList();
      final p = order.items.where(_inPackaging).toList();
      final r = order.items.where(_isReady).toList();
      final rw = order.items
          .where((i) => !i.isDelivered && i.status == ItemStatus.qaytaYuvildi)
          .toList();
      // Xizmati hali qo'shilmagan sexdagi buyurtma ham yuvish ishiga kiradi.
      if (w.isNotEmpty || (order.items.isEmpty && order.status.isInWorkshop)) {
        washing.add(order);
      }
      if (p.isNotEmpty) packaging.add(order);
      if (r.isNotEmpty) ready.add(order);
      if (rw.isNotEmpty) rework.add(order);
      washingItems.addAll(w);
      packagingItems.addAll(p);
      readyItems.addAll(r);
      reworkItems.addAll(rw);
    }

    final deadline = order.deadline;
    if (deadline != null &&
        startOfDay(DateTime.fromMillisecondsSinceEpoch(deadline))
            .isBefore(today)) {
      overdue.add(order);
    }
  }

  return DashboardPipeline(
    active: active,
    pickup: active.where((o) => o.status == OrderStatus.olibKelish).toList(),
    washing: washing,
    packaging: packaging,
    ready: ready,
    rework: rework,
    overdue: overdue
      ..sort((a, b) => (a.deadline ?? 0).compareTo(b.deadline ?? 0)),
    washingVolume: volumeOfItems(washingItems),
    packagingVolume: volumeOfItems(packagingItems),
    readyVolume: volumeOfItems(readyItems),
    reworkVolume: volumeOfItems(reworkItems),
  );
}

// ---------------------------------------------------------------------------
// Haftalik dinamika
// ---------------------------------------------------------------------------

/// Bitta kunning asosiy ko'rsatkichlari - haftalik grafik uchun.
class DayPoint {
  const DayPoint({
    required this.day,
    required this.washed,
    required this.income,
  });

  final DateTime day;

  /// Shu kuni yuvilgan hajm.
  final ItemVolume washed;

  /// Shu kuni olingan pul (naqd + karta).
  final double income;
}

/// Oxirgi [days] kun (bugun bilan) - eng eskisi birinchi.
///
/// [orders] - shu davrning buyurtmalari (faol + davrda yaratilgan,
/// topshirilgan yoki pul to'langan).
List<DayPoint> trendOf(List<Order> orders, DateTime today, {int days = 7}) {
  final first = startOfDay(today).subtract(Duration(days: days - 1));
  return [
    for (var i = 0; i < days; i++)
      () {
        final day = DateTime(first.year, first.month, first.day + i);
        final end = endOfDay(day);
        return DayPoint(
          day: day,
          washed: _volume(
              workLogForRange(orders, day, end, stage: WorkStage.yuvildi)),
          income: incomeForRange(orders, day, end).total,
        );
      }(),
  ];
}

/// Hafta kunining qisqa nomi ("Du", "Se", ...).
String weekdayShort(DateTime d) =>
    const ['Du', 'Se', 'Ch', 'Pa', 'Ju', 'Sh', 'Ya'][d.weekday - 1];

/// Ixcham summa - grafik ustunlari uchun: "1.3 mln", "850 ming".
String compactSom(double value) {
  final v = value.abs();
  if (v >= 1000000) {
    final m = v / 1000000;
    return '${m >= 10 ? m.toStringAsFixed(0) : m.toStringAsFixed(1)} mln';
  }
  if (v >= 1000) return '${(v / 1000).round()} ming';
  return v.toStringAsFixed(0);
}

/// Ixcham hajm: "38", "38.5".
String compactQuantity(double value) =>
    value >= 100 || value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);

// ---------------------------------------------------------------------------
// Kunlik ish
// ---------------------------------------------------------------------------

/// Qayta yuvishga qaytarilgan xizmatlar - HAR BIR qaytarish alohida
/// sanaladi (bitta xizmat ikki marta qaytsa - ikkita yozuv). Bu sifat
/// ko'rsatkichi, ish hajmi emas.
List<WorkLogEntry> reworkLogForRange(
  List<Order> orders,
  DateTime start,
  DateTime end,
) {
  final result = <WorkLogEntry>[];
  for (final order in orders) {
    final byKey = {for (final i in order.items) i.key: i};
    for (final h in order.history) {
      if (h.type != 'item_status_changed') continue;
      if (h.toStatus != ItemStatus.qaytaYuvildi.key) continue;
      if (!isWithinRange(h.at, start, end)) continue;
      final item = h.itemKey == null
          ? order.items
              .where((i) => i.productName == h.itemProductName)
              .firstOrNull
          : byKey[h.itemKey];
      if (item == null) continue;
      result.add(WorkLogEntry(
        order: order,
        item: item,
        at: h.at,
        byName: h.byName,
        byEmployeeId: h.byEmployeeId,
      ));
    }
  }
  result.sort((a, b) => b.at.compareTo(a.at));
  return result;
}

/// Bitta xodimning kunlik ishi - hajmlari bilan.
class EmployeeWork {
  const EmployeeWork({
    required this.day,
    required this.washLog,
    required this.packLog,
  });

  final EmployeeDay day;
  final List<WorkLogEntry> washLog;
  final List<WorkLogEntry> packLog;

  String get id => day.id;
  String get name => day.name;

  ItemVolume get washed => _volume(washLog);
  ItemVolume get packaged => _volume(packLog);
}

ItemVolume _volume(List<WorkLogEntry> log) =>
    volumeOfItems(log.map((e) => e.item));

// ---------------------------------------------------------------------------
// Xizmatlar bo'yicha kunlik statistika
// ---------------------------------------------------------------------------

/// Bitta xizmat turining ("Gilam", "Parda") bir kunlik ko'rsatkichlari.
class ServiceDayStats {
  const ServiceDayStats({
    required this.name,
    required this.orders,
    required this.orderedItems,
    required this.arrived,
    required this.washed,
    required this.packaged,
  });

  final String name;

  /// Shu kuni ochilgan va shu xizmat bor buyurtmalar soni.
  final int orders;

  /// O'sha buyurtmalardagi shu xizmat soni (bir buyurtmada bir nechta
  /// gilam bo'lishi mumkin).
  final int orderedItems;

  /// Shu kuni sexga kelgan (olib kelingan yoki mijoz o'zi keltirgan).
  final ItemVolume arrived;

  /// Shu kuni yuvilgan.
  final ItemVolume washed;

  /// Shu kuni qadoqlangan.
  final ItemVolume packaged;

  int get _activity =>
      orderedItems + arrived.itemCount + washed.itemCount + packaged.itemCount;
}

/// Buyurtma sexga kirgan payt: olib kelinganda - "Olib kelish → Yuvishda"
/// o'tishi, mijoz o'zi keltirganda - yaratilgan payt. Hali sexga kirmagan
/// bo'lsa null.
int? workshopArrivalOf(Order order) {
  if (order.arrivedAt != null) return order.arrivedAt;
  final pickup = pickupEntryOf(order);
  if (pickup != null) return pickup.at;
  for (final h in order.history) {
    if (h.type == 'order_created') {
      return h.toStatus == OrderStatus.olibKelish.key ? null : order.createdAt;
    }
  }
  // Tarixsiz eski yozuv - o'zi kelgan mijoz deb hisoblanadi.
  return order.deliveryType == DeliveryType.oziKeldi ? order.createdAt : null;
}

/// Kun davomida har bir xizmat turi bo'yicha: nechta buyurtma olindi,
/// nechtasi sexga keldi, qancha yuvildi va qadoqlandi.
///
/// [washLog] / [packLog] - shu kunning ish yozuvlari (qarang:
/// [workLogForRange]). Faolligi eng ko'p xizmat birinchi; shu kuni hech
/// narsa bo'lmagan xizmat ro'yxatga kirmaydi.
List<ServiceDayStats> serviceStatsOf({
  required List<Order> orders,
  required DateTime day,
  required List<WorkLogEntry> washLog,
  required List<WorkLogEntry> packLog,
  DateTime? until,
}) {
  final start = startOfDay(day);
  final end = until ?? endOfDay(day);

  // Bir xil xizmat turli yozilgan bo'lishi mumkin ("Gilam", "gilam ") -
  // kalit tozalangan nom. Ko'rinishi uchun bosh harf bilan yozilgani
  // afzal; bunday variant bo'lmasa birinchi harfi kattalashtiriladi.
  final names = <String, String>{};
  String keyOf(String raw) {
    final name = raw.trim().isEmpty ? 'Xizmat' : raw.trim();
    final key = name.toLowerCase();
    final current = names[key];
    if (current == null ||
        (current[0] == current[0].toLowerCase() &&
            name[0] != name[0].toLowerCase())) {
      names[key] = name;
    }
    return key;
  }

  String display(String name) => name[0].toUpperCase() + name.substring(1);

  final orderIds = <String, Set<int>>{};
  final ordered = <String, int>{};
  final arrived = <String, List<OrderItem>>{};
  final washed = <String, List<OrderItem>>{};
  final packaged = <String, List<OrderItem>>{};

  for (final order in orders) {
    if (order.isCancelled) continue;
    if (isWithinRange(order.createdAt, start, end)) {
      for (final item in order.items) {
        final key = keyOf(item.productName);
        (orderIds[key] ??= <int>{}).add(order.id);
        ordered[key] = (ordered[key] ?? 0) + 1;
      }
    }
    final arrival = workshopArrivalOf(order);
    if (arrival != null && isWithinRange(arrival, start, end)) {
      for (final item in order.items) {
        (arrived[keyOf(item.productName)] ??= []).add(item);
      }
    }
  }
  for (final e in washLog) {
    if (e.order.isCancelled) continue;
    (washed[keyOf(e.item.productName)] ??= []).add(e.item);
  }
  for (final e in packLog) {
    if (e.order.isCancelled) continue;
    (packaged[keyOf(e.item.productName)] ??= []).add(e.item);
  }

  final result = [
    for (final key in names.keys)
      ServiceDayStats(
        name: display(names[key]!),
        orders: orderIds[key]?.length ?? 0,
        orderedItems: ordered[key] ?? 0,
        arrived: volumeOfItems(arrived[key] ?? const []),
        washed: volumeOfItems(washed[key] ?? const []),
        packaged: volumeOfItems(packaged[key] ?? const []),
      ),
  ]..sort((a, b) {
      final byActivity = b._activity.compareTo(a._activity);
      return byActivity != 0
          ? byActivity
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return result;
}

/// Bosh sahifadagi kunlik ko'rsatkichlar.
class DashboardDay {
  const DashboardDay({
    required this.report,
    required this.washLog,
    required this.packLog,
    required this.reworkLog,
    required this.employees,
    this.services = const [],
  });

  /// Kunlik hisobot (pul, buyurtmalar, xodimlar) - "Bugungi hisobot"
  /// cheki bilan aynan bir xil raqamlar.
  final DailyReport report;

  /// Shu kuni yuvilgan / qadoqlangan / qayta yuvishga qaytarilgan.
  final List<WorkLogEntry> washLog;
  final List<WorkLogEntry> packLog;
  final List<WorkLogEntry> reworkLog;

  /// Ish qilgan xodimlar - eng ko'p yuvgani birinchi.
  final List<EmployeeWork> employees;

  /// Xizmat turlari bo'yicha kunlik ko'rsatkichlar.
  final List<ServiceDayStats> services;

  ItemVolume get washed => _volume(washLog);
  ItemVolume get packaged => _volume(packLog);
}

DashboardDay dashboardDayOf({
  required List<Order> orders,
  required List<Expense> expenses,
  required List<Employee> employees,
  required DateTime day,
  DateTime? until,
}) {
  final start = startOfDay(day);
  final end = until ?? endOfDay(day);
  final report = buildDailyReport(
    orders: orders,
    expenses: expenses,
    employees: employees,
    day: day,
    until: until,
  );
  final washLog = workLogForRange(orders, start, end, stage: WorkStage.yuvildi);
  final packLog =
      workLogForRange(orders, start, end, stage: WorkStage.qadoqlandi);

  final works = [
    for (final d in report.employees)
      EmployeeWork(
        day: d,
        washLog: washLog.where((e) => e.byEmployeeId == d.id).toList(),
        packLog: packLog.where((e) => e.byEmployeeId == d.id).toList(),
      ),
  ]..sort((a, b) {
      final byWash = b.washed.squareMeters.compareTo(a.washed.squareMeters);
      if (byWash != 0) return byWash;
      final byCount = (b.washLog.length + b.packLog.length)
          .compareTo(a.washLog.length + a.packLog.length);
      return byCount != 0 ? byCount : a.name.compareTo(b.name);
    });

  return DashboardDay(
    report: report,
    washLog: washLog,
    packLog: packLog,
    reworkLog: reworkLogForRange(orders, start, end),
    employees: works,
    services: serviceStatsOf(
      orders: orders,
      day: day,
      washLog: washLog,
      packLog: packLog,
      until: until,
    ),
  );
}
