import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../models/cash.dart';
import '../models/finance.dart';
import '../utils/delivery_stats.dart' show cashPaymentLabel;
import '../utils/firebase_map.dart';
import '../utils/money.dart';
import '../utils/offline_write.dart';
import 'db_paths.dart';
import 'finance_service.dart';
import 'workspace.dart';

/// Xodimlar qo'lidagi pul va uni kassaga topshirish.
///
/// Xodim mijozdan olgan har bir so'm (naqd ham, karta ham) uning
/// hisobiga (`cashbox/<xodim>`) tushadi va boshqaruvchi topshirishni
/// tasdiqlamaguncha o'sha yerda yig'ilib boradi. Hisob to'lov bilan BIR
/// atomik yozuvda yangilanadi (qarang: `OrderService`), ya'ni to'lov
/// yozilib, hisobga tushmay qolishi mumkin emas.
///
/// Topshirish:
///  1. xodim "Kassaga topshirish" so'rovini yuboradi (kutilmoqda);
///  2. boshqaruvchi pulni olib, tasdiqlaydi - shu lahzada summa xodim
///     hisobidan ayiriladi va asosiy kassaga qo'shiladi;
///  3. yoki rad etadi - hisob o'zgarmaydi.
/// Boshqaruvchi so'rovsiz ham to'g'ridan-to'g'ri qabul qilib olishi mumkin.
///
/// Bitta so'rov ikki marta tasdiqlanib, pul ikki marta ayirilmasligi
/// baza qoidalarida ta'minlangan: holati "kutilmoqda" bo'lmagan so'rovni
/// o'zgartirib bo'lmaydi, ayirish esa holat bilan bitta yozuvda.
class CashService {
  CashService({FirebaseDatabase? database, String? branchId})
      : _db = database ?? FirebaseDatabase.instance,
        _branchId = branchId ?? Workspace.instance.branchId;

  final FirebaseDatabase _db;
  final String _branchId;

  BranchDb get _branch => BranchDb(_db, _branchId);

  /// To'lov yozilayotganda xodim hisobiga qo'shiladigan yangilanishlar
  /// (bazaning ildiziga nisbatan yo'llar). [amount] manfiy bo'lsa - to'lov
  /// o'chirilgani, hisobdan ayiriladi.
  static Map<String, Object?> collectUpdates({
    required String branchPath,
    required String employeeId,
    required String employeeName,
    required String method,
    required double amount,
  }) {
    final field = method == cashPaymentLabel ? 'cash' : 'card';
    final base = '$branchPath/cashbox/$employeeId';
    return {
      '$base/$field': ServerValue.increment(som(amount)),
      if (employeeName.isNotEmpty) '$base/name': employeeName,
      '$base/updatedAt': ServerValue.timestamp,
    };
  }

  // ------------------------------------------------------------- o'qish

  /// Barcha xodimlarning qo'lidagi pul. Tugun juda kichik (har xodimga
  /// bitta yozuv) - shu sabab butunligicha kuzatiladi.
  Stream<Map<String, CashBalance>> streamBalances() {
    return _branch.cashbox.onValue.map((event) {
      final result = <String, CashBalance>{};
      for (final entry in asFirebaseMap(event.snapshot.value).entries) {
        if (entry.value is! Map) continue;
        result[entry.key] = CashBalance.fromMap(entry.key, entry.value as Map);
      }
      return result;
    });
  }

  Stream<CashBalance> streamBalance(String employeeId) {
    return _branch.cashbox.child(employeeId).onValue.map((event) {
      final raw = event.snapshot.value;
      return raw is Map
          ? CashBalance.fromMap(employeeId, raw)
          : CashBalance.empty(employeeId);
    });
  }

