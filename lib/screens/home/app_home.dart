import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import '../../models/branch.dart';
import '../../models/employee.dart';
import '../../models/staff_access.dart';
import '../../services/auth_service.dart';
import '../../services/branch_service.dart';
import '../../services/db_paths.dart';
import '../../services/employee_service.dart';
import '../../services/session_service.dart';
import '../../services/sign_out.dart';
import '../../services/workspace.dart';
import '../../widgets/stream_error_view.dart';
import '../admin/branch_form_screen.dart';
import '../splash/splash_screen.dart';
import 'home_shell.dart';

/// Kirgandan keyingi ildiz ekran.
///
/// Filialni aniqlaydi va o'sha filialning ish maydonini ([HomeShell])
/// ochadi. Filial almashganda ish maydoni butunlay qaytadan quriladi
/// (kaliti - filial), shunda hech bir ekran eski filial ma'lumotini
/// ko'rsatib qolmaydi.
class AppHome extends StatelessWidget {
  const AppHome({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return session.role == SessionRole.admin
        ? _AdminHome(session: session)
        : _EmployeeHome(session: session);
  }
}

// ---------------------------------------------------------------------------
// Boshqaruvchi
// ---------------------------------------------------------------------------

class _AdminHome extends StatefulWidget {
  const _AdminHome({required this.session});

  final Session session;

  @override
  State<_AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<_AdminHome> {
  late Stream<List<Branch>> _branches = BranchService().streamBranches();

  /// Tanlangan filial. Ilova ochilganda oxirgi tanlangani darhol
  /// ko'rsatiladi - ro'yxat serverdan kelishini kutib o'tirmaymiz.
  late Branch? _selected = widget.session.branch;

  void _select(Branch branch) {
    if (branch != _selected) setState(() => _selected = branch);
    SessionService().saveBranch(branch);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Branch>>(
      stream: _branches,
      builder: (context, snapshot) {
        final branches = snapshot.data;
        final selected = _selected;

        if (branches == null) {
          if (snapshot.hasError && selected == null) {
            return Scaffold(
              body: StreamErrorView(
                error: snapshot.error!,
                onRetry: () => setState(
                    () => _branches = BranchService().streamBranches()),
              ),
            );
          }
          if (selected == null) return const SplashScreen();
          return _shell(selected, [selected]);
        }

        if (branches.isEmpty) {
          // Boshqaruvchi bor, lekin filial yo'q - avval filial ochiladi.
          return BranchFormScreen(
            existing: const [],
            isFirst: true,
            onSaved: _select,
          );
        }

        final current = branches.firstWhere(
          (b) => b.id == selected?.id,
          orElse: () => branches.first,
        );
        if (current != selected) {
          // Nomi o'zgargan yoki tanlangan filial yo'q bo'lib qolgan - yangi
          // holat qurilmaga ham yoziladi.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _select(current);
          });
        }
        return _shell(current, branches);
      },
    );
  }

  Widget _shell(Branch branch, List<Branch> branches) {
    Workspace.instance
      ..isAdmin = true
      ..select(branch);
    return HomeShell(
      key: ValueKey(branch.id),
      currentUserId: widget.session.userId,
      currentUserName: widget.session.userName,
      access: const StaffAccess.admin(),
      branch: branch,
      branches: branches,
      onSelectBranch: _select,
    );
  }
}

// ---------------------------------------------------------------------------
// Xodim
// ---------------------------------------------------------------------------

class _EmployeeHome extends StatefulWidget {
  const _EmployeeHome({required this.session});

  final Session session;

  @override
  State<_EmployeeHome> createState() => _EmployeeHomeState();
}

class _EmployeeHomeState extends State<_EmployeeHome> {
  late Branch _branch = widget.session.branch!;
  late StaffAccess _access = widget.session.access;
  late String _name = widget.session.userName;

  StreamSubscription<Employee?>? _employeeSub;
  StreamSubscription<DatabaseEvent>? _branchSub;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    Workspace.instance
      ..isAdmin = false
      ..select(_branch);

    // Vakolatlar jonli: boshqaruvchi biror bo'limni yoqsa yoki o'chirsa,
    // xodimning telefonida darhol o'zgaradi - qayta kirish shart emas.
    _employeeSub = EmployeeService(branchId: _branch.id)
        .streamEmployee(widget.session.userId)
        .listen(_onEmployee, onError: _onError);

    _branchSub = FirebaseDatabase.instance
        .ref('${DbPaths.branches}/${_branch.id}')
        .onValue
        .listen((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) {
        _forceSignOut('Filialingiz o\'chirilgan. Boshqaruvchiga murojaat '
            'qiling.');
        return;
      }
      final branch = Branch.fromMap(_branch.id, raw);
      if (branch.paused) {
        _forceSignOut(AuthService.branchPausedMessage);
        return;
      }
      if (branch == _branch || !mounted) return;
      Workspace.instance.select(branch);
      SessionService().saveBranch(branch);
      setState(() => _branch = branch);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _employeeSub?.cancel();
    _branchSub?.cancel();
    super.dispose();
  }

  void _onEmployee(Employee? employee) {
    if (employee == null || !employee.active) {
      _forceSignOut(_inactive);
      return;
    }
    final access = employee.access;
    final name = employee.fullName;
    if (access == _access && name == _name) return;
    SessionService().updateEmployeeProfile(userName: name, access: access);
    if (!mounted) return;
    final changedAccess = access != _access;
    setState(() {
      _access = access;
      _name = name;
    });
    if (changedAccess) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Vakolatlaringiz yangilandi')),
      );
    }
  }

  static const _inactive =
      'Hisobingiz faol emas. Boshqaruvchiga murojaat qiling.';

  Future<void> _onError(Object error) async {
    // Nofaol xodimga ham, to'xtatilgan filial xodimiga ham baza filial
    // ma'lumotini umuman bermaydi - sababini aniqlab, mos xabar beramiz.
    if (error is! FirebaseException || error.code != 'permission-denied') {
      return;
    }
    var message = _inactive;
    try {
      final snap = await FirebaseDatabase.instance
          .ref('${DbPaths.branches}/${_branch.id}/paused')
          .get();
      if (snap.value == true) message = AuthService.branchPausedMessage;
    } catch (_) {}
    _forceSignOut(message);
  }

  Future<void> _forceSignOut(String message) async {
    if (_signingOut || !mounted) return;
    _signingOut = true;
    await signOutAndShowLogin(Navigator.of(context), message: message);
  }

  @override
  Widget build(BuildContext context) {
    return HomeShell(
      key: ValueKey(_branch.id),
      currentUserId: widget.session.userId,
      currentUserName: _name,
      access: _access,
      branch: _branch,
      branches: [_branch],
    );
  }
}
