import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../firebase_options.dart';
import 'auth_service.dart';

/// Xodimlarning Firebase hisoblarini boshqaruvchi telefonidan boshqarish.
///
/// Firebase'da hisob yaratilganda u darhol shu hisobga kiradi - ya'ni
/// asosiy ilovada qilinsa, boshqaruvchi tizimdan chiqib ketardi. Shu
/// sabab barcha amallar alohida, ikkinchi Firebase nusxasida bajariladi
/// va oxirida undan chiqiladi. Boshqaruvchining o'z sessiyasiga tegilmaydi.
///
/// PIN almashtirish va o'chirish uchun xodimning joriy PIN-kodi kerak -
/// u `staffSecrets` tugunida turadi, uni faqat boshqaruvchi o'qiy oladi.
class StaffAccounts {
  const StaffAccounts();

  static const _appName = 'staff-accounts';
  static FirebaseApp? _app;

  Future<FirebaseAuth> _auth() async {
    var app = _app;
    if (app == null) {
      for (final existing in Firebase.apps) {
        if (existing.name == _appName) app = existing;
      }
      app ??= await Firebase.initializeApp(
        name: _appName,
        options: DefaultFirebaseOptions.currentPlatform,
      );
      _app = app;
    }
    return FirebaseAuth.instanceFor(app: app);
  }

  /// Yangi hisob ochadi va uning uid'ini qaytaradi.
  Future<String> create({required String email, required String pin}) async {
    final auth = await _auth();
    try {
      final credential = await auth.createUserWithEmailAndPassword(
        email: email,
        password: staffPassword(pin),
      );
      return credential.user!.uid;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    } finally {
      await auth.signOut();
    }
  }

  /// PIN-kodni almashtiradi. Hisob (uid) o'zgarmaydi - xodimning
  /// buyurtmalardagi barcha izi o'z joyida qoladi.
  Future<void> changePin({
    required String email,
    required String oldPin,
    required String newPin,
  }) async {
    final auth = await _auth();
    try {
      final credential = await auth.signInWithEmailAndPassword(
        email: email,
        password: staffPassword(oldPin),
      );
      await credential.user!.updatePassword(staffPassword(newPin));
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    } finally {
      await auth.signOut();
    }
  }

  /// Hisobni butunlay o'chiradi. Hisob allaqachon yo'q bo'lsa - xato emas.
  Future<void> delete({required String email, required String pin}) async {
    final auth = await _auth();
    try {
      final credential = await auth.signInWithEmailAndPassword(
        email: email,
        password: staffPassword(pin),
      );
      await credential.user!.delete();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') return;
      throw AuthFailure(_message(e));
    } finally {
      await auth.signOut();
    }
  }

  String _message(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'Bu xodim hisobi allaqachon mavjud.';
      case 'network-request-failed':
        return 'Internet aloqasini tekshiring.';
      case 'too-many-requests':
        return 'Juda ko\'p urinish. Bir necha daqiqadan so\'ng urining.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Xodim hisobiga ulanib bo\'lmadi (saqlangan PIN mos emas).';
      case 'operation-not-allowed':
        return 'Firebase Console > Authentication > Sign-in method '
            'bo\'limida "Email/Password" usulini yoqing.';
      default:
        return 'Xodim hisobi bilan xatolik: ${e.message ?? e.code}';
    }
  }
}