  static List<Handover> _parseHandovers(Object? value) {
    final result = <Handover>[];
    for (final entry in asFirebaseMap(value).entries) {
      if (entry.value is! Map) continue;
      try {
        result.add(Handover.fromMap(entry.key, entry.value as Map));
      } catch (e) {
        debugPrint('Topshirish yozuvini o\'qib bo\'lmadi (${entry.key}): $e');
      }
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  /// Tasdiq kutayotgan so'rovlar - odatda bir nechta, tor so'rov.
  Stream<List<Handover>> streamPending() => _branch.handovers
      .orderByChild('status')
      .equalTo(HandoverStatus.pending.key)
      .onValue
      .map((event) => _parseHandovers(event.snapshot.value));

  /// Bitta xodimning oxirgi topshirishlari.
  Stream<List<Handover>> streamHandoversOf(String employeeId,
          {int limit = 30}) =>
      _branch.handovers
          .orderByChild('employeeId')
          .equalTo(employeeId)
          .limitToLast(limit)
          .onValue
          .map((event) => _parseHandovers(event.snapshot.value));

  /// Tanlangan davrdagi topshirishlar - kassa tarixi uchun.
  Stream<List<Handover>> streamHandoversBetween(DateTime start, DateTime end) =>
      _branch.handovers
          .orderByChild('createdAt')
          .startAt(start.millisecondsSinceEpoch.toDouble())
          .endAt(end.millisecondsSinceEpoch.toDouble())
          .onValue
          .map((event) => _parseHandovers(event.snapshot.value));

  // ------------------------------------------------------------- yozish

  /// Xodim kassaga topshirish so'rovini yuboradi.
  Future<void> requestHandover({
    required String employeeId,
    required String employeeName,
    required double cash,
    required double card,
    String note = '',
  }) async {
    if (!hasMoney(cash) && !hasMoney(card)) return;
    await awaitOrQueue(_branch.handovers.push().set({
      'employeeId': employeeId,
      'employeeName': employeeName,
      'cash': som(cash),
      'card': som(card),
      'status': HandoverStatus.pending.key,
      'createdAt': ServerValue.timestamp,
      if (note.trim().isNotEmpty) 'note': note.trim(),
    }));
  }

  /// Xodim hali tasdiqlanmagan so'rovini qaytarib oladi.
  Future<void> cancelRequest(Handover handover) async {
    if (!handover.isPending) return;
    await awaitOrQueue(_branch.handovers.child(handover.id).remove());
  }

  /// Boshqaruvchi pulni oldi - summa xodim hisobidan ayiriladi.
  Future<void> confirm(
    Handover handover, {
    required String adminId,
    required String adminName,
  }) async {
    if (!handover.isPending) return;
    final base = _branch.path;
    await awaitOrQueue(_db.ref().update({
      '$base/handovers/${handover.id}/status': HandoverStatus.confirmed.key,
      '$base/handovers/${handover.id}/decidedAt': ServerValue.timestamp,
      '$base/handovers/${handover.id}/decidedBy': adminId,
      '$base/handovers/${handover.id}/decidedByName': adminName,
      ..._withdraw(handover.employeeId, handover.cash, handover.card),
      ..._toKassa(
        employeeId: handover.employeeId,
        employeeName: handover.employeeName,
        cash: handover.cash,
        card: handover.card,
        adminId: adminId,
        adminName: adminName,
        refId: handover.id,
      ),
    }));
  }

  Future<void> reject(
    Handover handover, {
    required String adminId,
    required String adminName,
    String reason = '',
  }) async {
    if (!handover.isPending) return;
    await awaitOrQueue(_branch.handovers.child(handover.id).update({
      'status': HandoverStatus.rejected.key,
      'decidedAt': ServerValue.timestamp,
      'decidedBy': adminId,
      'decidedByName': adminName,
      if (reason.trim().isNotEmpty) 'decisionNote': reason.trim(),
    }));
  }

  /// Boshqaruvchi xodimdan pulni so'rovsiz, o'zi qabul qilib oladi.
  Future<void> receiveDirect({
    required String employeeId,
    required String employeeName,
    required double cash,
    required double card,
    required String adminId,
    required String adminName,
  }) async {
    if (!hasMoney(cash) && !hasMoney(card)) return;
    final key = _branch.handovers.push().key!;
    final base = _branch.path;
    await awaitOrQueue(_db.ref().update({
      '$base/handovers/$key': {
        'employeeId': employeeId,
        'employeeName': employeeName,
        'cash': som(cash),
        'card': som(card),
        'status': HandoverStatus.confirmed.key,
        'direct': true,
        'createdAt': ServerValue.timestamp,
        'decidedAt': ServerValue.timestamp,
        'decidedBy': adminId,
        'decidedByName': adminName,
      },
      ..._withdraw(employeeId, cash, card),
      ..._toKassa(
        employeeId: employeeId,
        employeeName: employeeName,
        cash: cash,
        card: card,
        adminId: adminId,
        adminName: adminName,
        refId: key,
      ),
    }));
  }

  /// Qabul qilingan pul asosiy kassaga qo'shiladi - xodim hisobidan
  /// ayirish bilan bitta yozuvda.
  Map<String, Object?> _toKassa({
    required String employeeId,
    required String employeeName,
    required double cash,
    required double card,
    required String adminId,
    required String adminName,
    required String refId,
  }) =>
      FinanceService.kassaUpdates(
        db: _db,
        branchId: _branchId,
        type: KassaLogType.handover,
        cash: cash,
        card: card,
        byId: adminId,
        byName: adminName,
        employeeId: employeeId,
        employeeName: employeeName,
        refId: refId,
      );

  Map<String, Object?> _withdraw(String employeeId, double cash, double card) {
    final base = '${_branch.path}/cashbox/$employeeId';
    return {
      if (hasMoney(cash)) '$base/cash': ServerValue.increment(-som(cash)),
      if (hasMoney(card)) '$base/card': ServerValue.increment(-som(card)),
      '$base/updatedAt': ServerValue.timestamp,
    };
  }
}
