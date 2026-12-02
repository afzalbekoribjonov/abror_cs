import '../models/finance.dart';
import '../models/order.dart';
import '../models/payroll.dart';
import 'dashboard_stats.dart';
import 'date_utils.dart';
import 'delivery_stats.dart';
import 'money.dart';
import 'staff_stats.dart';
import 'wash_stats.dart';

// ---------------------------------------------------------------------------
// Ishbay
// ---------------------------------------------------------------------------

/// Xodimning davrdagi ishbayi - qaysi ishdan qancha.
class IshbayBreakdown {
  const IshbayBreakdown({this.wash = 0, this.pack = 0, this.delivery = 0});

  static const zero = IshbayBreakdown();

  final double wash;
  final double pack;
  final double delivery;

  double get total => som(wash + pack + delivery);

  IshbayBreakdown operator +(IshbayBreakdown o) => IshbayBreakdown(
        wash: wash + o.wash,
        pack: pack + o.pack,
        delivery: delivery + o.delivery,
      );
}

/// Har bir xodimning davrdagi ishbayi: yuvgani, qadoqlagani va mijozga
/// topshirgan xizmatlari ulushi. Ish uni bajargan xodimga yoziladi
/// (qarang: [workerStatsFor], [driverStatsFor]).
Map<String, IshbayBreakdown> ishbayByEmployee({
  required List<Order> orders,
  required Payroll payroll,
  required DateTime start,
  required DateTime end,
}) {
  final result = <String, IshbayBreakdown>{};
  void add(String id, IshbayBreakdown b) {
    if (id.isEmpty) return;
    result[id] = (result[id] ?? IshbayBreakdown.zero) + b;
  }

  if (!payroll.isConfigured) return result;
  for (final e
      in workLogForRange(orders, start, end, stage: WorkStage.yuvildi)) {
    add(e.byEmployeeId, IshbayBreakdown(wash: payroll.washPay(e.item, e.at)));
  }
  for (final e
      in workLogForRange(orders, start, end, stage: WorkStage.qadoqlandi)) {
    add(e.byEmployeeId, IshbayBreakdown(pack: payroll.packPay(e.item, e.at)));
  }
  for (final h in handedItemsInRange(orders, start, end)) {
    add(h.byEmployeeId,
        IshbayBreakdown(delivery: payroll.deliveryPay(h.item, h.at)));
  }
  return result;
}

// ---------------------------------------------------------------------------
// Oylik hisob
// ---------------------------------------------------------------------------

enum SalaryStatus {
  /// Oy hali tugamagan, hisob davom etmoqda.
  current('Joriy oy'),

  /// Hammasi berilgan.
  paid('To\'landi'),

  /// Bir qismi berilgan, qoldiq bor.
  partial('Qisman to\'landi'),

  /// Oy tugagan, hali hech narsa berilmagan.
  unpaid('To\'lanmagan'),

  /// Hisoblangandan ko'p berilgan.
  debt('Qarzdor'),

  /// Hisoblanadigan narsa yo'q.
  none('Hisob yo\'q');

  const SalaryStatus(this.label);

  final String label;
}

/// Xodimning bir oylik hisobi.
///
/// Hisoblangan = qat'iy oylik + ishbay + bonus + mukofot − jarima.
/// Qoldiq = hisoblangan + o'tgan oydan o'tgan qoldiq − (avanslar + oylik
/// to'lovlari). Qoldiq manfiy bo'lsa - xodim qarzdor.
class SalarySummary {
  const SalarySummary({
    required this.month,
    required this.fixed,
    required this.ishbay,
    required this.carryIn,
    required this.data,
    required this.now,
  });

  /// Oyning 1-kuni.
  final DateTime month;
  final double fixed;
  final IshbayBreakdown ishbay;

  /// O'tgan oy yopilganda qolgan summa: musbat - berilmagan qoldiq,
  /// manfiy - xodimning qarzi.
  final double carryIn;
  final EmployeeMonth data;
  final DateTime now;

  double get bonus => data.sumOf(SalaryEntryType.bonus);
  double get reward => data.sumOf(SalaryEntryType.reward);
  double get fine => data.sumOf(SalaryEntryType.fine);
  double get advances => data.sumOf(SalaryEntryType.advance);
  double get payouts => data.sumOf(SalaryEntryType.salary);

  /// Shu oy uchun hisoblangan pul.
  double get earned => som(fixed + ishbay.total + bonus + reward - fine);

  /// Xodimga berilgan pul (avans + oylik).
  double get paid => som(advances + payouts);

  /// Berilishi kerak bo'lgan qoldiq (manfiy - xodim qarzdor).
  double get balance => som(earned + carryIn - paid);

  bool get isDebt => balance <= -1;

  /// Oy hali tugamagan.
  bool get isRunning => !now.isAfter(endOfMonth(month));

  SalaryStatus get status {
    if (isDebt) return SalaryStatus.debt;
    if (payouts > 0 && balance < 1) return SalaryStatus.paid;
    if (isRunning) return SalaryStatus.current;
    if (paid > 0 && balance >= 1) return SalaryStatus.partial;
    if (paid > 0) return SalaryStatus.paid;
    if (earned + carryIn < 1) return SalaryStatus.none;
    return SalaryStatus.unpaid;
  }

  /// Oy yopilganda yoziladigan hisob.
  MonthClose toClose({required int at, String byName = ''}) => MonthClose(
        fixed: fixed,
        ishbay: ishbay.total,
        carryIn: carryIn,
        at: at,
        byName: byName,
      );
}

