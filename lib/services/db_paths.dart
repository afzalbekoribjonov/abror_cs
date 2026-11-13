import 'package:firebase_database/firebase_database.dart';

/// Bazadagi barcha yo'llar bitta joyda - `database.rules.json` bilan
/// solishtirish oson bo'lishi uchun.
///
/// Umumiy tugunlar (hamma filial uchun bitta):
///  * `setup`        - boshqaruvchi yaratilganmi (ochiq o'qiladi);
///  * `admins`       - boshqaruvchilar;
///  * `admin_logins` - login -> email (kirish uchun, kalit bo'yicha ochiq);
///  * `branches`     - filiallar (b1, b2, b3);
///  * `staff`        - xodim hisobi -> uning filiali;
///  * `staffLogins`  - telefon -> email (kirish uchun, kalit bo'yicha ochiq);
///  * `staffSecrets` - xodim PIN-kodi (faqat boshqaruvchi o'qiydi).
///
/// Filial tugunlari (`b/<filial>`): buyurtmalar, xodimlar, xizmatlar,
/// chiqimlar, kassa va sozlamalar.
abstract final class DbPaths {
  static const setup = 'setup';
  static const admins = 'admins';
  static const adminLogins = 'admin_logins';
  static const branches = 'branches';
  static const staff = 'staff';
  static const staffLogins = 'staffLogins';
  static const staffSecrets = 'staffSecrets';

  static String branch(String branchId) => 'b/$branchId';
}

/// Bitta filialning tugunlari.
class BranchDb {
  BranchDb(this.db, this.branchId);

  final FirebaseDatabase db;
  final String branchId;

  String get path => DbPaths.branch(branchId);

  DatabaseReference get root => db.ref(path);
  DatabaseReference get orders => db.ref('$path/orders');
  DatabaseReference get counters => db.ref('$path/counters');
  DatabaseReference get employees => db.ref('$path/employees');
  DatabaseReference get products => db.ref('$path/products');
  DatabaseReference get expenses => db.ref('$path/expenses');
  DatabaseReference get handovers => db.ref('$path/handovers');
  DatabaseReference get cashbox => db.ref('$path/cashbox');
  DatabaseReference get settings => db.ref('$path/settings');

  /// Ishbay narxlari versiyalari (qarang: `PayrollService`).
  DatabaseReference get payroll => db.ref('$path/payroll/versions');
}
