import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../models/finance.dart';
import '../utils/firebase_map.dart';
import '../utils/money.dart';
import '../utils/offline_write.dart';
import 'db_paths.dart';
import 'workspace.dart';

/// Filial moliyasi: asosiy kassa, maosh hisobi va avans so'rovlari.
///
/// Tuzilma (`fin/<filial>`):
///  * `kassa`                 - {cash, card} asosiy kassadagi pul;
///  * `log/<id>`              - kassaning har bir harakati (sana bo'yicha);
///  * `fixed/<xodim>/<oy>`    - qat'iy oylik (shu oydan boshlab);
///  * `m/<oy>/<xodim>/e/<id>` - oy hisobidagi avans, oylik, bonus, jarima;
///  * `m/<oy>/<xodim>/close`  - oy yopilgandagi hisob (qoldiq/qarz shundan);
///  * `req/<id>`              - xodimlarning avans so'rovlari.
///
/// Pul harakati (kassaga qo'shish yoki ayirish) doim o'zi bog'liq bo'lgan
/// yozuv bilan BIR atomik yangilanishda bajariladi - masalan avans
/// tasdiqlansa, so'rov holati, oylik hisobidagi yozuv, kassadan ayirish
/// va kassa tarixi birga yoziladi yoki birortasi ham yozilmaydi.
class FinanceService {
  FinanceService({FirebaseDatabase? database, String? branchId})
      : _db = database ?? FirebaseDatabase.instance,
        _branchId = branchId ?? Workspace.instance.branchId;

  final FirebaseDatabase _db;
  final String _branchId;

  String get finPath => DbPaths.fin(_branchId);

  DatabaseReference get _kassa => _db.ref('$finPath/kassa');
  DatabaseReference get _log => _db.ref('$finPath/log');
  DatabaseReference get _req => _db.ref('$finPath/req');
  DatabaseReference _month(String key) => _db.ref('$finPath/m/$key');

  // ---------------------------------------------------------------------
  // Kassa harakati - boshqa servislar ham ishlatadi
  // ---------------------------------------------------------------------

  /// Kassaga qo'shish ([cash]/[card] musbat) yoki ayirish (manfiy) va
  /// kassa tarixiga yozuv - bazaning ildiziga nisbatan yo'llar.
  ///
  /// Boshqa yozuv bilan bitta `update` ga qo'shib yuboriladi.
  static Map<String, Object?> kassaUpdates({
    required FirebaseDatabase db,
    required String branchId,
    required KassaLogType type,
    double cash = 0,
    double card = 0,
    required String byId,
    required String byName,
    String employeeId = '',
    String employeeName = '',
    String refId = '',
    String note = '',
  }) {
    final fin = DbPaths.fin(branchId);
    final c = som(cash);
    final k = som(card);
    if (c == 0 && k == 0) return const {};
    final key = db.ref('$fin/log').push().key!;
    return {
      if (c != 0) '$fin/kassa/cash': ServerValue.increment(c),
      if (k != 0) '$fin/kassa/card': ServerValue.increment(k),
      '$fin/kassa/updatedAt': ServerValue.timestamp,
      '$fin/log/$key': {
        'type': type.key,
        'cash': c,
        'card': k,
        'at': ServerValue.timestamp,
        'byId': byId,
        'byName': byName,
        if (employeeId.isNotEmpty) 'employeeId': employeeId,
        if (employeeName.isNotEmpty) 'employeeName': employeeName,
        if (refId.isNotEmpty) 'refId': refId,
        if (note.trim().isNotEmpty) 'note': note.trim(),
      },
    };
  }

  /// [amount] ni tanlangan usul bo'yicha ishorali summaga aylantiradi.
  static ({double cash, double card}) split(PayMethod method, double amount) =>
      method == PayMethod.card
          ? (cash: 0.0, card: amount)
          : (cash: amount, card: 0.0);

  Map<String, Object?> _kassaMove({
    required KassaLogType type,
    double cash = 0,
    double card = 0,
    required String byId,
    required String byName,
    String employeeId = '',
    String employeeName = '',
    String refId = '',
    String note = '',
  }) =>
      kassaUpdates(
        db: _db,
        branchId: _branchId,
        type: type,
        cash: cash,
        card: card,
        byId: byId,
        byName: byName,
        employeeId: employeeId,
        employeeName: employeeName,
        refId: refId,
        note: note,
      );

