import 'package:flutter/material.dart';

import '../layout/app_layout.dart';
import '../models/staff_access.dart';
import '../models/staff_permission.dart';
import '../models/work_section.dart';
import '../screens/activity/my_activity_screen.dart';
import '../screens/admin/admin_home_screen.dart';
import '../screens/admin/debtors_screen.dart';
import '../screens/admin/dispatchers_screen.dart';
import '../screens/admin/expenses_screen.dart';
import '../screens/admin/income_activity_screen.dart';
import '../screens/admin/warehouse_screen.dart';
import '../screens/customers/customer_history_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../theme/app_colors.dart';
import 'logout_action.dart';

/// Bo'lim ekranlari AppBar'idagi yagona menyu tugmasi.
///
/// Ilgari har bir vakolat uchun alohida ikonka qo'yilardi - vakolatlari
/// ko'p xodimda ular sarlavhani siqib, sig'may qolardi. Endi hammasi
/// shu menyuda: vakolat berilgan bo'limlargina ro'yxatda ko'rinadi.
class SectionMenuAction extends StatelessWidget {
  const SectionMenuAction({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  void _open(BuildContext context, WidgetBuilder builder) {
    Navigator.of(context).push(MaterialPageRoute(builder: builder));
  }

  /// Menyuda nechta bo'lim chiqishi - hech narsa bo'lmasa tugma
  /// ko'rsatilmaydi.
  List<_MenuEntry> _entries(BuildContext context) {
    return [
      // Pul qabul qila oladigan har bir xodim: qo'lidagi pul va kassaga
      // topshirish shu sahifada.
      if (access.has(WorkSection.yetgazma) ||
          access.can(StaffPermission.debtors))
        _MenuEntry(
          icon: Icons.account_balance_wallet_rounded,
          label: 'Mening faoliyatim',
          onTap: () => _open(
            context,
            (_) => MyActivityScreen(
              currentUserId: currentUserId,
              currentUserName: currentUserName,
              access: access,
            ),
          ),
        ),
      if (access.can(StaffPermission.reports))
        _MenuEntry(
          icon: Icons.insights_rounded,
          label: 'Daromad va faollik',
          onTap: () => _open(
            context,
            (_) => IncomeActivityScreen(
              currentUserId: currentUserId,
              currentUserName: currentUserName,
              access: access,
            ),
          ),
        ),
      if (access.can(StaffPermission.expenses))
        _MenuEntry(
          icon: Icons.receipt_long_rounded,
          label: 'Chiqimlar',
          onTap: () => _open(
            context,
            (_) => ExpensesScreen(
              currentUserId: currentUserId,
              currentUserName: currentUserName,
            ),
          ),
        ),
      if (access.can(StaffPermission.debtors))
        _MenuEntry(
          icon: Icons.account_balance_wallet_outlined,
          label: 'Qarzdorlar',
          onTap: () => _open(
            context,
            (_) => DebtorsScreen(
              currentUserId: currentUserId,
              currentUserName: currentUserName,
              access: access,
            ),
          ),
        ),
      if (access.can(StaffPermission.customers))
        _MenuEntry(
          icon: Icons.person_search_rounded,
          label: 'Mijozlar',
          onTap: () => _open(
            context,
            (_) => CustomerHistoryScreen(
              currentUserId: currentUserId,
              currentUserName: currentUserName,
              access: access,
            ),
          ),
        ),
      if (access.can(StaffPermission.warehouse))
        _MenuEntry(
          icon: Icons.warehouse_rounded,
          label: 'Omborxona',
          onTap: () => _open(
            context,
            (_) => WarehouseScreen(
              currentUserId: currentUserId,
              currentUserName: currentUserName,
              access: access,
            ),
          ),
        ),
      if (access.can(StaffPermission.dispatchers))
        _MenuEntry(
          icon: Icons.support_agent_rounded,
          label: 'Dispetcherlar',
          onTap: () => _open(
            context,
            (_) => DispatchersScreen(
              currentUserId: currentUserId,
              currentUserName: currentUserName,
              access: access,
            ),
          ),
        ),
      _MenuEntry(
        icon: Icons.settings_rounded,
        label: 'Sozlamalar',
        divided: true,
        onTap: () => _open(
          context,
          (_) => SettingsScreen(
            employeeName: currentUserName,
            access: access,
          ),
        ),
      ),
      _MenuEntry(
        icon: Icons.logout_rounded,
        label: 'Chiqish',
        danger: true,
        onTap: () => LogoutAction.confirmAndLogout(context),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // Boshqaruvchida bu menyuning hamma bandi (sozlamalar, chiqish)
    // "Boshqaruv" panelida bor - har bir sarlavhada ikkinchi tugma
    // ortiqcha joy egallardi.
    if (access.isAdmin) return const SizedBox.shrink();
    final entries = _entries(context);
    return PopupMenuButton<int>(
      tooltip: 'Menyu',
      icon: const Icon(Icons.more_vert_rounded),
      position: PopupMenuPosition.under,
      // Menyu ochilgandan keyin sahifa o'zgarsa (oqim yangilansa)
      // indeks emas, aynan o'sha paytdagi amal bajarilishi kerak.
      onSelected: (index) => entries[index].onTap(),
      itemBuilder: (context) => [
        for (var i = 0; i < entries.length; i++)
          PopupMenuItem<int>(
            value: i,
            height: 46,
            child: _MenuRow(entry: entries[i]),
          ),
      ],
    );
  }
}

class _MenuEntry {
  const _MenuEntry({
    required this.icon,
    required this.label,
    required this.onTap,
    this.divided = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Yuqorisida ajratuvchi chiziq bo'lsinmi.
  final bool divided;
  final bool danger;
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.entry});

  final _MenuEntry entry;

  @override
  Widget build(BuildContext context) {
    final color = entry.danger ? AppColors.danger : null;
    final row = Row(
      children: [
        Icon(entry.icon, size: 19, color: color ?? AppColors.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            entry.label,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600, color: color),
          ),
        ),
      ],
    );
    if (!entry.divided) return row;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(height: 1),
        const SizedBox(height: 8),
        row,
      ],
    );
  }
}

/// Boshqaruvchi uchun AppBar'dagi "Boshqaruv" ikonkasi.
///
/// Pastki menyuda faqat to'rtta ish bo'limi qoladi - boshqaruv paneli
/// kundalik ish emas, shu sabab yuqori o'ng burchakda turadi.
///
/// Vakolati bo'lmagan xodimga umuman chizilmaydi.
class AdminPanelAction extends StatelessWidget {
  const AdminPanelAction({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  Widget build(BuildContext context) {
    // Desktopda barcha bo'limlar doimiy yon panelda turadi.
    if (!access.isAdmin || AppLayout.isDesktop(context)) {
      return const SizedBox.shrink();
    }
    return IconButton(
      tooltip: 'Boshqaruv',
      icon: const Icon(Icons.admin_panel_settings_rounded),
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AdminHomeScreen(
            currentUserId: currentUserId,
            currentUserName: currentUserName,
          ),
        ),
      ),
    );
  }
}
