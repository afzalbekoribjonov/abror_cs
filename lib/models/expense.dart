import 'finance.dart' show PayMethod;

/// Chiqim holati. Boshqaruvchi yozgan chiqim darhol tasdiqlangan;
/// xodim yozgani boshqaruvchi tasdiqlaguncha kutadi va hisobotga
/// (sof foyda, kassa) faqat tasdiqlangach tushadi.
enum ExpenseStatus {
  approved('approved', 'Tasdiqlangan'),
  pending('pending', 'Tasdiq kutilmoqda'),
  rejected('rejected', 'Rad etilgan');

  const ExpenseStatus(this.key, this.label);

  final String key;
  final String label;

  /// Eski yozuvlarda holat yo'q - ular tasdiqlangan hisoblanadi.
  static ExpenseStatus fromKey(String? key) {
    for (final value in ExpenseStatus.values) {
      if (value.key == key) return value;
    }
    return ExpenseStatus.approved;
  }
}

/// Chiqim puli qayerdan to'langan.
enum ExpenseSource {
  /// Asosiy kassadan - tasdiqlanganda kassadan ayiriladi.
  kassa('kassa', 'Kassadan'),

  /// Xodim qo'lidagi (kassaga topshirilmagan) naqd puldan - tasdiqlanganda
  /// o'sha xodimning hisobidan ayiriladi.
  hand('hand', 'Qo\'limdagi puldan'),

  /// Kassaga aloqasi yo'q (masalan egasi o'z cho'ntagidan to'lagan) -
  /// faqat hisobotga tushadi.
  outside('outside', 'Kassadan tashqari');

  const ExpenseSource(this.key, this.label);

  final String key;
  final String label;

  static ExpenseSource fromKey(String? key) {
    for (final value in ExpenseSource.values) {
      if (value.key == key) return value;
    }
    return ExpenseSource.kassa;
  }
}

/// Sexning chiqimi (ijara, kimyo, yoqilg'i, ish haqi va h.k.).
///
/// Sof foyda shu chiqimlar yig'indisini daromaddan ayirish orqali
/// hisoblanadi - qarang: `IncomeActivityScreen`.
class Expense {
  const Expense({
    required this.id,
    required this.title,
    required this.amount,
    required this.spentAt,
    required this.note,
    required this.createdBy,
    required this.createdByName,
    required this.createdAt,
    this.categoryId = '',
    this.status = ExpenseStatus.approved,
    this.source = ExpenseSource.outside,
    this.method = PayMethod.cash,
    this.applied = false,
    this.decidedAt,
    this.decidedByName = '',
    this.rejectReason = '',
  });

  factory Expense.fromMap(String id, Map<dynamic, dynamic> map) {
    return Expense(
      id: id,
      title: map['title'] as String? ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      // Chiqim sanasi - haqiqiy sarflangan kun (yozilgan kun emas), shu
      // sabab kalendar filtri aynan shu maydon bo'yicha ishlaydi.
      spentAt: (map['spentAt'] as num?)?.toInt() ??
          (map['createdAt'] as num?)?.toInt() ??
          0,
      note: map['note'] as String? ?? '',
      createdBy: map['createdBy'] as String? ?? '',
      createdByName: map['createdByName'] as String? ?? '',
      createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
      categoryId: map['categoryId'] as String? ?? '',
      status: ExpenseStatus.fromKey(map['status'] as String?),
      // Eski yozuvlar kassa paydo bo'lishidan oldin yozilgan - ular
      // kassaga ta'sir qilmaydi.
      source: map.containsKey('source')
          ? ExpenseSource.fromKey(map['source'] as String?)
          : ExpenseSource.outside,
      method: PayMethod.fromKey(map['method'] as String?),
      applied: map['applied'] == true,
      decidedAt: (map['decidedAt'] as num?)?.toInt(),
      decidedByName: map['decidedByName'] as String? ?? '',
      rejectReason: map['rejectReason'] as String? ?? '',
    );
  }

  final String id;
  final String title;
  final double amount;
  final int spentAt;
  final String note;
  final String createdBy;
  final String createdByName;
  final int createdAt;

  /// Kategoriya. Bo'sh yoki o'chirilgan kategoriya - "Boshqa".
  final String categoryId;
  final ExpenseStatus status;
  final ExpenseSource source;

  /// Kassadan qaysi hisobdan (naqd/karta) ayirilgani.
  final PayMethod method;

  /// Pul haqiqatan kassadan (yoki xodim hisobidan) ayirilganmi - o'chirish
  /// va tahrirlashda aynan shuncha qaytariladi.
  final bool applied;
  final int? decidedAt;
  final String decidedByName;
  final String rejectReason;

  bool get isApproved => status == ExpenseStatus.approved;
  bool get isPending => status == ExpenseStatus.pending;
  bool get isRejected => status == ExpenseStatus.rejected;
}

/// Chiqim kategoriyasi ("Kimyo", "Yoqilg'i", "Ijara").
class ExpenseCategory {
  const ExpenseCategory({
    required this.id,
    required this.name,
    this.order = 0,
    this.color = 0,
  });

  factory ExpenseCategory.fromMap(String id, Map<dynamic, dynamic> map) =>
      ExpenseCategory(
        id: id,
        name: (map['name'] as String? ?? '').trim(),
        order: (map['order'] as num?)?.toInt() ?? 0,
        color: (map['color'] as num?)?.toInt() ?? 0,
      );

  /// Kategoriyasi yo'q yoki kategoriyasi o'chirilgan chiqimlar shu yerda.
  static const other = ExpenseCategory(id: '', name: 'Boshqa', order: 1 << 30);

  final String id;
  final String name;
  final int order;

  /// Palitradagi rang tartib raqami.
  final int color;

  bool get isOther => id.isEmpty;
}

/// Kategoriyani topadi; topilmasa - "Boshqa".
ExpenseCategory categoryOf(Expense e, List<ExpenseCategory> categories) {
  if (e.categoryId.isEmpty) return ExpenseCategory.other;
  for (final c in categories) {
    if (c.id == e.categoryId) return c;
  }
  return ExpenseCategory.other;
}

/// Hisobotga kiradigan chiqimlar jami (faqat tasdiqlanganlar).
double approvedExpenseTotal(Iterable<Expense> expenses) => expenses
    .where((e) => e.isApproved)
    .fold<double>(0, (sum, e) => sum + e.amount);
