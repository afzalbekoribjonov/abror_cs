import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

import '../models/branch.dart';
import '../models/employee.dart';
import '../utils/phone.dart';
import 'db_paths.dart';

class AuthFailure implements Exception {
  AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Boshqaruvchi hisobi uchun Firebase Auth email doim shu domenda va
/// hisob yaratilgandan keyin HECH QACHON o'zgartirilmaydi (Google
/// `updateEmail()` ni barcha loyihalarda bloklagan - qarang:
/// [AuthService.updateAdminCredentials]). Ko'rinadigan "login" esa
/// bazada alohida saqlanadi va istalgancha o'zgartiriladi.
const _adminEmailDomain = '@boshqaruv.local';

/// Xodim hisoblarining email domeni. Email xodimga ko'rinmaydi - u
/// telefon raqami va PIN-kod bilan kiradi.
const staffEmailDomain = '@xodim.local';

/// Xodimning PIN-kodidan Firebase parolini yasaydi.
///
/// Firebase kamida 6 belgili parol talab qiladi, PIN esa 4 xonali. Bu
/// qo'shimcha belgilar sir emas - himoyani Firebase'ning o'zi beradi:
/// noto'g'ri PIN bir necha marta terilsa, u kirishni vaqtincha to'xtatib
/// qo'yadi. PIN-kodlar bazada ochiq turmaydi va ularni yuklab olib
/// tanlab ko'rishning iloji yo'q.
String staffPassword(String pin) => 'xodim:$pin';

/// Telefon raqamidan kirish kaliti - mahalliy 9 xona. Raqam qanday
/// formatda yozilganidan qat'i nazar bir xil chiqadi.
String staffLoginKey(String phone) => lastDigits(phone, 9);

/// Kirgan boshqaruvchi.
class AdminProfile {
  const AdminProfile({required this.uid, required this.login});

  final String uid;
  final String login;
}

/// Kirgan xodim va uning filiali.
class StaffProfile {
  const StaffProfile({required this.employee, required this.branch});