  // ---------------------------------------------------------------------
  // Kassa - o'qish
  // ---------------------------------------------------------------------

  Stream<KassaBalance> streamKassa() =>
      _kassa.onValue.map((e) => KassaBalance.fromMap(e.snapshot.value));

  static List<KassaLogEntry> _parseLog(Object? raw) {
    final result = <KassaLogEntry>[];
    for (final e in asFirebaseMap(raw).entries) {
      if (e.value is! Map) continue;
      try {
        result.add(KassaLogEntry.fromMap(e.key, e.value as Map));
      } catch (err) {
        debugPrint('Kassa yozuvini o\'qib bo\'lmadi (${e.key}): $err');
      }
    }
    result.sort((a, b) => b.at.compareTo(a.at));
    return result;
  }

  /// Tanlangan davrdagi kassa harakatlari - eng yangisi birinchi.
  Stream<List<KassaLogEntry>> streamLog(DateTime start, DateTime end) => _log
      .orderByChild('at')
      .startAt(start.millisecondsSinceEpoch.toDouble())
      .endAt(end.millisecondsSinceEpoch.toDouble())
      .onValue
      .map((e) => _parseLog(e.snapshot.value));

  // ---------------------------------------------------------------------
  // Kassa - yozish
  // ---------------------------------------------------------------------

  /// Kassaga qo'lda kirim (masalan boshlang'ich qoldiq).
  Future<void> addIncome({
    required double cash,
    required double card,
    required String note,
    required String byId,
    required String byName,
  }) async {
    final updates = _kassaMove(
      type: KassaLogType.income,
      cash: cash,
      card: card,
      byId: byId,
      byName: byName,
      note: note,
    );
    if (updates.isEmpty) return;
    await awaitOrQueue(_db.ref().update(updates));
  }

  /// Kassani nolga tushiradi (pul olib ketildi / bankka topshirildi).
  ///
  /// Tranzaksiya bilan: shu lahzada boshqa harakat (masalan topshirish)
  /// yozilsa ham, aynan nechpul olib ketilgani aniq yoziladi.
  Future<KassaBalance> resetKassa({
    required String byId,
    required String byName,
    String note = '',
  }) async {
    var taken = KassaBalance.empty;
    final result = await _kassa.runTransaction((current) {
      taken = KassaBalance.fromMap(current);
      return Transaction.success({
        'cash': 0,
        'card': 0,
        'updatedAt': ServerValue.timestamp,
      });
    });
    if (!result.committed) {
      throw StateError('Kassani yangilab bo\'lmadi');
    }
    if (taken.cash != 0 || taken.card != 0) {
      final key = _log.push().key!;
      await awaitOrQueue(_log.child(key).set({
        'type': KassaLogType.reset.key,
        'cash': -taken.cash,
        'card': -taken.card,
        'at': ServerValue.timestamp,
        'byId': byId,
        'byName': byName,
        if (note.trim().isNotEmpty) 'note': note.trim(),
      }));
    }
    return taken;
  }

  // ---------------------------------------------------------------------
  // Qat'iy oylik
  // ---------------------------------------------------------------------

  Stream<Map<String, FixedSalary>> streamFixedAll() => _db
      .ref('$finPath/fixed')
      .onValue
      .map((e) => parseFixed(e.snapshot.value));

  Stream<FixedSalary> streamFixedOf(String employeeId) => _db
      .ref('$finPath/fixed/$employeeId')
      .onValue
      .map((e) => FixedSalary.fromMap(e.snapshot.value));

  /// [month] dan boshlab amal qiladigan qat'iy oylik. 0 - qat'iy oylik
  /// yo'q.
  Future<void> setFixed({
    required String employeeId,
    required DateTime month,
    required double amount,
  }) async {
    await awaitOrQueue(_db
        .ref('$finPath/fixed/$employeeId/${monthKey(month)}')
        .set(som(amount)));
  }