/// O'tgan oydan keyingi oyga o'tadigan summa - faqat o'tgan oy yopilgan
/// ("Oylik berildi" bosilgan) bo'lsa. Musbat - berilmagan qoldiq,
/// manfiy - xodimning qarzi.
double carryFrom(EmployeeMonth previous) {
  final close = previous.close;
  if (close == null) return 0;
  final earned = close.fixed +
      close.ishbay +
      previous.sumOf(SalaryEntryType.bonus) +
      previous.sumOf(SalaryEntryType.reward) -
      previous.sumOf(SalaryEntryType.fine);
  final paid = previous.sumOf(SalaryEntryType.advance) +
      previous.sumOf(SalaryEntryType.salary);
  return som(earned + close.carryIn - paid);
}

/// Yopilgan oyning saqlangan hisobidan qayta tiklangan xulosa (ish
/// hajmini qayta hisoblamasdan) - o'tgan oylar tarixi uchun.
SalarySummary? summaryFromClose(
    DateTime month, EmployeeMonth data, DateTime now) {
  final close = data.close;
  if (close == null) return null;
  return SalarySummary(
    month: month,
    fixed: close.fixed,
    ishbay: IshbayBreakdown(wash: close.ishbay),
    carryIn: close.carryIn,
    data: data,
    now: now,
  );
}

/// Xodimning [month] oyi uchun xulosasi.
///
/// Oy yopilgan bo'lsa - yopilgan paytdagi hisob (keyin o'zgarmaydi, tarix
/// barqaror turadi). Yopilmagan bo'lsa - jonli: qat'iy oylik, buyurtmalardan
/// hisoblangan ishbay va o'tgan oydan o'tgan qoldiq/qarz.
SalarySummary salarySummaryFor({
  required DateTime month,
  required EmployeeMonth data,
  required EmployeeMonth previous,
  required FixedSalary fixed,
  required IshbayBreakdown ishbay,
  required DateTime now,
}) =>
    summaryFromClose(month, data, now) ??
    liveSalarySummary(
      month: month,
      data: data,
      previous: previous,
      fixed: fixed,
      ishbay: ishbay,
      now: now,
    );

/// Jonli (yopilmagan holatdagidek) xulosa - yopilgan oyda keyin qo'shilgan
/// ishbayni aniqlash va hisobni yangilash uchun.
SalarySummary liveSalarySummary({
  required DateTime month,
  required EmployeeMonth data,
  required EmployeeMonth previous,
  required FixedSalary fixed,
  required IshbayBreakdown ishbay,
  required DateTime now,
}) =>
    SalarySummary(
      month: month,
      fixed: fixed.forMonth(month),
      ishbay: ishbay,
      carryIn: carryFrom(previous),
      data: data,
      now: now,
    );

// ---------------------------------------------------------------------------
// Xodimning shaxsiy faoliyati
// ---------------------------------------------------------------------------

/// "Mening faoliyatim" - xodim tanlangan davrda nima qildi.
class MyActivity {
  const MyActivity({
    required this.washLog,
    required this.packLog,
    required this.created,
    required this.pickedUp,
    required this.delivered,
    required this.ishbay,
  });

  final List<WorkLogEntry> washLog;
  final List<WorkLogEntry> packLog;

  /// Xodim qabul qilgan (yaratgan) buyurtmalar.
  final List<Order> created;

  /// Mijozdan sexga olib kelgan buyurtmalar.
  final List<Order> pickedUp;

  /// Mijozga yetkazib bergan buyurtmalar.
  final List<Order> delivered;
  final IshbayBreakdown ishbay;

  ItemVolume get washed => volumeOfItems(washLog.map((e) => e.item));
  ItemVolume get packed => volumeOfItems(packLog.map((e) => e.item));

  double get pickedUpTotal =>
      som(pickedUp.fold<double>(0, (s, o) => s + o.payableTotal));
  double get deliveredTotal =>
      som(delivered.fold<double>(0, (s, o) => s + o.payableTotal));

  bool get isEmpty =>
      washLog.isEmpty &&
      packLog.isEmpty &&
      created.isEmpty &&
      pickedUp.isEmpty &&
      delivered.isEmpty;
}

MyActivity myActivityOf({
  required List<Order> orders,
  required String employeeId,
  required Payroll payroll,
  required DateTime start,
  required DateTime end,
}) {
  final washLog = workLogForRange(orders, start, end, stage: WorkStage.yuvildi)
      .where((e) => e.byEmployeeId == employeeId)
      .toList();
  final packLog =
      workLogForRange(orders, start, end, stage: WorkStage.qadoqlandi)
          .where((e) => e.byEmployeeId == employeeId)
          .toList();
  final created = <Order>[];
  final pickedUp = <Order>[];
  final delivered = <Order>[];
  for (final order in orders) {
    if (order.createdBy == employeeId &&
        !order.isCancelled &&
        isWithinRange(order.createdAt, start, end)) {
      created.add(order);
    }
    final pickup = pickupEntryOf(order);
    if (pickup != null &&
        pickup.byEmployeeId == employeeId &&
        isWithinRange(pickup.at, start, end)) {
      pickedUp.add(order);
    }
    if (order.deliveredAt != null &&
        isWithinRange(order.deliveredAt!, start, end) &&
        deliveryEntryOf(order)?.byEmployeeId == employeeId) {
      delivered.add(order);
    }
  }
  created.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return MyActivity(
    washLog: washLog,
    packLog: packLog,
    created: created,
    pickedUp: pickedUp,
    delivered: delivered,
    ishbay: ishbayByEmployee(
          orders: orders,
          payroll: payroll,
          start: start,
          end: end,
        )[employeeId] ??
        IshbayBreakdown.zero,
  );
}
