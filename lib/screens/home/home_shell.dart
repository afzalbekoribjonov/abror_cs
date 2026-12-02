import 'dart:async';

import 'package:flutter/material.dart';

import '../../layout/app_layout.dart';
import '../../layout/desktop_nav.dart';
import '../../models/branch.dart';
import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../models/staff_permission.dart';
import '../../models/work_section.dart';
import '../../services/order_service.dart';
import '../../services/photo_service.dart';
import '../../services/sound_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/driver_assignment.dart';
import '../../utils/warehouse.dart';
import '../../widgets/offline_banner.dart';
import '../../widgets/stream_error_view.dart';
import '../admin/admin_destinations.dart' show nazoratDestination;
import '../dashboard/dashboard_screen.dart';
import '../delivery/yetgazma_screen.dart';
import '../dispatch/dispatch_screen.dart';
import '../new_order/yangi_screen.dart';
import '../packaging/packaging_screen.dart';
import '../wash/wash_screen.dart';
import 'staff_home_screen.dart';

/// Bitta filialning ish maydoni: pastki navigatsiya + bo'limlar.
///
/// Birinchi bo'lim - "Asosiy": boshqaruvchida filialning to'liq
/// statistikasi, xodimda - o'zining faoliyati, qo'lidagi pul va daromadi.
/// Keyin ish bo'limlari. Xodimga faqat vakolati bor bo'limlar ko'rinadi -
/// boshqa bo'limlarning ma'lumoti umuman ochilmaydi.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    required this.branch,
    required this.branches,
    this.onSelectBranch,
  });

  final String currentUserId;
  final String currentUserName;

  /// Bo'limlar bo'yicha vakolatlar (admin uchun barchasi ochiq).
  final StaffAccess access;

  /// Joriy filial va (boshqaruvchi uchun) barcha filiallar.
  final Branch branch;
  final List<Branch> branches;

  /// Boshqaruvchi boshqa filialni tanlaganda.
  final ValueChanged<Branch>? onSelectBranch;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

/// Pastki menyudagi bitta bo'lim.
class _Tab {
  const _Tab(this.label, this.icon, {this.section});

  final String label;
  final IconData icon;

  /// Ish bo'limi. "Asosiy" uchun null.
  final WorkSection? section;
}

class _HomeShellState extends State<HomeShell> {
  final _orderService = OrderService();

  // Bir marta yaratilib saqlanadi - build() ichida chaqirilsa, pastki
  // menyudagi har bir bosqich almashtirish yangi Stream obyekti hosil
  // qilib, umumiy buyurtmalar oqimini "waiting" holatiga qaytarardi.
  late Stream<List<Order>> _ordersStream = _orderService.streamWorkdayOrders();
  String? _lastOrdersSignature;

  bool get _isAdmin => widget.access.isAdmin;

  static final _workTabs = [
    _Tab('Yangi', WorkSection.yangi.icon, section: WorkSection.yangi),
    _Tab('Yuvish', WorkSection.yuvish.icon, section: WorkSection.yuvish),
    _Tab('Qadoqlash', WorkSection.qadoqlash.icon,
        section: WorkSection.qadoqlash),
    _Tab('Yetgazma', WorkSection.yetgazma.icon, section: WorkSection.yetgazma),
  ];

  List<_Tab> get _tabs => [
        const _Tab('Asosiy', Icons.space_dashboard_rounded),
        for (final tab in _workTabs)
          if (_isAdmin || widget.access.has(tab.section!)) tab,
        // Nazorat faqat vakolati bor xodimda ko'rinadi. Boshqaruvchi uni
        // bosh sahifadan ochadi - pastki menyu 5 bo'limdan oshmaydi.
        if (!_isAdmin && widget.access.has(WorkSection.nazorat))
          _Tab('Nazorat', WorkSection.nazorat.icon,
              section: WorkSection.nazorat),
      ];

  /// Hamma "Asosiy" dan boshlaydi.
  int _index = 0;

  Timer? _photoCleanup;

  @override
  void initState() {
    super.initState();
    // 3 oydan eski xizmat rasmlarini ImageKit'dan o'chirish - telefon
    // ilovasida, kuniga ko'pi bilan bir marta (qarang: PhotoService).
    // Ilova ochilishini sekinlashtirmasligi uchun biroz kechiktiriladi.
    if (widget.access.can(StaffPermission.photos)) {
      _photoCleanup = Timer(const Duration(seconds: 20), () {
        PhotoService().cleanupIfDue();
      });
    }
  }

  @override
  void dispose() {
    _photoCleanup?.cancel();
    DesktopNav.instance.unbind(this);
    super.dispose();
  }

  void _retryOrdersStream() {
    setState(() {
      _orderService.retryAllOrders();
      _ordersStream = _orderService.streamWorkdayOrders();
      _lastOrdersSignature = null;
    });
  }

  /// Buyurtmalar ro'yxatidagi har qanday o'zgarishni aniqlash uchun qisqa
  /// "iz". Birinchi yuklanishda ovoz chalinmasligi uchun oldingi qiymat
  /// bilan solishtiriladi.
  ///
  /// Dastavchiga yangi buyurtma biriktirilganda ham ovoz chalinadi.
  String _signatureFor(List<Order> orders) {
    final me = widget.currentUserId;
    return orders
        .map((o) =>
            '${o.id}:${o.status.key}:${o.comments.length}:${o.items.map((i) => i.status.key).join(',')}'
            ':${o.pickupDriverId == me ? 'p' : ''}${o.deliveryDriverId == me ? 'd' : ''}')
        .join('|');
  }

