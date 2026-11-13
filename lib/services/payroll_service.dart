import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../models/payroll.dart';
import '../utils/date_utils.dart';
import '../utils/firebase_map.dart';
import '../utils/offline_write.dart';
import 'db_paths.dart';
import 'workspace.dart';

/// Joriy filialning maosh (ishbay) sozlamalari - `b/<filial>/payroll`.
///
/// Xizmatlar va narxlar filial bo'yicha alohida bo'lgani uchun ishbay
/// narxlari ham har bir filialda alohida.
///
/// Har bir saqlash yangi versiya ochadi va u **bugundan boshlab** amal
/// qiladi: o'tgan kunlarda bajarilgan ish eski narx bilan hisoblanib
/// qoladi. Bir kun ichida qayta saqlansa - o'sha kunning versiyasi
/// yangilanadi (xatoni tuzatish uchun yangi versiya ochilmaydi).
class PayrollService {
  PayrollService({FirebaseDatabase? database, String? branchId})
      : _ref = BranchDb(database ?? FirebaseDatabase.instance,
                branchId ?? Workspace.instance.branchId)
            .payroll;

  final DatabaseReference _ref;

  Stream<Payroll> stream() {
    // Kichik tugun - hisobot ekranlari internetsiz ham ochilsin. Brauzerda
    // bu imkoniyat yo'q (xato beradi) - ishlashga ta'sir qilmaydi.
    _ref.keepSynced(true).catchError(
          (Object e) => debugPrint('payroll keepSynced ishlamadi: $e'),
        );
    return _ref.onValue.map((event) => parse(event.snapshot.value));
  }

  @visibleForTesting
  static Payroll parse(Object? value) {
    final versions = <PayrollVersion>[];
    for (final entry in asFirebaseMap(value).entries) {
      if (entry.value is! Map) continue;
      versions.add(PayrollVersion.fromMap(entry.key, entry.value as Map));
    }
    return Payroll(versions);
  }

  /// Yangi narxlarni saqlaydi.
  ///
  /// [current] - hozir bazada turgan maosh holati (versiyalar). Birinchi
  /// saqlash `"0"` kalitli versiya bo'ladi va BUTUN o'tmishga amal qiladi:
  /// narxlar endi kiritilayotgan bo'lsa ham, avvalgi ishlar hisobga
  /// tushadi.
  Future<void> save({
    required Payroll current,
    required double deliveryPercent,
    required Map<String, ProductRates> rates,
    DateTime? now,
  }) {
    final target = versionKeyFor(current, now ?? DateTime.now());
    final version = PayrollVersion(
      key: target.key,
      from: target.from,
      deliveryPercent: deliveryPercent,
      rates: rates,
    );
    return awaitOrQueue(_ref.child(target.key).set({
      ...version.toMap(),
      'savedAt': ServerValue.timestamp,
    }));
  }

  /// Saqlanadigan versiyaning kaliti va amal qilish boshlanishi.
  @visibleForTesting
  static ({String key, int from}) versionKeyFor(Payroll current, DateTime now) {
    final today = startOfDay(now);
    final todayKey = _dayKey(today);
    final latest = current.current;
    if (latest == null) return (key: '0', from: 0);
    if (latest.key == todayKey || _savedToday(latest, today)) {
      // Bugun allaqachon saqlangan - o'sha versiyani yangilaymiz.
      return (key: latest.key, from: latest.from);
    }
    return (key: todayKey, from: today.millisecondsSinceEpoch);
  }

  /// Birinchi ("0") versiya ham bugun yaratilgan bo'lsa, uni yangilash
  /// to'g'ri: narxlar endi kiritilmoqda va kun tugamagan.
  static bool _savedToday(PayrollVersion v, DateTime today) =>
      v.key == '0' &&
      v.savedAt != null &&
      v.savedAt! >= today.millisecondsSinceEpoch;

  static String _dayKey(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}';
}
