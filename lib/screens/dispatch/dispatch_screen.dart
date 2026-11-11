import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/employee.dart';
import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../models/work_section.dart';
import '../../services/employee_service.dart';
import '../../services/order_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/driver_assignment.dart';
import '../../utils/driver_suggestion.dart';
import '../../widgets/employee_app_bar_title.dart';
import '../../widgets/order_card.dart';
import '../../widgets/section_menu_action.dart';
import '../../widgets/stream_error_view.dart';
import '../../widgets/ui_kit.dart';
import '../dashboard/dashboard_orders_screen.dart';
import 'driver_picker.dart';

/// Nazorat bo'limi - olib kelinadigan va yetkaziladigan buyurtmalarni
/// dastavchilarga biriktirish.
///
/// Har bir dastavchi Yetgazma bo'limida faqat o'ziga biriktirilgan
/// buyurtmalarni ko'radi. Bir nechta buyurtmani belgilab, bir yo'la
/// biriktirish mumkin.
class DispatchScreen extends StatefulWidget {
  const DispatchScreen({
    super.key,
    required this.orders,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    this.employeesStream,
  });

  /// Kundalik ish oqimi (faol buyurtmalar).
  final List<Order> orders;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  /// Xodimlar manbai. Berilmasa - joriy filialning Firebase ma'lumotlari.
  final Stream<List<Employee>>? employeesStream;

  @override
  State<DispatchScreen> createState() => _DispatchScreenState();
}

enum _Filter { all, unassigned, assigned }

