import 'dart:math';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_database/firebase_database.dart';

import '../models/employee.dart';
import '../models/staff_permission.dart';
import '../models/work_section.dart';
import '../utils/firebase_map.dart';
import '../utils/money.dart';
import '../utils/phone.dart';
import 'auth_service.dart';
import 'db_paths.dart';
import 'staff_accounts.dart';
import 'workspace.dart';

class EmployeeServiceException implements Exception {
  EmployeeServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Joriy filial xodimlari.
///
/// Xodim yaratilganda uchta narsa birga yoziladi:
///  * Firebase hisobi (telefon + PIN bilan kirish uchun);
///  * filialdagi xodim yozuvi (ism, vakolatlar);
///  * kirish indekslari (`staff`, `staffLogins`, `staffSecrets`).
///
/// Baza yozuvi bitta atomik amal - yarim yaratilgan xodim qolmaydi.
class EmployeeService {
  EmployeeService({FirebaseDatabase? database, String? branchId})
      : _db = database ?? FirebaseDatabase.instance,
        _branchId = branchId ?? Workspace.instance.branchId;

  final FirebaseDatabase _db;
  final String _branchId;
  final _accounts = const StaffAccounts();

  BranchDb get _branch => BranchDb(_db, _branchId);
  DatabaseReference get _ref => _branch.employees;

  static List<Employee> _parse(Object? value) {
    final employees = <Employee>[];
    for (final entry in asFirebaseMap(value).entries) {
      if (entry.value is! Map) continue;
      employees.add(Employee.fromMap(entry.key, entry.value as Map));
    }
    employees.sort(
        (a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
    return employees;
  }

  Stream<List<Employee>> streamEmployees() =>
      _ref.onValue.map((event) => _parse(event.snapshot.value));

  /// Kunlik hisobot uchun bir martalik, serverdan aniq o'qish.
  Future<List<Employee>> fetchEmployees() async =>
      _parse((await _ref.get()).value);

  /// Bitta xodimni jonli kuzatadi - vakolat o'zgarishi darhol ko'rinishi
  /// uchun (boshqaruvchi ekranida ham, xodimning o'z telefonida ham).
  Stream<Employee?> streamEmployee(String id) {
    return _ref.child(id).onValue.map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return null;
      return Employee.fromMap(id, raw);
    });
  }

  /// Telefon raqami boshqa xodimda (istalgan filialda) band emasligini
  /// tekshiradi - kirish shu raqam orqali bo'lgani uchun u yagona
  /// bo'lishi shart.
  Future<void> _assertPhoneAvailable(String phone) async {
    final key = staffLoginKey(phone);
    final snapshot = await _db.ref('${DbPaths.staffLogins}/$key').get();
    if (snapshot.exists) {
      throw EmployeeServiceException(
        'Bu telefon raqami boshqa xodimda ro\'yxatdan o\'tgan.',
      );
    }
  }

  static final _random = Random.secure();

  static String _newEmail() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final id =
        List.generate(16, (_) => chars[_random.nextInt(chars.length)]).join();
    return 'x$id$staffEmailDomain';
  }

  Future<({String email, String pin, String loginKey})> _secretOf(
      String id) async {
    final snapshot = await _db.ref('${DbPaths.staffSecrets}/$id').get();
    final raw = snapshot.value;
    if (raw is! Map) {
      throw EmployeeServiceException('Xodim hisobi ma\'lumoti topilmadi.');
    }
    return (
      email: raw['email'] as String? ?? '',
      pin: raw['pin'] as String? ?? '',
      loginKey: raw['loginKey'] as String? ?? '',
    );
  }

  /// Xodimning PIN-kodi - u unutib qo'ysa, boshqaruvchi aytib bera oladi.
  Future<String> revealPin(String id) async => (await _secretOf(id)).pin;

  Future<void> createEmployee({
    required String firstName,
    required String lastName,
    required String phone,
    required String pin,
    required String createdBy,
  }) async {
    final normalized = normalizePhone(phone);
    final loginKey = staffLoginKey(normalized);
    await _guard(() => _assertPhoneAvailable(normalized));

    final email = _newEmail();
    final uid =
        await _accountGuard(() => _accounts.create(email: email, pin: pin));

    try {
      await _db.ref().update({
        '${DbPaths.staff}/$uid': _branchId,
        '${DbPaths.staffLogins}/$loginKey': {'email': email},
        '${DbPaths.staffSecrets}/$uid': {
          'email': email,
          'pin': pin,
          'loginKey': loginKey,
        },
        '${_branch.path}/employees/$uid': {
          'firstName': firstName.trim(),
          'lastName': lastName.trim(),
          'phone': normalized,
          'active': true,
          'createdAt': ServerValue.timestamp,
          'createdBy': createdBy,
        },
      });
    } on FirebaseException catch (e) {
      // Baza yozuvi o'tmadi - ochilgan hisob yetim qolmasligi kerak.
      await _accounts.delete(email: email, pin: pin).catchError((_) {});
      throw EmployeeServiceException(_dbMessage(e));
    }
  }

