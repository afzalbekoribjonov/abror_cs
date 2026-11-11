import 'package:shared_preferences/shared_preferences.dart';

import '../models/branch.dart';
import '../models/staff_access.dart';

enum SessionRole { none, employee, admin }

/// Qurilmada saqlangan sessiya.
///
/// Ilova qayta ochilganda tarmoqni kutmasdan darhol ish ekraniga
/// o'tiladi - ma'lumotning o'zi keyin Firebase keshidan va serverdan
/// keladi. Firebase hisobi (kim kirgani) alohida, Firebase'ning o'zida
/// saqlanadi; bu yerda faqat ko'rsatish uchun kerak bo'ladigan narsalar.
class Session {
  const Session.none()
      : role = SessionRole.none,
        userId = '',
        userName = '',
        branch = null,
        access = const StaffAccess.none();

  const Session.employee({
    required this.userId,
    required this.userName,
    required Branch this.branch,
    required this.access,
  }) : role = SessionRole.employee;

  const Session.admin({
    required this.userId,
    required this.userName,
    this.branch,
  })  : role = SessionRole.admin,
        access = const StaffAccess.admin();

  final SessionRole role;
  final String userId;
  final String userName;

  /// Xodim uchun - uning filiali. Boshqaruvchi uchun - oxirgi tanlagan
  /// filiali (hali tanlamagan bo'lsa null).
  final Branch? branch;

  /// Vakolatlar. Xodimda ular jonli yangilanadi (qarang: `BranchHome`),
  /// bu yerda esa oxirgi ma'lum holat - tarmoqsiz ochilganda ham ishlaydi.
  final StaffAccess access;

  bool get isSignedIn => role != SessionRole.none;
}

class SessionService {
  static const _kRole = 'session_role';
  static const _kUserId = 'session_user_id';
  static const _kUserName = 'session_user_name';
  static const _kBranchId = 'session_branch_id';
  static const _kBranchName = 'session_branch_name';
  static const _kSections = 'session_sections';
  static const _kPermissions = 'session_permissions';

  static const _allKeys = [
    _kRole,
    _kUserId,
    _kUserName,
    _kBranchId,
    _kBranchName,
    _kSections,
    _kPermissions,
  ];

  Future<Session> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString(_kUserId);
    if (userId == null || userId.isEmpty) return const Session.none();
    final userName = prefs.getString(_kUserName) ?? '';
    final branchId = prefs.getString(_kBranchId);
    final branch = branchId == null || !Branch.slots.contains(branchId)
        ? null
        : Branch(id: branchId, name: prefs.getString(_kBranchName) ?? '');

    switch (prefs.getString(_kRole)) {
      case 'admin':
        return Session.admin(
          userId: userId,
          userName: userName,
          branch: branch,
        );
      case 'employee':
        if (branch == null) return const Session.none();
        return Session.employee(
          userId: userId,
          userName: userName,
          branch: branch,
          access: StaffAccess.fromKeys(
            prefs.getStringList(_kSections) ?? const [],
            permissionKeys: prefs.getStringList(_kPermissions) ?? const [],
          ),
        );
      default:
        return const Session.none();
    }
  }

  Future<void> saveEmployeeSession({
    required String userId,
    required String userName,
    required Branch branch,
    required StaffAccess access,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRole, 'employee');
    await prefs.setString(_kUserId, userId);
    await prefs.setString(_kUserName, userName);
    await _saveBranch(prefs, branch);
    await prefs.setStringList(_kSections, access.sectionKeys);
    await prefs.setStringList(_kPermissions, access.permissionKeys);
  }

  Future<void> saveAdminSession({
    required String userId,
    required String userName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRole, 'admin');
    await prefs.setString(_kUserId, userId);
    await prefs.setString(_kUserName, userName);
    await prefs.remove(_kSections);
    await prefs.remove(_kPermissions);
  }

  /// Boshqaruvchi tanlagan filial - keyingi safar shu filial ochiladi.
  /// Xodim uchun esa filial nomi o'zgarganda yangilanadi.
  Future<void> saveBranch(Branch branch) async {
    final prefs = await SharedPreferences.getInstance();
    await _saveBranch(prefs, branch);
  }

  Future<void> _saveBranch(SharedPreferences prefs, Branch branch) async {
    await prefs.setString(_kBranchId, branch.id);
    await prefs.setString(_kBranchName, branch.name);
  }

  /// Xodimning ismi yoki vakolati o'zgarganda.
  Future<void> updateEmployeeProfile({
    required String userName,
    required StaffAccess access,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserName, userName);
    await prefs.setStringList(_kSections, access.sectionKeys);
    await prefs.setStringList(_kPermissions, access.permissionKeys);
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in _allKeys) {
      await prefs.remove(key);
    }
  }
}