class _DispatchScreenState extends State<DispatchScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this)
    ..addListener(() {
      if (!_tabs.indexIsChanging) setState(() {});
    });
  late final _service = OrderService();
  StreamSubscription<List<Employee>>? _employeesSub;
  List<Employee> _employees = const [];

  final _filters = {
    DriverStage.pickup: _Filter.all,
    DriverStage.delivery: _Filter.all,
  };
  final _selected = {
    DriverStage.pickup: <int>{},
    DriverStage.delivery: <int>{},
  };

  @override
  void initState() {
    super.initState();
    _employeesSub =
        (widget.employeesStream ?? EmployeeService().streamEmployees()).listen(
      (e) => setState(() => _employees = e),
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    _employeesSub?.cancel();
    super.dispose();
  }

  String get _byName =>
      widget.access.isAdmin ? 'Admin' : widget.currentUserName;

  DriverStage? get _currentStage => switch (_tabs.index) {
        0 => DriverStage.pickup,
        1 => DriverStage.delivery,
        _ => null,
      };

  Future<void> _assign(DriverStage stage, List<Order> orders) async {
    if (orders.isEmpty) return;
    final current = orders.length == 1 ? driverIdOf(orders.first, stage) : '';
    final drivers = driversOf(_employees);
    final choice = await showDriverPicker(
      context,
      drivers: drivers,
      orders: widget.orders,
      stage: stage,
      count: orders.length,
      currentDriverId: current,
      suggestion: suggestDriver(
        driverIds: [for (final d in drivers) d.id],
        stage: stage,
        activeOrders: widget.orders,
        targets: orders,
      ),
    );
    if (choice == null || !mounted) return;
    await _service.assignDriver(
      orders: orders,
      stage: stage,
      driverId: choice.id,
      driverName: choice.name,
      byEmployeeId: widget.currentUserId,
      byName: _byName,
    );
    if (!mounted) return;
    setState(() => _selected[stage]!.clear());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(choice.isNone
            ? 'Biriktirish bekor qilindi'
            : '${orders.length} ta buyurtma ${choice.name}ga biriktirildi'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pickup = ordersForStage(widget.orders, DriverStage.pickup);
    final delivery = ordersForStage(widget.orders, DriverStage.delivery);
    final stage = _currentStage;
    final stageOrders = stage == DriverStage.pickup ? pickup : delivery;
    // Ro'yxatdan chiqib ketgan buyurtmalar tanlovdan ham tushadi.
    //
    // Faqat buyurtma tablarida: "Dastavchilar" tabida tanlov yo'q, u yerda
    // o'zgarmas bo'sh to'plamni tozalashga urinish butun ekranni buzardi
    // (telefonda oq ekran bo'lib qotib qolardi).
    if (stage != null) {
      _selected[stage]!
          .removeWhere((id) => !stageOrders.any((o) => o.id == id));
    }
    final selection = stage == null ? const <int>{} : _selected[stage]!;

    return Scaffold(
      appBar: AppBar(
        title: EmployeeAppBarTitle(
          title: 'Nazorat',
          employeeName: widget.currentUserName,
          access: widget.access,
          icon: WorkSection.nazorat.icon,
          color: AppColors.accent,
        ),
        actions: [
          AdminPanelAction(
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
          ),
          if (!widget.access.isAdmin)
            SectionMenuAction(
              currentUserId: widget.currentUserId,
              currentUserName: widget.currentUserName,
              access: widget.access,
            ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
          indicatorPadding: const EdgeInsets.symmetric(vertical: 5),
          splashBorderRadius: BorderRadius.circular(12),
          tabs: [
            Tab(
                text:
                    'Olib kelish · ${_unassigned(pickup, DriverStage.pickup)}'),
            Tab(
                text:
                    'Yetkazish · ${_unassigned(delivery, DriverStage.delivery)}'),
            const Tab(text: 'Dastavchilar'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _stageList(DriverStage.pickup, pickup),
          _stageList(DriverStage.delivery, delivery),
          _driversTab(),
        ],
      ),
      bottomNavigationBar: stage == null || selection.isEmpty
          ? null
          : _SelectionBar(
              count: selection.length,
              onClear: () => setState(selection.clear),
              onAssign: () => _assign(
                stage,
                stageOrders.where((o) => selection.contains(o.id)).toList(),
              ),
            ),
    );
  }

  static int _unassigned(List<Order> orders, DriverStage stage) =>
      orders.where((o) => needsDriver(o, stage)).length;

  Widget _stageList(DriverStage stage, List<Order> all) {
    final filter = _filters[stage]!;
    final unassigned = all.where((o) => needsDriver(o, stage)).toList();
    final assigned = all.where((o) => driverIdOf(o, stage).isNotEmpty).toList();
    final visible = switch (filter) {
      _Filter.all => all,
      _Filter.unassigned => unassigned,
      _Filter.assigned => assigned,
    };
    final selection = _selected[stage]!;

    Widget chip(_Filter f, String label, int count) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text('$label · $count'),
            selected: filter == f,
            showCheckmark: false,
            onSelected: (_) => setState(() => _filters[stage] = f),
          ),
        );

    return Column(
      children: [
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
            children: [
              chip(_Filter.all, 'Hammasi', all.length),
              chip(_Filter.unassigned, 'Biriktirilmagan', unassigned.length),
              chip(_Filter.assigned, 'Biriktirilgan', assigned.length),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? EmptyState(
                  icon: stage == DriverStage.pickup
                      ? Icons.move_to_inbox_outlined
                      : Icons.local_shipping_outlined,
                  title: filter == _Filter.unassigned
                      ? 'Hammasi biriktirilgan'
                      : 'Buyurtma yo\'q',
                )
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                      16, 8, 16, 16 + MediaQuery.of(context).padding.bottom),
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final order = visible[i];
                    return OrderCard(
                      order: order,
                      currentUserId: widget.currentUserId,
                      currentUserName: widget.currentUserName,
                      access: widget.access,
                      section: WorkSection.nazorat,
                      footer: _AssignFooter(
                        order: order,
                        stage: stage,
                        selected: selection.contains(order.id),
                        onToggle: () => setState(() {
                          if (!selection.add(order.id)) {
                            selection.remove(order.id);
                          }
                        }),
                        onAssign: () => _assign(stage, [order]),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _driversTab() {
    final drivers = driversOf(_employees);
    if (drivers.isEmpty) {
      return const EmptyState(
        icon: Icons.local_shipping_outlined,
        title: 'Dastavchi yo\'q',
        message: 'Yetgazma vakolati bor xodim',
      );
    }
    final loads = {
      for (final d in drivers) d.id: driverLoad(widget.orders, d.id)
    };
    final sorted = [...drivers]..sort((a, b) {
        final la = loads[a.id]!;
        final lb = loads[b.id]!;
        final byLoad =
            (lb.pickup + lb.delivery).compareTo(la.pickup + la.delivery);
        return byLoad != 0 ? byLoad : a.fullName.compareTo(b.fullName);
      });
    return ListView(
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, 16 + MediaQuery.of(context).padding.bottom),
      children: [
        NavGroup(children: [
          for (final d in sorted)
            NavRow(
              icon: Icons.person_rounded,
              color: AppColors.statusDelivered,
              title: d.fullName,
              subtitle: 'Olib kelish ${loads[d.id]!.pickup} · '
                  'Yetkazish ${loads[d.id]!.delivery}',
              onTap: () => _openDriver(d),
            ),
        ]),
      ],
    );
  }

  void _openDriver(Employee driver) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DashboardOrdersScreen(
        title: driver.fullName,
        icon: Icons.local_shipping_rounded,
        color: AppColors.statusDelivered,
        source: _service.streamWorkdayOrders,
        select: (orders) => orders
            .where((o) =>
                (o.pickupDriverId == driver.id &&
                    ordersForStage([o], DriverStage.pickup).isNotEmpty) ||
                (o.deliveryDriverId == driver.id && isDeliveryStage(o)))
            .toList(),
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
        access: widget.access,
        section: WorkSection.nazorat,
        emptyText: 'Biriktirilgan buyurtma yo\'q',
        footerOf: (o) {
          final stage = o.pickupDriverId == driver.id &&
                  ordersForStage([o], DriverStage.pickup).isNotEmpty
              ? DriverStage.pickup
              : DriverStage.delivery;
          return _AssignFooter(
            order: o,
            stage: stage,
            onAssign: () => _assign(stage, [o]),
          );
        },
      ),
    ));
  }
}

/// Buyurtma kartasining pastki qismi: tanlash, kimga biriktirilgani va
/// biriktirish tugmasi.
class _AssignFooter extends StatelessWidget {
  const _AssignFooter({
    required this.order,
    required this.stage,
    required this.onAssign,
    this.selected,
    this.onToggle,
  });

  final Order order;
  final DriverStage stage;
  final VoidCallback onAssign;
  final bool? selected;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final assigned = driverIdOf(order, stage).isNotEmpty;
    return Row(
      children: [
        if (selected != null)
          SizedBox(
            width: 32,
            height: 32,
            child: Checkbox(
              value: selected,
              onChanged: (_) => onToggle?.call(),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
            ),
          ),
        if (selected != null) const SizedBox(width: 6),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: DriverPill(order: order, stage: stage),
          ),
        ),
        const SizedBox(width: 6),
        // Tor ekranda tugma qatordan chiqib ketmasin: ko'pi bilan yarim
        // kenglikni oladi, yozuvi kerak bo'lsa kichrayadi.
        Flexible(
          child: FilledButton.tonal(
            onPressed: onAssign,
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            child: OneLineLabel(assigned ? 'O\'zgartirish' : 'Biriktirish'),
          ),
        ),
      ],
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.count,
    required this.onClear,
    required this.onAssign,
  });

  final int count;
  final VoidCallback onClear;
  final VoidCallback onAssign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: context.colorSurface,
        border: Border(top: BorderSide(color: context.colorBorder)),
      ),
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Bekor qilish',
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded),
          ),
          Text('$count ta tanlandi', style: theme.textTheme.titleSmall),
          const Spacer(),
          FilledButton.icon(
            onPressed: onAssign,
            icon: const Icon(Icons.assignment_ind_rounded, size: 18),
            label: const Text('Biriktirish'),
          ),
        ],
      ),
    );
  }
}

/// Nazorat bo'limi alohida sahifa sifatida (bosh sahifadan ochilganda) -
/// kundalik oqimni o'zi kuzatadi.
class DispatchPage extends StatefulWidget {
  const DispatchPage({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  State<DispatchPage> createState() => _DispatchPageState();
}

class _DispatchPageState extends State<DispatchPage> {
  final _service = OrderService();
  late Stream<List<Order>> _stream = _service.streamWorkdayOrders();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Order>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(),
            body: StreamErrorView(
              error: snapshot.error!,
              onRetry: () =>
                  setState(() => _stream = _service.streamWorkdayOrders()),
            ),
          );
        }
        return DispatchScreen(
          orders: snapshot.data ?? const [],
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          access: widget.access,
        );
      },
    );
  }
}
