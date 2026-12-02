import '../utils/firebase_map.dart';
import '../utils/money.dart';

// ---------------------------------------------------------------------------
// Oy kaliti
// ---------------------------------------------------------------------------

/// Oyning bazadagi kaliti: 2026-yil dekabr -> "202612".
String monthKey(DateTime d) =>
    '${d.year}${d.month.toString().padLeft(2, '0')}';

/// "202612" -> 2026-12-01. Noto'g'ri kalit bo'lsa null.
DateTime? monthFromKey(String key) {
  if (!RegExp(r'^\d{6}$').hasMatch(key)) return null;
  final year = int.parse(key.substring(0, 4));
  final month = int.parse(key.substring(4, 6));
  if (month < 1 || month > 12) return null;
  return DateTime(year, month);
}

/// To'lov usuli - kassadagi naqd yoki karta hisobi.
enum PayMethod {
  cash('cash', 'Naqd'),
  card('card', 'Karta');

  const PayMethod(this.key, this.label);

  final String key;
  final String label;

  static PayMethod fromKey(String? key) =>
      key == card.key ? PayMethod.card : PayMethod.cash;
}

// ---------------------------------------------------------------------------
// Asosiy kassa
// ---------------------------------------------------------------------------

/// Sexning umumiy kassasi - xodimlardan qabul qilingan pul shu yerda
/// yig'iladi, chiqim, avans va oyliklar shu yerdan ayiriladi.
class KassaBalance {
  const KassaBalance({this.cash = 0, this.card = 0, this.updatedAt = 0});

  static const empty = KassaBalance();

