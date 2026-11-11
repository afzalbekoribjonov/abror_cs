import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../models/expense.dart';
import '../utils/date_utils.dart';
import '../utils/firebase_map.dart';
import '../utils/offline_write.dart';
import 'db_paths.dart';
import 'workspace.dart';

/// Joriy filialning chiqimlari - har bir filialda alohida.
class ExpenseService {
  ExpenseService({FirebaseDatabase? database, String? branchId})
      : _ref = BranchDb(database ?? FirebaseDatabase.instance,
                branchId ?? Workspace.instance.branchId)
            .expenses;

  final DatabaseReference _ref;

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

  Future<void> addExpense({
    required String title,
    required double amount,
    required DateTime spentAt,
    required String note,
    required String createdBy,
    required String createdByName,
  }) async {
    await awaitOrQueue(_ref.push().set({
      'title': title.trim(),
      'amount': amount,
      'spentAt': spentAt.millisecondsSinceEpoch,
      'note': note.trim(),
      'createdBy': createdBy,
      'createdByName': createdByName,
      'createdAt': ServerValue.timestamp,
    }));
  }

  Future<void> updateExpense({
    required String id,
    required String title,
    required double amount,
    required DateTime spentAt,
    required String note,
  }) async {
    await awaitOrQueue(_ref.child(id).update({
      'title': title.trim(),
      'amount': amount,
      'spentAt': spentAt.millisecondsSinceEpoch,
      'note': note.trim(),
    }));
  }

  Future<void> deleteExpense(String id) async {
    await awaitOrQueue(_ref.child(id).remove());
  }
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