  void _notifyIfChanged(List<Order> orders) {
    final signature = _signatureFor(orders);
    final previous = _lastOrdersSignature;
    _lastOrdersSignature = signature;
    // Hech bir ish bo'limiga vakolati yo'q xodimni bezovta qilmaymiz.
    final relevant = _isAdmin || widget.access.sections.isNotEmpty;
    if (relevant && previous != null && previous != signature) {
      SoundService.instance.playNotification();
    }
  }

  /// Omborxonaga o'tkazish so'rovi yuborilgan buyurtmalar - server
  /// javobi kelguncha bir buyurtma qayta-qayta yozilmasligi uchun.
  final _warehouseRequested = <int>{};

  /// Uzoq olib ketilmagan tayyor buyurtmalarni omborxonaga o'tkazadi.
  ///
  /// Alohida server kerak emas: ilova ochiq turgan har qanday telefon
  /// buni o'zi bajaradi. Bir nechta telefon bir vaqtda yozsa ham natija
  /// bir xil bo'ladi (qarang: `OrderService.moveToWarehouse`). O'tgan
  /// buyurtma kundalik oqimdan chiqadi, ya'ni keyingi safar qayta
  /// tanlanmaydi.
  void _sweepWarehouse(List<Order> orders) {
    final due = warehouseCandidates(orders, DateTime.now())
        .where((o) => _warehouseRequested.add(o.id))
        .toList();
    if (due.isEmpty) return;

    // build() ichida bazaga yozilmaydi - kadr chizib bo'lingach.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final order in due) {
        _orderService.moveToWarehouse(order).catchError((Object e) {
          // Keyingi yangilanishda yana urinib ko'riladi.
          _warehouseRequested.remove(order.id);
          debugPrint('Omborxonaga o\'tkazib bo\'lmadi (#${order.id}): $e');
        });
      }
    });
  }

  int _badgeFor(_Tab tab, List<Order> orders) {
    final section = tab.section;
    if (section == null || !widget.access.has(section)) return 0;
    switch (section) {
      case WorkSection.yangi:
        return 0;
      case WorkSection.yuvish:
        return washBadgeCount(orders);
      case WorkSection.qadoqlash:
        return packagingBadgeCount(orders);
      case WorkSection.yetgazma:
        return yetgazmaTabBadgeCount(transportVisible(
          orders,
          access: widget.access,
          userId: widget.currentUserId,
        ));
      case WorkSection.nazorat:
        return unassignedCount(orders);
    }
  }

  Widget _screenFor(_Tab tab, List<Order> orders) {
    final section = tab.section;
    if (section == null) {
      if (!_isAdmin) {
        return StaffHomeScreen(
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          access: widget.access,
        );
      }
      return DashboardScreen(
        orders: orders,
        branch: widget.branch,
        branches: widget.branches,
        onSelectBranch: widget.onSelectBranch,
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
      );
    }
    switch (section) {
      case WorkSection.yangi:
        return YangiScreen(
          orders: orders,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          access: widget.access,
        );
      case WorkSection.yuvish:
        return WashScreen(
          orders: orders,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          access: widget.access,
        );
      case WorkSection.qadoqlash:
        return PackagingScreen(
          orders: orders,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          access: widget.access,
        );
      case WorkSection.yetgazma:
        return YetgazmaScreen(
          orders: orders,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          access: widget.access,
        );
      case WorkSection.nazorat:
        return DispatchScreen(
          orders: orders,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          access: widget.access,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Order>>(
      stream: _ordersStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: StreamErrorView(
              error: snapshot.error!,
              onRetry: _retryOrdersStream,
            ),
          );
        }
        final orders = snapshot.data ?? const <Order>[];
        if (snapshot.hasData) {
          _notifyIfChanged(orders);
          _sweepWarehouse(orders);
        }
        final tabs = _tabs;
        final index = _index.clamp(0, tabs.length - 1);

        // Boshqaruvchining desktopdagi yon paneli shu bo'limlarni
        // ko'rsatadi (telefonda - pastki menyu). Oyna kengaytirilganda
        // darhol tayyor bo'lishi uchun ekran eniga qaramay bog'lanadi.
        if (_isAdmin) {
          DesktopNav.instance.bind(
            this,
            user: (id: widget.currentUserId, name: widget.currentUserName),
            branchName: widget.branch.displayName,
            tabs: [
              for (final tab in tabs)
                DesktopTab(
                  label: tab.label,
                  icon: tab.icon,
                  badge: _badgeFor(tab, orders),
                ),
            ],
            tabIndex: index,
            onSelectTab: (i) => setState(() => _index = i),
            badges: {nazoratDestination.id: unassignedCount(orders)},
          );
        }
        final desktop = AppLayout.isDesktop(context);

        return Scaffold(
          body: Column(
            children: [
              const OfflineBanner(),
              Expanded(
                child: IndexedStack(
                  index: index,
                  children: [for (final tab in tabs) _screenFor(tab, orders)],
                ),
              ),
            ],
          ),
          bottomNavigationBar: desktop
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: context.colorBorder)),
                  ),
                  child: NavigationBar(
                    // 5 tadan ko'p bo'lim bo'lsa nomlar sig'masdi.
                    labelBehavior: tabs.length > 5
                        ? NavigationDestinationLabelBehavior.onlyShowSelected
                        : null,
                    selectedIndex: index,
                    onDestinationSelected: (i) => setState(() => _index = i),
                    destinations: [
                      for (final tab in tabs)
                        NavigationDestination(
                          icon: _NavBadge(
                            count: _badgeFor(tab, orders),
                            icon: tab.icon,
                          ),
                          label: tab.label,
                        ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

class _NavBadge extends StatelessWidget {
  const _NavBadge({required this.count, required this.icon});

  final int count;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Badge(
      label: Text('$count'),
      isLabelVisible: count > 0,
      child: Icon(icon),
    );
  }
}
