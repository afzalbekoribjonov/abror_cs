import '../utils/money.dart';

/// Xodimning qo'lidagi (kassaga hali topshirilmagan) pul.
class CashBalance {
  const CashBalance({
    required this.employeeId,
    required this.cash,
    required this.card,
    this.name = '',
    this.updatedAt = 0,
  });

  const CashBalance.empty(this.employeeId)
      : cash = 0,
        card = 0,
        name = '',
        updatedAt = 0;

  factory CashBalance.fromMap(String employeeId, Map<dynamic, dynamic> map) =>
      CashBalance(
        employeeId: employeeId,
        cash: som((map['cash'] as num?)?.toDouble() ?? 0),
        card: som((map['card'] as num?)?.toDouble() ?? 0),
        name: map['name'] as String? ?? '',
        updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
      );

  final String employeeId;

  /// Naqd pul.
  final double cash;

  /// Karta orqali (xodimning kartasiga yoki terminal orqali) olingan pul.
  final double card;

  /// Pulni olgan xodimning ismi - xodim o'chirilgan bo'lsa ham hisobda
  /// kimniki ekanini ko'rsatish uchun.
  final String name;
  final int updatedAt;

  double get total => cash + card;

  /// Topshirilishi kerak bo'lgan pul bormi.
  bool get hasMoneyInHand => hasMoney(cash) || hasMoney(card);
}

enum HandoverStatus {
  pending('pending', 'Tasdiq kutilmoqda'),
  confirmed('confirmed', 'Qabul qilindi'),
  rejected('rejected', 'Rad etildi');

  const HandoverStatus(this.key, this.label);

  final String key;
  final String label;

  static HandoverStatus fromKey(String? key) {
    for (final value in HandoverStatus.values) {
      if (value.key == key) return value;
    }
    return HandoverStatus.pending;
  }
}

/// Kassaga topshirish - xodim pulni boshqaruvchiga beradi.
class Handover {
  const Handover({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.cash,
    required this.card,
    required this.status,
    required this.createdAt,
    this.decidedAt,
    this.decidedByName,
    this.note,
    this.decisionNote,
    this.direct = false,
  });

  factory Handover.fromMap(String id, Map<dynamic, dynamic> map) => Handover(
        id: id,
        employeeId: map['employeeId'] as String? ?? '',
        employeeName: map['employeeName'] as String? ?? '',
        cash: som((map['cash'] as num?)?.toDouble() ?? 0),
        card: som((map['card'] as num?)?.toDouble() ?? 0),
        status: HandoverStatus.fromKey(map['status'] as String?),
        createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
        decidedAt: (map['decidedAt'] as num?)?.toInt(),
        decidedByName: map['decidedByName'] as String?,
        note: map['note'] as String?,
        decisionNote: map['decisionNote'] as String?,
        direct: map['direct'] == true,
      );

  final String id;
  final String employeeId;
  final String employeeName;
  final double cash;
  final double card;
  final HandoverStatus status;
  final int createdAt;
  final int? decidedAt;
  final String? decidedByName;

  /// Xodimning izohi.
  final String? note;

  /// Rad etish sababi.
  final String? decisionNote;

  /// Boshqaruvchi so'rovsiz, o'zi qabul qilgan.
  final bool direct;

  double get total => cash + card;

  bool get isPending => status == HandoverStatus.pending;
}
