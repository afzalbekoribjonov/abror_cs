import 'package:flutter/material.dart';

import '../../layout/desktop_nav.dart' show adminRoutePrefix;
import '../../models/staff_access.dart';
import '../../theme/app_colors.dart';
import '../../utils/wash_stats.dart' show WorkStage;
import '../cash/cash_screen.dart';
import '../customers/customer_history_screen.dart';
import '../dispatch/dispatch_screen.dart';
import '../salary/salary_screen.dart';
import '../settings/settings_screen.dart';
import '../staff/drivers_screen.dart';
import '../staff/workers_screen.dart';
import 'admin_credentials_screen.dart';
import 'branches_screen.dart';
import 'daily_report_screen.dart';
import 'debtors_screen.dart';
import 'dispatchers_screen.dart';
import 'employees_list_screen.dart';
import 'expenses_screen.dart';
import 'income_activity_screen.dart';
import 'orders_admin_screen.dart';
import 'products_admin_screen.dart';
import 'warehouse_screen.dart';

/// Kirgan boshqaruvchi - bo'lim ekranlarini ochish uchun kerak.
typedef AdminUser = ({String id, String name});

/// Boshqaruvning bitta bo'limi (Kassa, Xodimlar, ...).
class AdminDestination {
  const AdminDestination({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    required this.builder,
    this.subtitle,
  });

  /// Barqaror kalit - desktop yon panelida faol bo'limni belgilash uchun.
  final String id;
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final Widget Function(AdminUser user) builder;

  /// Bo'lim sahifasining marshrut nomi (qarang: `DesktopNav`).
  String get routeName => '$adminRoutePrefix$id';

  /// Bo'limni ochadigan marshrut - telefon va desktop bir xil ishlatadi.
  Route<void> route(AdminUser user) => MaterialPageRoute<void>(
        settings: RouteSettings(name: routeName),
        builder: (_) => builder(user),
      );
}

/// Sarlavhali bo'limlar guruhi ("Moliya", "Buyurtmalar", ...).
class AdminGroup {
  const AdminGroup(this.title, this.items);

  final String title;
  final List<AdminDestination> items;
}

const _access = StaffAccess.admin();

/// Nazorat - telefonda bosh sahifadagi tugma orqali, desktopda yon
/// paneldan ochiladi.
final nazoratDestination = AdminDestination(
  id: 'nazorat',
  title: 'Nazorat',
  icon: Icons.assignment_ind_rounded,
  color: AppColors.accent,
  builder: (u) => DispatchPage(
    currentUserId: u.id,
    currentUserName: u.name,
    access: _access,
  ),
);

