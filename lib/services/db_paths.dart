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

  /// Filialning moliyasi: asosiy kassa, maosh, avans so'rovlari. `b/`
  /// dan TASHQARIDA - u yerdagi hamma narsani filialning har bir xodimi
  /// o'qiy oladi, bu yerda esa xodim faqat o'zinikini ko'radi.
  static String fin(String branchId) => 'fin/$branchId';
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

  /// Chiqim kategoriyalari (boshqaruvchi yaratadi).
  DatabaseReference get expenseCategories => db.ref('$path/expenseCategories');

  /// Xizmatlar rasmlari va ularning muddati uchun ko'rsatkich.
  DatabaseReference get photos => db.ref('$path/photos');
  DatabaseReference get photoIndex => db.ref('$path/photoIndex');

  /// Bazadan o'chirilgan, lekin ImageKit'dan hali o'chirilmagan fayllar
  /// (web versiyada o'chirilganlar) va oxirgi tozalash vaqti.
  DatabaseReference get photoTrash => db.ref('$path/photoTrash');
  DatabaseReference get photoMeta => db.ref('$path/photoMeta');

  /// Ishbay narxlari versiyalari (qarang: `PayrollService`).
  DatabaseReference get payroll => db.ref('$path/payroll/versions');
}