  Future<void> updateEmployee({
    required String id,
    required String firstName,
    required String lastName,
    required String phone,
    String? newPin,
  }) async {
    final normalized = normalizePhone(phone);
    final loginKey = staffLoginKey(normalized);
    final secret = await _guard(() => _secretOf(id));

    final updates = <String, Object?>{
      '${_branch.path}/employees/$id/firstName': firstName.trim(),
      '${_branch.path}/employees/$id/lastName': lastName.trim(),
      '${_branch.path}/employees/$id/phone': normalized,
    };

    if (loginKey != secret.loginKey) {
      await _guard(() => _assertPhoneAvailable(normalized));
      updates['${DbPaths.staffLogins}/$loginKey'] = {'email': secret.email};
      if (secret.loginKey.isNotEmpty) {
        updates['${DbPaths.staffLogins}/${secret.loginKey}'] = null;
      }
      updates['${DbPaths.staffSecrets}/$id/loginKey'] = loginKey;
    }

    if (newPin != null && newPin.isNotEmpty && newPin != secret.pin) {
      await _accountGuard(() => _accounts.changePin(
            email: secret.email,
            oldPin: secret.pin,
            newPin: newPin,
          ));
      updates['${DbPaths.staffSecrets}/$id/pin'] = newPin;
    }

    await _guard(() => _db.ref().update(updates));
  }

  Future<void> setActive(String id, bool active) =>
      _guard(() => _ref.child(id).update({'active': active}));

  /// Bitta bo'lim bo'yicha vakolatni beradi yoki qaytarib oladi. Xodimning
  /// telefonida darhol kuchga kiradi.
  Future<void> setSectionAccess(String id, WorkSection section, bool granted) =>
      _guard(() => _ref.child(id).update({'sections/${section.key}': granted}));

  /// Bo'lim vakolatidan tashqari beriladigan qo'shimcha huquqni yoqadi
  /// yoki bekor qiladi.
  Future<void> setPermission(
          String id, StaffPermission permission, bool granted) =>
      _guard(() =>
          _ref.child(id).update({'permissions/${permission.key}': granted}));

  /// Xodimni butunlay o'chiradi: hisobi ham, kirish indekslari ham.
  ///
  /// Qo'lida kassaga topshirilmagan pul bo'lsa o'chirilmaydi - aks holda
  /// o'sha pulning izi yo'qolardi.
  Future<void> deleteEmployee(String id) async {
    final cash = await _guard(() => _branch.cashbox.child(id).get());
    final cashMap = asFirebaseMap(cash.value);
    final cashLeft = (cashMap['cash'] as num?)?.toDouble() ?? 0;
    final cardLeft = (cashMap['card'] as num?)?.toDouble() ?? 0;
    if (hasMoney(cashLeft.abs()) || hasMoney(cardLeft.abs())) {
      throw EmployeeServiceException(
        'Xodimning qo\'lida kassaga topshirilmagan pul bor. Avval uni '
        'qabul qilib oling.',
      );
    }

    final secret = await _guard(() => _secretOf(id));
    await _accountGuard(
        () => _accounts.delete(email: secret.email, pin: secret.pin));
    await _guard(() => _db.ref().update({
          '${DbPaths.staff}/$id': null,
          if (secret.loginKey.isNotEmpty)
            '${DbPaths.staffLogins}/${secret.loginKey}': null,
          '${DbPaths.staffSecrets}/$id': null,
          '${_branch.path}/employees/$id': null,
          '${_branch.path}/cashbox/$id': null,
        }));
  }

  // ------------------------------------------------------------- xatoliklar

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (e) {
      throw EmployeeServiceException(_dbMessage(e));
    }
  }

  Future<T> _accountGuard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AuthFailure catch (e) {
      throw EmployeeServiceException(e.message);
    }
  }

  static String _dbMessage(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return 'Ruxsat yo\'q. Bu amalni faqat boshqaruvchi bajara oladi.';
      default:
        return 'Saqlab bo\'lmadi. Internet aloqasini tekshiring.';
    }
  }
}