/// Boshqaruv panelining barcha bo'limlari - YAGONA manba: telefondagi
/// "Boshqaruv" sahifasi ham, desktopdagi yon panel ham shu ro'yxatdan
/// quriladi.
final adminGroups = <AdminGroup>[
  AdminGroup('Moliya', [
    AdminDestination(
      id: 'cash',
      title: 'Kassa',
      icon: Icons.point_of_sale_rounded,
      color: AppColors.success,
      builder: (u) => CashScreen(currentUserId: u.id, currentUserName: u.name),
    ),
    AdminDestination(
      id: 'income',
      title: 'Daromad va faollik',
      icon: Icons.insights_rounded,
      color: AppColors.statusReadyDelivery,
      builder: (u) => IncomeActivityScreen(
        currentUserId: u.id,
        currentUserName: u.name,
        access: _access,
      ),
    ),
    AdminDestination(
      id: 'expenses',
      title: 'Chiqimlar',
      icon: Icons.receipt_long_rounded,
      color: AppColors.danger,
      builder: (u) =>
          ExpensesScreen(currentUserId: u.id, currentUserName: u.name),
    ),
    AdminDestination(
      id: 'debtors',
      title: 'Qarzdorlar',
      icon: Icons.account_balance_wallet_outlined,
      color: AppColors.warning,
      builder: (u) => DebtorsScreen(
        currentUserId: u.id,
        currentUserName: u.name,
        access: _access,
      ),
    ),
    AdminDestination(
      id: 'report',
      title: 'Kunlik hisobot',
      icon: Icons.summarize_rounded,
      color: AppColors.primary,
      builder: (_) => DailyReportScreen(day: DateTime.now()),
    ),
  ]),
  AdminGroup('Xodimlar faoliyati', [
    AdminDestination(
      id: 'dispatchers',
      title: 'Dispetcherlar',
      subtitle: 'Kim qancha buyurtma qabul qilgan',
      icon: Icons.support_agent_rounded,
      color: AppColors.primary,
      builder: (u) => DispatchersScreen(
        currentUserId: u.id,
        currentUserName: u.name,
        access: _access,
      ),
    ),
    AdminDestination(
      id: 'washers',
      title: 'Yuvuvchilar',
      subtitle: 'Yuvilgan hajm va ishbay',
      icon: Icons.local_laundry_service_rounded,
      color: AppColors.statusWashing,
      builder: (u) => WorkersScreen(
        stage: WorkStage.yuvildi,
        currentUserId: u.id,
        currentUserName: u.name,
        access: _access,
      ),
    ),
    AdminDestination(
      id: 'packers',
      title: 'Qadoqlovchilar',
      subtitle: 'Qadoqlangan hajm va ishbay',
      icon: Icons.inventory_2_rounded,
      color: AppColors.statusReadyDelivery,
      builder: (u) => WorkersScreen(
        stage: WorkStage.qadoqlandi,
        currentUserId: u.id,
        currentUserName: u.name,
        access: _access,
      ),
    ),
    AdminDestination(
      id: 'drivers',
      title: 'Dastavchilar',
      subtitle: 'Olib kelish, yetkazish, yig\'ilgan pul',
      icon: Icons.local_shipping_rounded,
      color: AppColors.statusPickup,
      builder: (u) => DriversScreen(
        currentUserId: u.id,
        currentUserName: u.name,
        access: _access,
      ),
    ),
    AdminDestination(
      id: 'payroll',
      title: 'Maosh',
      subtitle: 'Oylik, avans, bonus va ishbay narxlari',
      icon: Icons.workspace_premium_rounded,
      color: AppColors.success,
      builder: (u) =>
          SalaryScreen(currentUserId: u.id, currentUserName: u.name),
    ),
  ]),
  AdminGroup('Buyurtmalar', [
    AdminDestination(
      id: 'archive',
      title: 'Buyurtmalar arxivi',
      icon: Icons.calendar_month_rounded,
      color: AppColors.primary,
      builder: (u) =>
          OrdersAdminScreen(currentUserId: u.id, currentUserName: u.name),
    ),
    AdminDestination(
      id: 'warehouse',
      title: 'Omborxona',
      icon: Icons.warehouse_rounded,
      color: AppColors.statusWarehouse,
      builder: (u) => WarehouseScreen(
        currentUserId: u.id,
        currentUserName: u.name,
        access: _access,
      ),
    ),
    AdminDestination(
      id: 'customers',
      title: 'Mijozlar',
      icon: Icons.person_search_rounded,
      color: AppColors.statusWashing,
      builder: (u) => CustomerHistoryScreen(
        currentUserId: u.id,
        currentUserName: u.name,
        access: _access,
      ),
    ),
  ]),
  AdminGroup('Sozlamalar', [
    AdminDestination(
      id: 'branches',
      title: 'Filiallar',
      icon: Icons.storefront_rounded,
      color: AppColors.primary,
      builder: (_) => const BranchesScreen(),
    ),
    AdminDestination(
      id: 'employees',
      title: 'Xodimlar',
      icon: Icons.groups_rounded,
      color: AppColors.statusReadyDelivery,
      builder: (_) => const EmployeesListScreen(),
    ),
    AdminDestination(
      id: 'products',
      title: 'Xizmatlar va narxlar',
      icon: Icons.sell_rounded,
      color: AppColors.accent,
      builder: (_) => const ProductsAdminScreen(),
    ),
    AdminDestination(
      id: 'settings',
      title: 'Ilova sozlamalari',
      subtitle: 'Printer, chek, tun rejimi, PIN-kod',
      icon: Icons.tune_rounded,
      color: AppColors.statusWashing,
      builder: (u) => SettingsScreen(employeeName: u.name, access: _access),
    ),
    AdminDestination(
      id: 'credentials',
      title: 'Login va parol',
      icon: Icons.lock_outline_rounded,
      color: AppColors.danger,
      builder: (u) => AdminCredentialsScreen(currentLogin: u.name),
    ),
  ]),
];
