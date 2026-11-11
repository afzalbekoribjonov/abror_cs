import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../branding/logo.dart';
import '../../services/auth_service.dart';
import '../../services/session_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/phone.dart';
import '../../widgets/pin_pad.dart';
import '../../widgets/ui_kit.dart';
import '../home/app_home.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.message});

  /// Login ekranining tepasida ko'rsatiladigan izoh - masalan xodim nofaol
  /// qilingani uchun tizimdan chiqarilganda.
  final String? message;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  int _tab = 0; // 0 = xodim, 1 = boshqaruvchi

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final top = MediaQuery.of(context).padding.top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: SingleChildScrollView(
          child: Column(
            children: [
              // Tepadagi ko'k qism - logotip va ilova nomi.
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(24, top + 28, 24, 60),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: AppColors.heroGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius:
                      BorderRadius.vertical(bottom: Radius.circular(32)),
                ),
                child: Column(
                  children: [
                    const AppLogo(width: 168),
                    const SizedBox(height: 12),
                    Text(
                      appName,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.brandLime,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
              // Forma kartasi ko'k qism ustiga biroz chiqib turadi.
              Transform.translate(
                offset: const Offset(0, -36),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: AppCard(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
                      radius: 24,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.message != null) ...[
                            _Notice(text: widget.message!),
                            const SizedBox(height: 16),
                          ],
                          _RoleToggle(
                            value: _tab,
                            onChanged: (v) => setState(() => _tab = v),
                          ),
                          const SizedBox(height: 22),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: _tab == 0
                                ? const _EmployeeLoginForm(key: ValueKey('emp'))
                                : const _AdminLoginForm(key: ValueKey('admin')),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleToggle extends StatelessWidget {
  const _RoleToggle({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          _segment(context, 'Xodim', 0),
          _segment(context, 'Boshqaruvchi', 1),
        ],
      ),
    );
  }

  Widget _segment(BuildContext context, String label, int index) {
    final selected = value == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? context.colorSurface : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              color: selected ? AppColors.primary : context.colorTextSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _EmployeeLoginForm extends StatefulWidget {
  const _EmployeeLoginForm({super.key});

  @override
  State<_EmployeeLoginForm> createState() => _EmployeeLoginFormState();
}

class _EmployeeLoginFormState extends State<_EmployeeLoginForm> {
  final _phoneCtrl = TextEditingController();
  final _pinPadKey = GlobalKey<PinPadState>();
  late final _authService = AuthService();
  final _sessionService = SessionService();

  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _onPinCompleted(String pin) async {
    final phone = _phoneCtrl.text.trim();
    if (!isCompletePhone(phone)) {
      setState(() => _error = 'Avval telefon raqamini to\'liq kiriting');
      _pinPadKey.currentState?.clear();
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await _authService.employeeSignIn(phone: phone, pin: pin);
      final employee = profile.employee;
      await _sessionService.saveEmployeeSession(
        userId: employee.id,
        userName: employee.fullName,
        branch: profile.branch,
        access: employee.access,
      );
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => AppHome(
            session: Session.employee(
              userId: employee.id,
              userName: employee.fullName,
              branch: profile.branch,
              access: employee.access,
            ),
          ),
        ),
        (route) => false,
      );
    } on AuthFailure catch (e) {
      setState(() => _error = e.message);
      _pinPadKey.currentState?.clear();
    } catch (_) {
      setState(() => _error = 'Kutilmagan xatolik. Qayta urining.');
      _pinPadKey.currentState?.clear();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))
          ],
          decoration: const InputDecoration(
            labelText: 'Telefon raqami',
            hintText: '+998 90 123 45 67',
          ),
        ),
        const SizedBox(height: 22),
        Text('4 xonali PIN-kodni kiriting', style: theme.textTheme.bodySmall),
        const SizedBox(height: 16),
        IgnorePointer(
          ignoring: _loading,
          child: Opacity(
            opacity: _loading ? 0.5 : 1,
            child: PinPad(key: _pinPadKey, onCompleted: _onPinCompleted),
          ),
        ),
        if (_loading) ...[
          const SizedBox(height: 16),
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
      ],
    );
  }
}

class _AdminLoginForm extends StatefulWidget {
  const _AdminLoginForm({super.key});

  @override
  State<_AdminLoginForm> createState() => _AdminLoginFormState();
}

class _AdminLoginFormState extends State<_AdminLoginForm> {
  final _loginCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  late final _authService = AuthService();
  final _sessionService = SessionService();

  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _loginCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final login = _loginCtrl.text.trim();
    final pass = _passCtrl.text;
    if (login.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Login va parolni kiriting');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final admin =
          await _authService.adminSignIn(login: login, password: pass);
      await _sessionService.saveAdminSession(
        userId: admin.uid,
        userName: admin.login,
      );
      // Shu telefonda oldin tanlangan filial bo'lsa - o'sha ochiladi.
      final previous = await _sessionService.loadSession();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => AppHome(
            session: Session.admin(
              userId: admin.uid,
              userName: admin.login,
              branch: previous.branch,
            ),
          ),
        ),
        (route) => false,
      );
    } on AuthFailure catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Kutilmagan xatolik. Qayta urining.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _loginCtrl,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Login'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _passCtrl,
          obscureText: _obscure,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Parol',
            suffixIcon: IconButton(
              icon: Icon(_obscure
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Colors.white,
                  ),
                )
              : const Text('Kirish'),
        ),
      ],
    );
  }
}

/// Login ekranidagi izoh qutisi.
class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded,
              size: 18, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
