import 'package:firebase_database/firebase_database.dart';

import '../models/branch.dart';
import 'db_paths.dart';

/// Joriy ish maydoni: hozir qaysi filial bilan ishlanyapti.
///
/// Xodim uchun bu - uning o'z filiali (o'zgarmaydi). Boshqaruvchi esa
/// bosh sahifaning chap yuqorisidan filialni almashtiradi - shunda
/// barcha bo'limlar, statistika va sozlamalar o'sha filialga o'tadi.
///
/// Xizmatlar (OrderService va boshqalar) filialni shu yerdan oladi. Ular
/// ekranlar ichida yaratiladi, ekranlar esa filial almashganda qaytadan
/// quriladi (qarang: `AppHome`) - shu sabab bu yerda tinglovchilar yo'q.
class Workspace {
  Workspace._();

  static final instance = Workspace._();

  Branch? _branch;

  /// Kirgan foydalanuvchi boshqaruvchimi. Xodim olgan pul kassaga
  /// topshirilguncha uning hisobida turadi, boshqaruvchi olgani esa
  /// to'g'ridan-to'g'ri kassada (qarang: `CashService`).
  bool isAdmin = false;

  /// Joriy filial. Tanlanmagan bo'lsa null.
  Branch? get branch => _branch;

  bool get hasBranch => _branch != null;

  /// Joriy filial kaliti. Filial tanlanmasdan oldin chaqirilsa - bu
  /// dasturdagi xato, shu sabab darhol aniq xabar bilan to'xtaydi.
  String get branchId {
    final branch = _branch;
    if (branch == null) {
      throw StateError(
          'Filial tanlanmagan - Workspace.select() chaqirilmagan.');
    }
    return branch.id;
  }

  String get branchName => _branch?.displayName ?? '';

  BranchDb db([FirebaseDatabase? database]) =>
      BranchDb(database ?? FirebaseDatabase.instance, branchId);

  void select(Branch branch) => _branch = branch;

  /// Tizimdan chiqishda.
  void clear() {
    _branch = null;
    isAdmin = false;
  }
}