  // ---------------------------------------------------------------------
  // Oylik hisob
  // ---------------------------------------------------------------------

  /// Bir oyning barcha xodimlari (boshqaruvchi uchun).
  Stream<Map<String, EmployeeMonth>> streamMonth(DateTime month) =>
      _month(monthKey(month)).onValue.map((e) => parseMonth(e.snapshot.value));

  /// Bitta xodimning bir oyi (xodimning o'zi ham o'qiy oladi).
  Stream<EmployeeMonth> streamEmployeeMonth(
          String employeeId, DateTime month) =>
      _month(monthKey(month))
          .child(employeeId)
          .onValue
          .map((e) => EmployeeMonth.fromMap(e.snapshot.value));

  Future<EmployeeMonth> fetchEmployeeMonth(
      String employeeId, DateTime month) async {
    final snap = await _month(monthKey(month)).child(employeeId).get();
    return EmployeeMonth.fromMap(snap.value);
  }

  /// Oylik hisobga yozuv qo'shadi. Xodimga pul berilgan bo'lsa (avans,
  /// oylik) - kassadan ayiriladi. [close] berilsa oy hisobi ham yoziladi.
  Future<void> addEntry({
    required String employeeId,
    required String employeeName,
    required DateTime month,
    required SalaryEntryType type,
    required double amount,
    PayMethod method = PayMethod.cash,
    String note = '',
    required String byId,
    required String byName,
    MonthClose? close,
    String reqId = '',
  }) async {
    final value = som(amount);
    final mk = monthKey(month);
    final base = '$finPath/m/$mk/$employeeId';
    final updates = <String, Object?>{};
    if (value > 0) {
      final key = _db.ref('$base/e').push().key!;
      updates['$base/e/$key'] = {
        'type': type.key,
        'amount': value,
        'at': ServerValue.timestamp,
        if (type.payout) 'method': method.key,
        'byId': byId,
        'byName': byName,
        if (note.trim().isNotEmpty) 'note': note.trim(),
        if (reqId.isNotEmpty) 'reqId': reqId,
      };
      if (type.payout) {
        final s = split(method, -value);
        updates.addAll(_kassaMove(
          type: type == SalaryEntryType.advance
              ? KassaLogType.advance
              : KassaLogType.salary,
          cash: s.cash,
          card: s.card,
          byId: byId,
          byName: byName,
          employeeId: employeeId,
          employeeName: employeeName,
          refId: '$mk/$key',
          note: note,
        ));
      }
    }
    if (close != null) updates['$base/close'] = close.toMap();
    if (updates.isEmpty) return;
    await awaitOrQueue(_db.ref().update(updates));
  }

  /// Noto'g'ri yozilgan yozuvni o'chiradi. Berilgan pul kassaga qaytadi.
  Future<void> deleteEntry({
    required String employeeId,
    required String employeeName,
    required DateTime month,
    required SalaryEntry entry,
    required String byId,
    required String byName,
  }) async {
    final mk = monthKey(month);
    final updates = <String, Object?>{
      '$finPath/m/$mk/$employeeId/e/${entry.id}': null,
    };
    if (entry.type.payout) {
      final s = split(entry.method, entry.amount);
      updates.addAll(_kassaMove(
        type: KassaLogType.refund,
        cash: s.cash,
        card: s.card,
        byId: byId,
        byName: byName,
        employeeId: employeeId,
        employeeName: employeeName,
        refId: '$mk/${entry.id}',
        note: '${entry.type.label} bekor qilindi',
      ));
    }
    if (entry.reqId.isNotEmpty) {
      // So'rov ham "rad etildi" holatiga o'tadi - xodim ko'rib turadi.
      updates['$finPath/req/${entry.reqId}/status'] =
          RequestStatus.rejected.key;
      updates['$finPath/req/${entry.reqId}/decisionNote'] =
          'Berilgan avans bekor qilindi';
    }
    await awaitOrQueue(_db.ref().update(updates));
  }

  /// Oy hisobini yozadi / yangilaydi.
  Future<void> writeClose({
    required String employeeId,
    required DateTime month,
    required MonthClose close,
  }) async {
    await awaitOrQueue(
        _month(monthKey(month)).child('$employeeId/close').set(close.toMap()));
  }