  final Employee employee;
  final Branch branch;
}

class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseDatabase? database})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = database ?? FirebaseDatabase.instance;

  final FirebaseAuth _auth;
  final FirebaseDatabase _db;

  /// Login uchun ruxsat etilgan belgilar: kichik lotin harflari, raqamlar
  /// va nuqta/pastki chiziq/defis. Foydalanuvchi katta harf yoki bo'sh joy
  /// yozsa ham bir xil natija chiqishi uchun tozalab olinadi.
  static String sanitizeLogin(String input) {
    return input.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
  }

  // ------------------------------------------------------------ boshqaruvchi

  /// Boshqaruvchi hisobi allaqachon yaratilganmi.
  ///
  /// `setup` tuguni hammaga ochiq o'qiladi - shu sabab hali hech kim
  /// kirmagan ilova ham buni bila oladi (anonim kirish shart emas).
  Future<bool> adminExists() async {
    try {
      final snapshot = await _read(_db.ref('${DbPaths.setup}/adminCreated'));
      return snapshot.value == true;
    } on FirebaseException catch (e) {
      throw AuthFailure(_mapFirebaseError(e));
    }
  }

  /// Serverdan javob kutish chegarasi.
  static const _netTimeout = Duration(seconds: 20);

  static const _noServer =
      'Serverga ulanib bo\'lmadi. Internet aloqasini tekshirib, qayta '
      'urinib ko\'ring.';

  /// Serverdan o'qish. Javob kelmasa (internet yo'q yoki baza manzili
  /// noto'g'ri) ekran cheksiz "yuklanmoqda"da qotib qolmasligi uchun
  /// belgilangan vaqtdan keyin tushunarli xato beradi.
  static Future<DataSnapshot> _read(DatabaseReference ref) => ref
      .get()
      .timeout(_netTimeout, onTimeout: () => throw AuthFailure(_noServer));

  /// Birinchi boshqaruvchini va birinchi filialni yaratadi.
  ///
  /// Hammasi bitta atomik yozuvda: yoki to'liq yoziladi, yoki umuman
  /// yozilmaydi. Yozuv rad etilsa (masalan boshqa telefonda allaqachon
  /// yaratilgan bo'lsa) Firebase hisobi ham o'chiriladi - aks holda u
  /// "band login" bo'lib osilib qolardi.
  Future<AdminProfile> createAdmin({
    required String login,
    required String password,
    required String branchName,
  }) async {
    final cleanLogin = sanitizeLogin(login);
    final email = '$cleanLogin$_adminEmailDomain';
    UserCredential? credential;
    try {
      await _auth.signOut();
      credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = credential.user!.uid;
      await _db.ref().update({
        '${DbPaths.admins}/$uid': {
          'login': cleanLogin,
          'email': email,
          'createdAt': ServerValue.timestamp,
        },
        '${DbPaths.adminLogins}/$cleanLogin': {'uid': uid, 'email': email},
        '${DbPaths.branches}/${Branch.slots.first}': {
          'name': branchName.trim(),
          'createdAt': ServerValue.timestamp,
        },
        '${DbPaths.setup}/adminCreated': true,
      });
      return AdminProfile(uid: uid, login: cleanLogin);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapAdminError(e));
    } on FirebaseException catch (e) {
      await _discard(credential);
      if (e.code == 'permission-denied') {
        throw AuthFailure(
            'Boshqaruvchi allaqachon yaratilgan. Login orqali kiring.');
      }
      throw AuthFailure(_mapFirebaseError(e));
    }
  }

  Future<void> _discard(UserCredential? credential) async {
    try {
      await credential?.user?.delete();
    } catch (_) {
      // Hisob o'chmasa ham kirishga xalaqit bermaydi - u bazada hech
      // qanday huquqqa ega emas.
    }
    await _auth.signOut();
  }

  Future<AdminProfile> adminSignIn({
    required String login,
    required String password,
  }) async {
    final cleanLogin = sanitizeLogin(login);
    try {
      await _auth.signOut();
      // Login -> email indeksi kalit bo'yicha hammaga ochiq: ro'yxatini
      // olib bo'lmaydi, faqat aniq loginni bilgan odam topadi.
      final index = await _read(_db.ref('${DbPaths.adminLogins}/$cleanLogin'));
      final email = _emailOf(index.value);
      if (email == null) {
        throw AuthFailure('Login yoki parol noto\'g\'ri.');
      }

      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = credential.user!.uid;
      final admin = await _read(_db.ref('${DbPaths.admins}/$uid'));
      if (!admin.exists) {
        await _auth.signOut();
        throw AuthFailure('Bu hisob boshqaruvchi emas.');
      }
      final storedLogin = admin.child('login').value as String?;
      return AdminProfile(uid: uid, login: storedLogin ?? cleanLogin);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapAdminError(e));
    } on FirebaseException catch (e) {
      // Hisobga kirilgan, lekin ma'lumotni o'qib bo'lmadi - yarim kirgan
      // holat qolmasin.
      await _auth.signOut();
      throw AuthFailure(_mapFirebaseError(e));
    } on AuthFailure {
      await _auth.signOut();
      rethrow;
    }
  }

  /// Joriy boshqaruvchining logini. Sessiya yo'q yoki o'qib bo'lmasa null.
  Future<String?> resolveCurrentAdminLogin() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;
    try {
      final snapshot = await _read(_db.ref('${DbPaths.admins}/$uid/login'));
      return snapshot.value as String?;
    } catch (_) {
      return null;
    }
  }

  /// Boshqaruvchining login va/yoki parolini bitta amalda o'zgartiradi.
  ///
  /// Login o'zgarishi Firebase Auth email'iga UMUMAN tegmaydi - faqat
  /// bazadagi `admins/<uid>/login` va uning `admin_logins` indeksini
  /// yangilaydi. Email hisob yaratilgandan beri o'zgarmagan, shu sabab
  /// qayta autentifikatsiya har doim o'sha (barqaror) email bilan ishlaydi.
  ///
  /// [newLogin] null bo'lsa login o'zgarmaydi, [newPassword] null bo'lsa
  /// parol o'zgarmaydi.
  Future<void> updateAdminCredentials({
    required String currentPassword,
    String? newLogin,
    String? newPassword,
  }) async {
    final user = _auth.currentUser;
    final currentEmail = user?.email;
    if (user == null || currentEmail == null) {
      throw AuthFailure('Sessiya topilmadi. Chiqib, qaytadan kiring.');
    }
    if (newLogin == null && newPassword == null) return;

    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: currentEmail,
          password: currentPassword,
        ),
      );

      if (newPassword != null) {
        await user.updatePassword(newPassword);
      }

      if (newLogin != null) {
        final clean = sanitizeLogin(newLogin);
        final existing = await _read(_db.ref('${DbPaths.adminLogins}/$clean'));
        final existingUid =
            existing.value is Map ? (existing.value as Map)['uid'] : null;
        if (existing.exists && existingUid != user.uid) {
          throw AuthFailure('Bu login band. Boshqa login tanlang.');
        }

        final oldLoginSnapshot =
            await _read(_db.ref('${DbPaths.admins}/${user.uid}/login'));
        final oldLogin = oldLoginSnapshot.value as String?;

        final updates = <String, Object?>{
          '${DbPaths.admins}/${user.uid}/login': clean,
        };
        if (oldLogin != clean) {
          updates['${DbPaths.adminLogins}/$clean'] = {
            'uid': user.uid,
            'email': currentEmail,
          };
          if (oldLogin != null) {
            // Eski login endi hech kimga tegishli emas - bo'shatamiz.
            updates['${DbPaths.adminLogins}/$oldLogin'] = null;
          }
        }
        await _db.ref().update(updates);
      }
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapCredentialsError(e));
    } on FirebaseException catch (e) {
      throw AuthFailure(_mapFirebaseError(e));
    }
  }

  // ----------------------------------------------------------------- xodim

  /// Xodim telefon raqami va PIN-kod bilan kiradi.
  ///
  /// Har bir xodimning o'z Firebase hisobi bor. Kirgandan keyin baza uni
  /// taniydi: faqat o'z filialining ma'lumotini ko'ra oladi, nofaol
  /// qilingan xodim esa hech narsani ko'rmaydi.
  Future<StaffProfile> employeeSignIn({
    required String phone,
    required String pin,
  }) async {
    final key = staffLoginKey(phone);
    try {
      await _auth.signOut();
      final index = await _read(_db.ref('${DbPaths.staffLogins}/$key'));
      final email = _emailOf(index.value);
      if (email == null) {
        throw AuthFailure('Bunday telefon raqamli xodim topilmadi.');
      }

      try {
        await _auth.signInWithEmailAndPassword(
          email: email,
          password: staffPassword(pin),
        );
      } on FirebaseAuthException catch (e) {
        throw AuthFailure(_mapStaffError(e));
      }

      final uid = _auth.currentUser!.uid;
      final branchId =
          (await _read(_db.ref('${DbPaths.staff}/$uid'))).value as String?;
      if (branchId == null) {
        await _auth.signOut();
        throw AuthFailure('Xodim hisobi topilmadi. Boshqaruvchiga murojaat '
            'qiling.');
      }

      // Filial avval tekshiriladi: to'xtatilgan filialning ma'lumoti
      // xodimga umuman ochilmaydi, ya'ni keyingi so'rov rad etiladi.
      final branchSnap = await _read(_db.ref('${DbPaths.branches}/$branchId'));
      final branch = branchSnap.value is Map
          ? Branch.fromMap(branchId, branchSnap.value as Map)
          : Branch(id: branchId, name: '');
      if (branch.paused) {
        await _auth.signOut();
        throw AuthFailure(branchPausedMessage);
      }

      final DataSnapshot employeeSnap;
      try {
        employeeSnap =
            await _read(BranchDb(_db, branchId).employees.child(uid));
      } on FirebaseException catch (e) {
        // Nofaol xodimga filial ma'lumoti umuman ochilmaydi.
        await _auth.signOut();
        if (e.code == 'permission-denied') throw AuthFailure(_inactive);
        rethrow;
      }
      final raw = employeeSnap.value;
      if (raw is! Map) {
        await _auth.signOut();
        throw AuthFailure('Xodim hisobi topilmadi.');
      }
      final employee = Employee.fromMap(uid, raw);
      if (!employee.active) {
        await _auth.signOut();
        throw AuthFailure(_inactive);
      }

      return StaffProfile(employee: employee, branch: branch);
    } on FirebaseException catch (e) {
      await _auth.signOut();
      throw AuthFailure(_mapFirebaseError(e));
    } on AuthFailure {
      // Masalan server javob bermadi - yarim kirgan holat qolmasin.
      await _auth.signOut();
      rethrow;
    }
  }

  static const branchPausedMessage =
      'Filial faoliyati vaqtincha to\'xtatilgan. Boshqaruvchiga murojaat '
      'qiling.';

  static const _inactive =
      'Hisobingiz faol emas. Boshqaruvchiga murojaat qiling.';

  Future<void> signOut() => _auth.signOut();

  // -------------------------------------------------------------- yordamchi

  static String? _emailOf(Object? value) {
    if (value is Map) return value['email'] as String?;
    return null;
  }

  String _mapStaffError(FirebaseAuthException e) {
    switch (e.code) {
      case 'wrong-password':
      case 'invalid-credential':
      case 'user-not-found':
        return 'PIN-kod noto\'g\'ri.';
      case 'user-disabled':
        return _inactive;
      case 'too-many-requests':
        return 'Juda ko\'p urinish bo\'ldi. Bir necha daqiqadan so\'ng '
            'qayta urining.';
      case 'network-request-failed':
        return 'Internet aloqasini tekshiring.';
      default:
        return 'Kirib bo\'lmadi: ${e.message ?? e.code}';
    }
  }

  String _mapCredentialsError(FirebaseAuthException e) {
    switch (e.code) {
      case 'wrong-password':
      case 'invalid-credential':
        return 'Joriy parol noto\'g\'ri.';
      case 'weak-password':
        return 'Yangi parol juda oddiy. Kamida 6 ta belgi kiriting.';
      case 'requires-recent-login':
        return 'Xavfsizlik uchun tizimdan chiqib, qaytadan kiring.';
      case 'too-many-requests':
        return 'Juda ko\'p urinish. Bir necha daqiqadan so\'ng urining.';
      case 'network-request-failed':
        return 'Internet aloqasini tekshiring.';
      default:
        return 'Xatolik: ${e.message ?? e.code}';
    }
  }

  String _mapFirebaseError(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return 'Ruxsat rad etildi. Firebase Database qoidalarini tekshiring.';
      case 'network-request-failed':
      case 'unavailable':
      case 'network-error':
      case 'disconnected':
        return 'Internet aloqasini tekshiring.';
      default:
        return 'Xatolik yuz berdi: ${e.message ?? e.code}';
    }
  }

  String _mapAdminError(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'Bu login band. Boshqa login tanlang.';
      case 'weak-password':
        return 'Parol juda oddiy. Kamida 6 ta belgi kiriting.';
      case 'user-not-found':
      case 'invalid-credential':
      case 'wrong-password':
        return 'Login yoki parol noto\'g\'ri.';
      case 'invalid-email':
        return 'Login formatida xatolik bor.';
      case 'too-many-requests':
        return 'Juda ko\'p urinish. Bir necha daqiqadan so\'ng urining.';
      case 'network-request-failed':
        return 'Internet aloqasini tekshiring.';
      case 'operation-not-allowed':
        return 'Firebase Console > Authentication > Sign-in method '
            'bo\'limida "Email/Password" usulini yoqing.';
      default:
        return 'Xatolik yuz berdi: ${e.message ?? e.code}';
    }
  }
}
