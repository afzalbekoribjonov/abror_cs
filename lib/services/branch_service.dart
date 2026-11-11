import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_database/firebase_database.dart';

import '../models/branch.dart';
import '../utils/firebase_map.dart';
import 'db_paths.dart';
import 'staff_accounts.dart';

class BranchServiceException implements Exception {
  BranchServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Filiallar ro'yxati - jami [Branch.limit] tagacha.
///
/// Limit faqat ilovada emas, baza qoidalarida ham bor: filial kaliti
/// faqat `b1`, `b2` yoki `b3` bo'la oladi.
class BranchService {
  BranchService({FirebaseDatabase? database})
      : _db = database ?? FirebaseDatabase.instance;

  final FirebaseDatabase _db;

  DatabaseReference get _ref => _db.ref(DbPaths.branches);

  static List<Branch> _parse(Object? value) {
    final branches = <Branch>[];
    for (final entry in asFirebaseMap(value).entries) {
      if (entry.value is! Map) continue;
      if (!Branch.slots.contains(entry.key)) continue;
      branches.add(Branch.fromMap(entry.key, entry.value as Map));
    }
    branches.sort(Branch.compare);
    return branches;
  }

  /// Filiallar jonli ro'yxati. Tugun juda kichik (3 tagacha yozuv) va
  /// boshqaruvchi uni doim ko'rib turadi - shu sabab keshda ham saqlanadi.
  Stream<List<Branch>> streamBranches() {
    _ref.keepSynced(true).catchError((_) {});
    return _ref.onValue.map((event) => _parse(event.snapshot.value));
  }

  Future<List<Branch>> fetchBranches() async =>
      _parse((await _ref.get()).value);

  /// Yangi filial ochadi va uning kalitini qaytaradi.
  ///
  /// [copyProductsFrom] berilsa, o'sha filialning xizmatlari va narxlari
  /// yangi filialga ko'chiriladi (keyin alohida tahrirlanadi).
  Future<Branch> createBranch({
    required String name,
    String? copyProductsFrom,
  }) async {
    final existing = await _guard(fetchBranches);
    final slot = Branch.freeSlot(existing);
    if (slot == null) {
      throw BranchServiceException(
          'Filiallar soni ${Branch.limit} tadan oshmaydi.');
    }
    final trimmed = name.trim();
    if (existing.any((b) => b.name.toLowerCase() == trimmed.toLowerCase())) {
      throw BranchServiceException('Bu nomli filial allaqachon bor.');
    }

    final updates = <String, Object?>{
      '${DbPaths.branches}/$slot': {
        'name': trimmed,
        'createdAt': ServerValue.timestamp,
      },
    };

    if (copyProductsFrom != null) {
      final source =
          await _guard(() => BranchDb(_db, copyProductsFrom).products.get());
      for (final entry in asFirebaseMap(source.value).entries) {
        if (entry.value is! Map) continue;
        updates['${DbPaths.branch(slot)}/products/${entry.key}'] = {
          ...Map<String, Object?>.from(entry.value as Map),
          'createdAt': ServerValue.timestamp,
        };
      }
    }

    await _guard(() => _db.ref().update(updates));
    return Branch(id: slot, name: trimmed);
  }

  Future<void> renameBranch(String id, String name) async {
    final trimmed = name.trim();
    final existing = await _guard(fetchBranches);
    if (existing.any(
        (b) => b.id != id && b.name.toLowerCase() == trimmed.toLowerCase())) {
      throw BranchServiceException('Bu nomli filial allaqachon bor.');
    }
    await _guard(() => _ref.child(id).update({'name': trimmed}));
  }

  /// Filial faoliyatini vaqtincha to'xtatadi yoki qayta tiklaydi.
  ///
  /// To'xtatilgan filialning xodimlari darhol tizimdan chiqariladi va
  /// qayta kira olmaydi - bu baza qoidalarida ham ta'minlangan. Barcha
  /// ma'lumot (buyurtmalar, kassa, xodimlar) o'z joyida qoladi.
  Future<void> setPaused(String id, bool paused) => _guard(
        () => _ref.child(id).update({
          'paused': paused ? true : null,
          'pausedAt': paused ? ServerValue.timestamp : null,
        }),
      );

