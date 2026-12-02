import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../models/expense.dart';
import '../models/finance.dart';
import '../utils/date_utils.dart';
import '../utils/firebase_map.dart';
import '../utils/money.dart';
import '../utils/offline_write.dart';
import 'db_paths.dart';
import 'finance_service.dart';
import 'workspace.dart';

/// Joriy filialning chiqimlari - har bir filialda alohida.
class ExpenseService {
  ExpenseService({FirebaseDatabase? database, String? branchId})
      : _db = database ?? FirebaseDatabase.instance,
        _branchId = branchId ?? Workspace.instance.branchId;

  final FirebaseDatabase _db;
  final String _branchId;

  DatabaseReference get _ref => BranchDb(_db, _branchId).expenses;

  // ---------------------------------------------------------------------
  // Chiqimlar FAQAT tanlangan davr bo'yicha so'raladi.
  //
  // Ilgari butun `expenses` tuguni yuklanardi. Chiqimlar kuniga bir
  // nechtadan qo'shiladi, ya'ni bir yilda minglab yozuv bo'ladi - har
  // safar Chiqimlar yoki Daromad bo'limi ochilganda hammasi qayta
  // yuklanardi. Endi faqat ko'rinayotgan davr keladi.
  //
  // Ikkita tor so'rov birlashtiriladi:
  //  * `spentAt` bo'yicha - asosiy yo'l;
  //  * `createdAt` bo'yicha - `spentAt` maydoni bo'lmagan eski yozuvlar
  //    tushib qolmasligi uchun (ularda sana `createdAt` dan olinadi).
  // Ortiqchasi qurilmada sana bo'yicha qayta tekshirib tashlanadi.
  // ---------------------------------------------------------------------

  List<Query> _rangeQueries(DateTime start, DateTime end) {
    final from = start.millisecondsSinceEpoch.toDouble();
    final to = end.millisecondsSinceEpoch.toDouble();
    return [
      _ref.orderByChild('spentAt').startAt(from).endAt(to),
      _ref.orderByChild('createdAt').startAt(from).endAt(to),
    ];
  }

  Map<String, Expense> _parse(DataSnapshot snapshot) {
    final result = <String, Expense>{};
    for (final entry in asFirebaseMap(snapshot.value).entries) {
      if (entry.value is! Map) continue;
      try {
        result[entry.key] = Expense.fromMap(entry.key, entry.value as Map);
      } catch (e, st) {
        debugPrint('Chiqimni o\'qib bo\'lmadi (${entry.key}): $e\n$st');
      }
    }
    return result;
  }

  /// Tanlangan davrdagi chiqimlar - eng yangisi birinchi.
  ///
  /// Davr o'zgarsa ekran yangi oqim so'raydi; eskisi obunachisiz qolib,
  /// avtomatik yopiladi.
  Stream<List<Expense>> streamExpensesBetween(DateTime start, DateTime end) {
    final queries = _rangeQueries(start, end);
    final latest = List<Map<String, Expense>?>.filled(queries.length, null);
    final subs = <StreamSubscription<DatabaseEvent>>[];
    late final StreamController<List<Expense>> controller;

    void emit() {
      // Ikkala so'rov ham javob bermaguncha chiqarilmaydi - aks holda
      // yarim ro'yxat ko'rinib, keyin sakrab o'zgarardi.
      if (latest.any((part) => part == null)) return;
      controller.add(mergeExpensesInRange(
          latest.cast<Map<String, Expense>>(), start, end));
    }

    controller = StreamController<List<Expense>>(
      onListen: () {
        for (var i = 0; i < queries.length; i++) {
          subs.add(queries[i].onValue.listen(
            (event) {
              latest[i] = _parse(event.snapshot);
              emit();
            },
            onError: controller.addError,
          ));
        }
      },
      onCancel: () async {
        for (final sub in subs) {
          await sub.cancel();
        }
        subs.clear();
      },
    );
    return controller.stream;
  }