  factory KassaBalance.fromMap(Object? raw) {
    if (raw is! Map) return empty;
    return KassaBalance(
      cash: som((raw['cash'] as num?)?.toDouble() ?? 0),
      card: som((raw['card'] as num?)?.toDouble() ?? 0),
      updatedAt: (raw['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }

  final double cash;
  final double card;
  final int updatedAt;

  double get total => cash + card;

  double of(PayMethod method) => method == PayMethod.card ? card : cash;
}

/// Kassa harakatining turi.
enum KassaLogType {
  handover('handover', 'Xodimdan qabul qilindi'),
  payment('payment', 'Mijozdan to\'lov'),
  income('income', 'Kirim'),
  expense('expense', 'Chiqim'),
  refund('refund', 'Bekor qilindi, kassaga qaytdi'),
  advance('advance', 'Avans'),
  salary('salary', 'Oylik'),
  reset('reset', 'Kassa nolga tushirildi');

  const KassaLogType(this.key, this.label);

  final String key;
  final String label;

  static KassaLogType fromKey(String? key) {
    for (final value in KassaLogType.values) {
      if (value.key == key) return value;
    }
    return KassaLogType.income;
  }
}

/// Kassadagi bitta harakat. [cash] / [card] ishorali: musbat - kirim,
/// manfiy - chiqim.
class KassaLogEntry {
  const KassaLogEntry({
    required this.id,
    required this.type,
    required this.cash,
    required this.card,
    required this.at,
    this.byId = '',
    this.byName = '',
    this.employeeId = '',
    this.employeeName = '',
    this.refId = '',
    this.note = '',
  });

  factory KassaLogEntry.fromMap(String id, Map<dynamic, dynamic> map) =>
      KassaLogEntry(
        id: id,
        type: KassaLogType.fromKey(map['type'] as String?),
        cash: (map['cash'] as num?)?.toDouble() ?? 0,
        card: (map['card'] as num?)?.toDouble() ?? 0,
        at: (map['at'] as num?)?.toInt() ?? 0,
        byId: map['byId'] as String? ?? '',
        byName: map['byName'] as String? ?? '',
        employeeId: map['employeeId'] as String? ?? '',
        employeeName: map['employeeName'] as String? ?? '',
        refId: map['refId'] as String? ?? '',
        note: map['note'] as String? ?? '',
      );

  final String id;
  final KassaLogType type;
  final double cash;
  final double card;
  final int at;
  final String byId;
  final String byName;
  final String employeeId;
  final String employeeName;

  /// Bog'liq yozuv: topshirish, chiqim, avans so'rovi yoki buyurtma.
  final String refId;
  final String note;

  double get total => cash + card;
  bool get isIncome => total > 0;
}

// ---------------------------------------------------------------------------
// Maosh
// ---------------------------------------------------------------------------

/// Xodimning oylik hisobidagi yozuv turi.
enum SalaryEntryType {
  /// Oy davomida berilgan avans - kassadan chiqadi.
  advance('advance', 'Avans', payout: true),

  /// "Oylik berildi" - kassadan chiqadi.
  salary('salary', 'Oylik to\'landi', payout: true),

  /// Hisoblangan pulga qo'shiladi.
  bonus('bonus', 'Bonus'),
  reward('reward', 'Mukofot'),

  /// Hisoblangan puldan ayiriladi.
  fine('fine', 'Jarima');

  const SalaryEntryType(this.key, this.label, {this.payout = false});

  final String key;
  final String label;

  /// Xodimga berilgan pul (kassadan chiqadi). Aks holda - hisoblangan
  /// summaga ta'sir qiluvchi yozuv.
  final bool payout;

  static SalaryEntryType? fromKey(String? key) {
    for (final value in SalaryEntryType.values) {
      if (value.key == key) return value;
    }
    return null;
  }
}

class SalaryEntry {
  const SalaryEntry({
    required this.id,
    required this.type,
    required this.amount,
    required this.at,
    this.method = PayMethod.cash,
    this.byId = '',
    this.byName = '',
    this.note = '',
    this.reqId = '',
  });

  static SalaryEntry? fromMap(String id, Object? raw) {
    if (raw is! Map) return null;
    final type = SalaryEntryType.fromKey(raw['type'] as String?);
    if (type == null) return null;
    return SalaryEntry(
      id: id,
      type: type,
      amount: som((raw['amount'] as num?)?.toDouble() ?? 0),
      at: (raw['at'] as num?)?.toInt() ?? 0,
      method: PayMethod.fromKey(raw['method'] as String?),
      byId: raw['byId'] as String? ?? '',
      byName: raw['byName'] as String? ?? '',
      note: raw['note'] as String? ?? '',
      reqId: raw['reqId'] as String? ?? '',
    );
  }

  final String id;
  final SalaryEntryType type;

  /// Doim musbat - ishorasi [type] dan.
  final double amount;
  final int at;
  final PayMethod method;
  final String byId;
  final String byName;
  final String note;

  /// Avans so'rovidan tasdiqlangan bo'lsa - o'sha so'rov.
  final String reqId;
}

/// Oy yopilgan paytdagi hisob ("Oylik berildi" bosilganda yoziladi) -
/// keyingi oyga o'tadigan qoldiq/qarz va o'tgan oylar tarixi shundan.
class MonthClose {
  const MonthClose({
    required this.fixed,
    required this.ishbay,
    required this.carryIn,
    required this.at,
    this.byName = '',
  });

  static MonthClose? fromMap(Object? raw) {
    if (raw is! Map) return null;
    return MonthClose(
      fixed: (raw['fixed'] as num?)?.toDouble() ?? 0,
      ishbay: (raw['ishbay'] as num?)?.toDouble() ?? 0,
      carryIn: (raw['carryIn'] as num?)?.toDouble() ?? 0,
      at: (raw['at'] as num?)?.toInt() ?? 0,
      byName: raw['byName'] as String? ?? '',
    );
  }

  final double fixed;
  final double ishbay;
  final double carryIn;
  final int at;
  final String byName;

  Map<String, Object?> toMap() => {
        'fixed': som(fixed),
        'ishbay': som(ishbay),
        'carryIn': som(carryIn),
        'at': at,
        if (byName.isNotEmpty) 'byName': byName,
      };
}

/// Bitta xodimning bitta oydagi yozuvlari (`fin/<filial>/m/<oy>/<xodim>`).
class EmployeeMonth {
  const EmployeeMonth({this.entries = const [], this.close});

  static const empty = EmployeeMonth();

  factory EmployeeMonth.fromMap(Object? raw) {
    if (raw is! Map) return empty;
    final entries = <SalaryEntry>[];
    for (final e in asFirebaseMap(raw['e']).entries) {
      final entry = SalaryEntry.fromMap(e.key, e.value);
      if (entry != null) entries.add(entry);
    }
    entries.sort((a, b) => b.at.compareTo(a.at));
    return EmployeeMonth(entries: entries, close: MonthClose.fromMap(raw['close']));
  }

  /// Eng yangisi birinchi.
  final List<SalaryEntry> entries;
  final MonthClose? close;

  bool get isClosed => close != null;

  double sumOf(SalaryEntryType type) => entries
      .where((e) => e.type == type)
      .fold<double>(0, (sum, e) => sum + e.amount);
}

/// Bir oyning barcha xodimlari bo'yicha yozuvlari.
Map<String, EmployeeMonth> parseMonth(Object? raw) => {
      for (final e in asFirebaseMap(raw).entries)
        e.key: EmployeeMonth.fromMap(e.value),
    };

/// Qat'iy oylik versiyalari: oy kaliti -> summa. Har bir summa o'sha
/// oydan boshlab amal qiladi.
class FixedSalary {
  const FixedSalary(this.byMonth);

  static const none = FixedSalary({});

  factory FixedSalary.fromMap(Object? raw) => FixedSalary({
        for (final e in asFirebaseMap(raw).entries)
          if (e.value is num && monthFromKey(e.key) != null)
            e.key: (e.value as num).toDouble(),
      });

  final Map<String, double> byMonth;

  /// [month] oyida amal qiladigan qat'iy oylik.
  double forMonth(DateTime month) {
    final key = monthKey(month);
    String? best;
    for (final k in byMonth.keys) {
      if (k.compareTo(key) <= 0 && (best == null || k.compareTo(best) > 0)) {
        best = k;
      }
    }
    return best == null ? 0 : byMonth[best]!;
  }
}

/// Barcha xodimlarning qat'iy oyliklari.
Map<String, FixedSalary> parseFixed(Object? raw) => {
      for (final e in asFirebaseMap(raw).entries)
        e.key: FixedSalary.fromMap(e.value),
    };

// ---------------------------------------------------------------------------
// Avans so'rovi
// ---------------------------------------------------------------------------

enum RequestStatus {
  pending('pending', 'Kutilmoqda'),
  approved('approved', 'Berildi'),
  rejected('rejected', 'Rad etildi');

  const RequestStatus(this.key, this.label);

  final String key;
  final String label;

  static RequestStatus fromKey(String? key) {
    for (final value in RequestStatus.values) {
      if (value.key == key) return value;
    }
    return RequestStatus.pending;
  }
}

/// Xodimning avans so'rovi.
class AdvanceRequest {
  const AdvanceRequest({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.amount,
    required this.note,
    required this.status,
    required this.createdAt,
    this.decidedAt,
    this.decidedByName = '',
    this.decisionNote = '',
    this.month = '',
    this.approvedAmount = 0,
  });

  factory AdvanceRequest.fromMap(String id, Map<dynamic, dynamic> map) =>
      AdvanceRequest(
        id: id,
        employeeId: map['employeeId'] as String? ?? '',
        employeeName: map['employeeName'] as String? ?? '',
        amount: som((map['amount'] as num?)?.toDouble() ?? 0),
        note: map['note'] as String? ?? '',
        status: RequestStatus.fromKey(map['status'] as String?),
        createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
        decidedAt: (map['decidedAt'] as num?)?.toInt(),
        decidedByName: map['decidedByName'] as String? ?? '',
        decisionNote: map['decisionNote'] as String? ?? '',
        month: map['month'] as String? ?? '',
        approvedAmount: som((map['approvedAmount'] as num?)?.toDouble() ?? 0),
      );

  final String id;
  final String employeeId;
  final String employeeName;
  final double amount;

  /// Xodim yozgan sabab.
  final String note;
  final RequestStatus status;
  final int createdAt;
  final int? decidedAt;
  final String decidedByName;

  /// Rad etish sababi.
  final String decisionNote;

  /// Avans qaysi oy hisobiga yozilgani ("202612").
  final String month;

  /// Boshqaruvchi bergan summa (so'ralganidan farq qilishi mumkin).
  final double approvedAmount;

  bool get isPending => status == RequestStatus.pending;
}