  /// Filial tugunlari - o'chirishda har biri alohida tozalanadi (baza
  /// qoidalari filial ildiziga to'g'ridan-to'g'ri yozishga ruxsat bermaydi).
  static const _branchNodes = [
    'orders',
    'counters',
    'employees',
    'products',
    'expenses',
    'handovers',
    'cashbox',
    'settings',
  ];

  /// Filialni butunlay o'chiradi: barcha buyurtmalari, xodimlari (ularning
  /// kirish hisoblari bilan), narxlari, chiqimlari va kassasi.
  ///
  /// Shartlar:
  ///  * yagona filialni o'chirib bo'lmaydi;
  ///  * xodimlar qo'lida kassaga topshirilmagan pul bo'lmasligi kerak -
  ///    aks holda o'sha pulning izi yo'qolardi.
  ///
  /// [onProgress] - ekranda ko'rsatiladigan bosqich matni.
  Future<void> deleteBranch(
    String id, {
    void Function(String step)? onProgress,
  }) async {
    final branches = await _guard(fetchBranches);
    if (branches.length <= 1) {
      throw BranchServiceException(
          'Yagona filialni o\'chirib bo\'lmaydi. Uning faoliyatini '
          'to\'xtatib qo\'yishingiz mumkin.');
    }
    final branch = BranchDb(_db, id);

    onProgress?.call('Kassa tekshirilmoqda');
    final cash = await _guard(() => branch.cashbox.get());
    for (final entry in asFirebaseMap(cash.value).entries) {
      final map = asFirebaseMap(entry.value);
      final left = ((map['cash'] as num?) ?? 0).abs() +
          ((map['card'] as num?) ?? 0).abs();
      if (left >= 1) {
        throw BranchServiceException(
            'Xodimlar qo\'lida kassaga topshirilmagan pul bor. Avval uni '
            'Kassa bo\'limida qabul qilib oling.');
      }
    }

    onProgress?.call('Xodimlar hisoblari o\'chirilmoqda');
    final employees = await _guard(() => branch.employees.get());
    final updates = <String, Object?>{};
    for (final entry in asFirebaseMap(employees.value).entries) {
      final uid = entry.key;
      final secret =
          await _guard(() => _db.ref('${DbPaths.staffSecrets}/$uid').get());
      final raw = asFirebaseMap(secret.value);
      final email = raw['email'] as String? ?? '';
      final pin = raw['pin'] as String? ?? '';
      final loginKey = raw['loginKey'] as String? ?? '';
      if (email.isNotEmpty && pin.isNotEmpty) {
        try {
          await const StaffAccounts().delete(email: email, pin: pin);
        } catch (_) {
          // Hisob o'chmasa ham xavfli emas: bazadagi bog'lanishi
          // o'chiriladi va u hech narsaga kira olmaydi.
        }
      }
      updates['${DbPaths.staff}/$uid'] = null;
      updates['${DbPaths.staffSecrets}/$uid'] = null;
      if (loginKey.isNotEmpty) {
        updates['${DbPaths.staffLogins}/$loginKey'] = null;
      }
    }

    onProgress?.call('Ma\'lumotlar o\'chirilmoqda');
    for (final node in _branchNodes) {
      updates['${branch.path}/$node'] = null;
    }
    updates['${DbPaths.branches}/$id'] = null;
    await _guard(() => _db.ref().update(updates));
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (e) {
      throw BranchServiceException(e.code == 'permission-denied'
          ? 'Ruxsat yo\'q. Bu amalni faqat boshqaruvchi bajara oladi.'
          : 'Saqlab bo\'lmadi. Internet aloqasini tekshiring.');
    }
  }
}