  // ---------------------------------------------------------------------
  // Avans so'rovlari
  // ---------------------------------------------------------------------

  static List<AdvanceRequest> _parseRequests(Object? raw) {
    final result = <AdvanceRequest>[];
    for (final e in asFirebaseMap(raw).entries) {
      if (e.value is! Map) continue;
      try {
        result.add(AdvanceRequest.fromMap(e.key, e.value as Map));
      } catch (err) {
        debugPrint('Avans so\'rovini o\'qib bo\'lmadi (${e.key}): $err');
      }
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  /// Tasdiq kutayotgan so'rovlar (boshqaruvchi uchun).
  Stream<List<AdvanceRequest>> streamPendingRequests() => _req
      .orderByChild('status')
      .equalTo(RequestStatus.pending.key)
      .onValue
      .map((e) => _parseRequests(e.snapshot.value));

  /// Bitta xodimning so'rovlari. Xodim faqat shu so'rov orqali o'qiy
  /// oladi (baza qoidasi aynan shu ko'rinishni talab qiladi).
  Stream<List<AdvanceRequest>> streamRequestsOf(String employeeId,
          {int limit = 20}) =>
      _req
          .orderByChild('employeeId')
          .equalTo(employeeId)
          .limitToLast(limit)
          .onValue
          .map((e) => _parseRequests(e.snapshot.value));

  Future<void> requestAdvance({
    required String employeeId,
    required String employeeName,
    required double amount,
    required String note,
  }) async {
    await awaitOrQueue(_req.push().set({
      'employeeId': employeeId,
      'employeeName': employeeName,
      'amount': som(amount),
      'note': note.trim(),
      'status': RequestStatus.pending.key,
      'createdAt': ServerValue.timestamp,
    }));
  }

  Future<void> cancelRequest(AdvanceRequest request) async {
    if (!request.isPending) return;
    await awaitOrQueue(_req.child(request.id).remove());
  }

  /// Avans berildi: so'rov holati, oy hisobidagi yozuv va kassadan
  /// ayirish - bitta atomik yozuvda.
  Future<void> approveRequest(
    AdvanceRequest request, {
    required double amount,
    required PayMethod method,
    required DateTime month,
    required String byId,
    required String byName,
  }) async {
    if (!request.isPending) return;
    final value = som(amount);
    if (value <= 0) return;
    final mk = monthKey(month);
    final base = '$finPath/m/$mk/${request.employeeId}';
    final key = _db.ref('$base/e').push().key!;
    final s = split(method, -value);
    await awaitOrQueue(_db.ref().update({
      '$finPath/req/${request.id}/status': RequestStatus.approved.key,
      '$finPath/req/${request.id}/decidedAt': ServerValue.timestamp,
      '$finPath/req/${request.id}/decidedBy': byId,
      '$finPath/req/${request.id}/decidedByName': byName,
      '$finPath/req/${request.id}/approvedAmount': value,
      '$finPath/req/${request.id}/month': mk,
      '$base/e/$key': {
        'type': SalaryEntryType.advance.key,
        'amount': value,
        'at': ServerValue.timestamp,
        'method': method.key,
        'byId': byId,
        'byName': byName,
        if (request.note.trim().isNotEmpty) 'note': request.note.trim(),
        'reqId': request.id,
      },
      ..._kassaMove(
        type: KassaLogType.advance,
        cash: s.cash,
        card: s.card,
        byId: byId,
        byName: byName,
        employeeId: request.employeeId,
        employeeName: request.employeeName,
        refId: '$mk/$key',
        note: request.note,
      ),
    }));
  }

  Future<void> rejectRequest(
    AdvanceRequest request, {
    required String byId,
    required String byName,
    String reason = '',
  }) async {
    if (!request.isPending) return;
    await awaitOrQueue(_req.child(request.id).update({
      'status': RequestStatus.rejected.key,
      'decidedAt': ServerValue.timestamp,
      'decidedBy': byId,
      'decidedByName': byName,
      if (reason.trim().isNotEmpty) 'decisionNote': reason.trim(),
    }));
  }
}