  /// Kunlik hisobot uchun bir martalik, serverdan aniq o'qish - faqat
  /// shu davr. Kuzatuvchi ochilmaydi.
  Future<List<Expense>> fetchExpensesBetween(
    DateTime start,
    DateTime end,
  ) async {
    final snapshots =
        await Future.wait(_rangeQueries(start, end).map((q) => q.get()));
    return mergeExpensesInRange(snapshots.map(_parse), start, end);
  }

  // ---------------------------------------------------------------------
  // Tasdiq kutayotganlar
  // ---------------------------------------------------------------------

  /// Xodimlar yozgan, boshqaruvchi tasdig'ini kutayotgan chiqimlar.
  Stream<List<Expense>> streamPending() => _ref
      .orderByChild('status')
      .equalTo(ExpenseStatus.pending.key)
      .onValue
      .map((event) => _parse(event.snapshot).values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  // ---------------------------------------------------------------------
  // Yozish
  // ---------------------------------------------------------------------

  /// Pul harakati: chiqim tasdiqlanganda [sign] = -1 (kassadan yoki xodim
  /// hisobidan ayiriladi), bekor qilinganda +1 (qaytariladi).
  Map<String, Object?> _effect({
    required ExpenseSource source,
    required PayMethod method,
    required double amount,
    required String employeeId,
    required String employeeName,
    required int sign,
    required String expenseId,
    required String title,
    required String byId,
    required String byName,
  }) {
    final value = som(amount) * sign;
    switch (source) {
      case ExpenseSource.kassa:
        final s = FinanceService.split(method, value);
        return FinanceService.kassaUpdates(
          db: _db,
          branchId: _branchId,
          type: sign < 0 ? KassaLogType.expense : KassaLogType.refund,
          cash: s.cash,
          card: s.card,
          byId: byId,
          byName: byName,
          employeeId: employeeId,
          employeeName: employeeName,
          refId: expenseId,
          note: title,
        );
      case ExpenseSource.hand:
        if (employeeId.isEmpty) return const {};
        final base = '${DbPaths.branch(_branchId)}/cashbox/$employeeId';
        return {
          '$base/cash': ServerValue.increment(value),
          '$base/updatedAt': ServerValue.timestamp,
        };
      case ExpenseSource.outside:
        return const {};
    }
  }

  String get _expensesPath => '${DbPaths.branch(_branchId)}/expenses';

  /// Yangi chiqim. Boshqaruvchi yozsa - darhol tasdiqlangan va pul
  /// (kassadan bo'lsa) shu yozuv bilan birga ayiriladi. Xodim yozsa -
  /// tasdiq kutadi.
  Future<void> addExpense({
    required String title,
    required double amount,
    required DateTime spentAt,
    required String note,
    required String createdBy,
    required String createdByName,
    String categoryId = '',
    ExpenseSource source = ExpenseSource.kassa,
    PayMethod method = PayMethod.cash,
    bool byAdmin = false,
  }) async {
    final key = _ref.push().key!;
    final value = som(amount);
    final apply = byAdmin && source != ExpenseSource.outside;
    final data = {
      'title': title.trim(),
      'amount': value,
      'spentAt': spentAt.millisecondsSinceEpoch,
      'note': note.trim(),
      'createdBy': createdBy,
      'createdByName': createdByName,
      'createdAt': ServerValue.timestamp,
      if (categoryId.isNotEmpty) 'categoryId': categoryId,
      'status': (byAdmin ? ExpenseStatus.approved : ExpenseStatus.pending).key,
      'source': source.key,
      'method': method.key,
      if (apply) 'applied': true,
      if (byAdmin) 'decidedAt': ServerValue.timestamp,
      if (byAdmin) 'decidedByName': createdByName,
    };
    if (!apply) {
      await awaitOrQueue(_ref.child(key).set(data));
      return;
    }
    await awaitOrQueue(_db.ref().update({
      '$_expensesPath/$key': data,
      ..._effect(
        source: source,
        method: method,
        amount: value,
        employeeId: createdBy,
        employeeName: createdByName,
        sign: -1,
        expenseId: key,
        title: title.trim(),
        byId: createdBy,
        byName: createdByName,
      ),
    }));
  }

  /// Tahrirlash. Pul allaqachon ayirilgan bo'lsa va summa, usul yoki
  /// manba o'zgarsa - eskisi qaytarilib, yangisi ayiriladi (bitta
  /// yozuvda).
  Future<void> updateExpense({
    required Expense expense,
    required String title,
    required double amount,
    required DateTime spentAt,
    required String note,
    required String categoryId,
    required ExpenseSource source,
    required PayMethod method,
    required String byId,
    required String byName,
  }) async {
    final value = som(amount);
    final base = '$_expensesPath/${expense.id}';
    final updates = <String, Object?>{
      '$base/title': title.trim(),
      '$base/amount': value,
      '$base/spentAt': spentAt.millisecondsSinceEpoch,
      '$base/note': note.trim(),
      '$base/categoryId': categoryId.isEmpty ? null : categoryId,
      '$base/source': source.key,
      '$base/method': method.key,
    };
    final moneyChanged = som(expense.amount) != value ||
        expense.method != method ||
        expense.source != source;
    // Tasdiqlangan chiqimda pul harakati yangilanadi: eskisi (ayirilgan
    // bo'lsa) qaytariladi, yangisi ayiriladi. Kutayotgan chiqimga tegilmaydi
    // - u tasdiqlanganda ayiriladi.
    if (expense.isApproved && moneyChanged) {
      final undo = expense.applied
          ? _effect(
              source: expense.source,
              method: expense.method,
              amount: expense.amount,
              employeeId: expense.createdBy,
              employeeName: expense.createdByName,
              sign: 1,
              expenseId: expense.id,
              title: '${expense.title} (tahrirdan oldin)',
              byId: byId,
              byName: byName,
            )
          : const <String, Object?>{};
      final redo = _effect(
        source: source,
        method: method,
        amount: value,
        employeeId: expense.createdBy,
        employeeName: expense.createdByName,
        sign: -1,
        expenseId: expense.id,
        title: title.trim(),
        byId: byId,
        byName: byName,
      );
      updates.addAll(mergeIncrements(undo, redo));
      updates['$base/applied'] = source != ExpenseSource.outside;
    }
    await awaitOrQueue(_db.ref().update(updates));
  }

  /// Boshqaruvchi xodim chiqimini tasdiqladi - pul shu lahzada ayiriladi.
  Future<void> approve(
    Expense expense, {
    required String byId,
    required String byName,
    ExpenseSource? source,
    PayMethod? method,
  }) async {
    if (!expense.isPending) return;
    final src = source ?? expense.source;
    final m = method ?? expense.method;
    final base = '$_expensesPath/${expense.id}';
    await awaitOrQueue(_db.ref().update({
      '$base/status': ExpenseStatus.approved.key,
      '$base/decidedAt': ServerValue.timestamp,
      '$base/decidedBy': byId,
      '$base/decidedByName': byName,
      '$base/source': src.key,
      '$base/method': m.key,
      if (src != ExpenseSource.outside) '$base/applied': true,
      ..._effect(
        source: src,
        method: m,
        amount: expense.amount,
        employeeId: expense.createdBy,
        employeeName: expense.createdByName,
        sign: -1,
        expenseId: expense.id,
        title: expense.title,
        byId: byId,
        byName: byName,
      ),
    }));
  }

  Future<void> reject(
    Expense expense, {
    required String byId,
    required String byName,
    String reason = '',
  }) async {
    if (!expense.isPending) return;
    await awaitOrQueue(_ref.child(expense.id).update({
      'status': ExpenseStatus.rejected.key,
      'decidedAt': ServerValue.timestamp,
      'decidedBy': byId,
      'decidedByName': byName,
      if (reason.trim().isNotEmpty) 'rejectReason': reason.trim(),
    }));
  }

  /// O'chirish. Ayirilgan pul joyiga qaytadi.
  Future<void> deleteExpense(
    Expense expense, {
    required String byId,
    required String byName,
  }) async {
    if (!expense.applied) {
      await awaitOrQueue(_ref.child(expense.id).remove());
      return;
    }
    await awaitOrQueue(_db.ref().update({
      '$_expensesPath/${expense.id}': null,
      ..._effect(
        source: expense.source,
        method: expense.method,
        amount: expense.amount,
        employeeId: expense.createdBy,
        employeeName: expense.createdByName,
        sign: 1,
        expenseId: expense.id,
        title: '${expense.title} (o\'chirildi)',
        byId: byId,
        byName: byName,
      ),
    }));
  }

  /// Bir nechta chiqimni boshqa kategoriyaga ko'chiradi.
  Future<void> moveToCategory(
      Iterable<Expense> expenses, String categoryId) async {
    final updates = <String, Object?>{
      for (final e in expenses)
        '${e.id}/categoryId': categoryId.isEmpty ? null : categoryId,
    };
    if (updates.isEmpty) return;
    await awaitOrQueue(_ref.update(updates));
  }

  // ---------------------------------------------------------------------
  // Kategoriyalar
  // ---------------------------------------------------------------------

  DatabaseReference get _categories =>
      BranchDb(_db, _branchId).expenseCategories;

  Stream<List<ExpenseCategory>> streamCategories() =>
      _categories.onValue.map((event) {
        final result = <ExpenseCategory>[];
        for (final e in asFirebaseMap(event.snapshot.value).entries) {
          if (e.value is! Map) continue;
          final c = ExpenseCategory.fromMap(e.key, e.value as Map);
          if (c.name.isNotEmpty) result.add(c);
        }
        result.sort((a, b) {
          final byOrder = a.order.compareTo(b.order);
          return byOrder != 0
              ? byOrder
              : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
        return result;
      });

  Future<void> addCategory(String name, {required int order, int color = 0}) =>
      awaitOrQueue(_categories.push().set({
        'name': name.trim(),
        'order': order,
        'color': color,
        'createdAt': ServerValue.timestamp,
      }));

  Future<void> updateCategory(ExpenseCategory category,
          {required String name, required int color}) =>
      awaitOrQueue(_categories
          .child(category.id)
          .update({'name': name.trim(), 'color': color}));

  /// Kategoriya o'chiriladi - uning chiqimlari "Boshqa"ga tushadi.
  Future<void> deleteCategory(ExpenseCategory category) =>
      awaitOrQueue(_categories.child(category.id).remove());

  /// Tartibni saqlaydi (ro'yxatdagi o'rni bo'yicha).
  Future<void> reorderCategories(List<ExpenseCategory> ordered) =>
      awaitOrQueue(_categories.update({
        for (var i = 0; i < ordered.length; i++) '${ordered[i].id}/order': i,
      }));
}

/// Bir xil yo'lga tushgan ikki `ServerValue.increment` ni bittaga
/// qo'shadi (bitta `update` da bir yo'l ikki marta yozilolmaydi).
Map<String, Object?> mergeIncrements(
  Map<String, Object?> a,
  Map<String, Object?> b,
) {
  num? incrementOf(Object? value) {
    if (value is Map && value['.sv'] is Map) {
      final inc = (value['.sv'] as Map)['increment'];
      if (inc is num) return inc;
    }
    return null;
  }

  final result = <String, Object?>{...a};
  for (final entry in b.entries) {
    final x = incrementOf(result[entry.key]);
    final y = incrementOf(entry.value);
    result[entry.key] =
        x != null && y != null ? ServerValue.increment(x + y) : entry.value;
  }
  return result;
}

/// Bir nechta tor so'rov natijasini birlashtiradi.
///
/// Bir yozuv ikkala so'rovga ham tushishi mumkin - ID bo'yicha bitta
/// qoladi. So'ng haqiqiy sana ([Expense.spentAt]) bo'yicha qayta
/// tekshiriladi: masalan bugun yozilgan, lekin o'tgan haftaga tegishli
/// chiqim "bugungi" ro'yxatga tushib qolmasligi kerak.
List<Expense> mergeExpensesInRange(
  Iterable<Map<String, Expense>> parts,
  DateTime start,
  DateTime end,
) {
  final byId = <String, Expense>{};
  for (final part in parts) {
    byId.addAll(part);
  }
  return byId.values.where((e) => isWithinRange(e.spentAt, start, end)).toList()
    ..sort((a, b) => b.spentAt.compareTo(a.spentAt));
}
