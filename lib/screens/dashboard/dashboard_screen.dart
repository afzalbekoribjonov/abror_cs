import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../layout/app_layout.dart';
import '../../layout/desktop_nav.dart';
import '../../models/branch.dart';
import '../../models/cash.dart';
import '../../models/employee.dart';
import '../../models/expense.dart';
import '../../models/finance.dart';
import '../../models/item_status.dart';
import '../../models/order.dart';
import '../../models/order_item.dart';
import '../../models/staff_access.dart';
import '../../services/branch_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/dashboard_stats.dart';
import '../../utils/date_utils.dart';
import '../../utils/delivery_stats.dart';
import '../../utils/driver_assignment.dart';
import '../../utils/money.dart';
import '../../utils/number_format.dart';
import '../../utils/sales_stats.dart';
import '../../utils/staff_stats.dart' show formatUnitVolume;
import '../../utils/wash_stats.dart';
import '../../widgets/branch_switcher.dart';
import '../../widgets/cash_widgets.dart';
import '../../widgets/metric_list.dart';
import '../../widgets/order_search_action.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/section_menu_action.dart';
import '../admin/debtors_screen.dart';
import '../admin/expenses_screen.dart';
import '../admin/warehouse_screen.dart';
import '../cash/cash_actions.dart';
import '../cash/cash_screen.dart';
import '../cash/finance_actions.dart';
import '../dispatch/dispatch_screen.dart';
import '../new_order/new_order_screen.dart';
import '../work/work_log_list_screen.dart';
import 'dashboard_orders_screen.dart';
import 'dashboard_sources.dart';
import 'dashboard_widgets.dart';
import 'sales_detail_screen.dart';

/// Boshqaruvchining bosh sahifasi - tanlangan filialning to'liq holati
/// bitta sahifada.
///
/// Ma'lumot: ish jarayoni allaqachon ochiq turgan kundalik oqimdan,
/// bugungi va haftalik raqamlar esa oxirgi 7 kunning tor kesmasidan -
/// butun baza hech qachon yuklanmaydi. Har bir ko'rsatkich bosilsa
/// tegishli ro'yxat ochiladi.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.orders,
    required this.branch,
    required this.branches,
    required this.onSelectBranch,
    required this.currentUserId,
    required this.currentUserName,
    this.sources,
  });

  /// Kundalik ish oqimi: barcha faol buyurtmalar + bugun topshirilganlari.
  final List<Order> orders;
  final Branch branch;
  final List<Branch> branches;
  final ValueChanged<Branch>? onSelectBranch;
  final String currentUserId;
  final String currentUserName;

  /// Ma'lumot manbai. Berilmasa - joriy filialning Firebase ma'lumotlari.
  final DashboardSources? sources;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const _access = StaffAccess.admin();

  /// Haftalik grafik necha kunlik.
  static const _trendDays = 7;

  late final DashboardSources _src =
      widget.sources ?? FirebaseDashboardSources();
  final _subs = <StreamSubscription<Object?>>[];
  final _branchSubs = <StreamSubscription<Object?>>[];
  Timer? _midnight;

  /// Kalendardan tanlangan davr. Bosh sahifadagi davr ko'rsatkichlari
  /// (savdo, ishxona faoliyati, jamoa, tushum) shu davr bo'yicha.
  PeriodSelection _selection = PeriodSelection.today();

  DateTime get _day => _selection.start;
  DateTime get _end => _selection.end;

  /// Ro'yxat sarlavhalari uchun: "Bugun", "Kecha", "3-dekabr, ..." yoki oy.
  String get _periodLabel => _selection.title;

  List<Order>? _weekOrders;
  List<Expense> _expenses = const [];
  List<Employee> _employees = const [];
  Map<String, CashBalance> _balances = const {};
  List<Handover> _pending = const [];
  List<Order>? _warehouse;
  List<Order>? _debts;
  KassaBalance? _kassa;
  List<AdvanceRequest> _advances = const [];
  List<Expense> _pendingExpenses = const [];
  final _periodSubs = <StreamSubscription<Object?>>[];
  final _branchOrders = <String, List<Order>>{};

  /// Haftalik grafikda tushum ko'rsatilsinmi (aks holda yuvilgan hajm).
  bool _chartIncome = false;

  late final _cash = CashActions(
    adminId: widget.currentUserId,
    adminName: widget.currentUserName,
  );

  late final _finance = FinanceActions(
    adminId: widget.currentUserId,
    adminName: widget.currentUserName,
  );

  /// Haftalik grafikning oxirgi kuni: tanlangan davr oxiri (kelajakda
  /// bo'lsa - bugun).
  DateTime get _trendEnd {
    final today = startOfDay(DateTime.now());
    final last = startOfDay(_end);
    return last.isAfter(today) ? today : last;
  }

  /// Yuklanadigan oraliq boshi: tanlangan davr va haftalik grafik birga.
  DateTime get _loadStart {
    final weekStart =
        _trendEnd.subtract(const Duration(days: _trendDays - 1));
    return weekStart.isBefore(_day) ? weekStart : _day;
  }

  @override
  void initState() {
    super.initState();
    _listenAll();
    _listenBranches();
    _scheduleMidnight();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen old) {
    super.didUpdateWidget(old);
    final before = old.branches.map((b) => b.id).toSet();
    final after = widget.branches.map((b) => b.id).toSet();
    if (before.length != after.length || !before.containsAll(after)) {
      _listenBranches();
    }
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _cancel(_subs);
    _cancel(_periodSubs);
    _cancel(_branchSubs);
    super.dispose();
  }

  void _cancel(List<StreamSubscription<Object?>> subs) {
    for (final sub in subs) {
      sub.cancel();
    }
    subs.clear();
  }

  StreamSubscription<T> _listen<T>(Stream<T> stream, void Function(T v) on) =>
      stream.listen(
        (value) {
          if (mounted) setState(() => on(value));
        },
        onError: (Object e) => debugPrint('Bosh sahifa oqimi: $e'),
      );

  void _listenAll() {
    _listenPeriod();
    _subs
      ..add(_listen<List<Employee>>(_src.employees(), (v) => _employees = v))
      ..add(_listen<Map<String, CashBalance>>(
          _src.balances(), (v) => _balances = v))
      ..add(_listen<List<Handover>>(_src.pending(), (v) => _pending = v))
      ..add(_listen<List<Order>>(_src.warehouse(), (v) => _warehouse = v))
      ..add(_listen<List<Order>>(_src.debts(), (v) => _debts = v))
      ..add(_listen<KassaBalance>(_src.kassa(), (v) => _kassa = v))
      ..add(_listen<List<AdvanceRequest>>(
          _src.advanceRequests(), (v) => _advances = v))
      ..add(_listen<List<Expense>>(
          _src.pendingExpenses(), (v) => _pendingExpenses = v));
  }

  /// Tanlangan davrga bog'liq oqimlar - davr o'zgarganda qayta ochiladi
  /// (eskisi yopiladi, ya'ni ortiqcha trafik qolmaydi).
  void _listenPeriod() {
    _cancel(_periodSubs);
    _periodSubs
      ..add(_listen<List<Order>>(
          _src.dayOrders(_loadStart, _end), (v) => _weekOrders = v))
      ..add(_listen<List<Expense>>(
          _src.expenses(_day, _end), (v) => _expenses = v));
  }

  void _setSelection(PeriodSelection selection) {
    if (selection == _selection) return;
    setState(() {
      _selection = selection;
      _weekOrders = null;
      _expenses = const [];
    });
    _listenPeriod();
    _listenBranches();
  }

  /// Boshqa filiallarning bugungi holati - solishtirish kartasi uchun.
  void _listenBranches() {
    _cancel(_branchSubs);
    _branchOrders.clear();
    for (final branch in widget.branches) {
      if (branch.id == widget.branch.id) continue;
      _branchSubs.add(_listen<List<Order>>(
        _src.branchOrders(branch.id, _day, _end),
        (v) => _branchOrders[branch.id] = v,
      ));
    }
  }

  /// Yarim tunda ko'rsatkichlar yangi kunga o'tadi.
  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final next = startOfDay(now).add(const Duration(days: 1));
    _midnight = Timer(next.difference(now) + const Duration(seconds: 2), () {
      if (!mounted) return;
      // "Bugun" tanlangan bo'lsa - yangi kunga o'tiladi; boshqa davr
      // tanlangan bo'lsa o'zgarmaydi.
      if (_selection.isDay && isSameDay(_selection.day!, now)) {
        _setSelection(PeriodSelection.today());
      } else {
        setState(() {});
      }
      _scheduleMidnight();
    });
  }

  // ------------------------------------------------------------ navigatsiya

  void _push(WidgetBuilder builder) =>
      Navigator.of(context).push(MaterialPageRoute(builder: builder));

  void _openActive({
    required String title,
    required IconData icon,
    required Color color,
    required List<Order> Function(DashboardPipeline p) select,
    List<OrderItem> Function(Order o)? itemsOf,
  }) {
    _push((_) => DashboardOrdersScreen(
          title: title,
          icon: icon,
          color: color,
          source: _src.workday,
          select: (orders) => select(pipelineOf(orders, DateTime.now())),
          itemsOf: itemsOf,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
        ));
  }

  void _openDay({
    required String title,
    required IconData icon,
    required Color color,
    required List<Order> Function(List<Order> orders) select,
  }) {
    final start = _day;
    final end = _end;
    _push((_) => DashboardOrdersScreen(
          title: title,
          icon: icon,
          color: color,
          source: () => _src.dayOrders(start, end),
          select: select,
          itemsOf: (o) => o.items,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
        ));
  }

  void _openWorkLog(String title, List<WorkLogEntry> entries, WorkStage stage) {
    _push((_) => WorkLogListScreen(
          title: title,
          entries: entries,
          stage: stage,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          access: _access,
        ));
  }

  void _openSales() => _push((_) => SalesDetailScreen(
        selection: _selection,
        source: _src.dayOrders,
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
      ));

  void _openCash() => _push((_) => CashScreen(
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
      ));

  void _openDispatch() => _push((_) => DispatchPage(
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
        access: _access,
      ));

  static List<OrderItem> Function(Order) _itemsWhere(
          bool Function(OrderItem i) test) =>
      (o) => o.items.where((i) => !i.isDelivered && test(i)).toList();

  Future<void> _resumeBranch() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await BranchService().setPaused(widget.branch.id, false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Filial faoliyati tiklandi')),
      );
    } on BranchServiceException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  // ----------------------------------------------------------------- chizish

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final pipeline = pipelineOf(widget.orders, now);
    final week = _weekOrders;
    final day = week == null
        ? null
        : dashboardDayOf(
            orders: week,
            expenses: _expenses,
            employees: _employees,
            day: _day,
            until: _end,
          );
    final trend =
        week == null ? null : trendOf(week, _trendEnd, days: _trendDays);
    final sales = week == null ? null : salesSummaryOf(week, _day, _end);
    final activity =
        week == null ? null : workshopActivityOf(week, _day, _end);
    final unassigned = unassignedCount(widget.orders);
    final desktop = AppLayout.isDesktop(context);
    // Desktop yon panelidagi "Kassa" va "Chiqimlar" yonida so'rovlar soni.
    final cashRequests = _pending.length + _advances.length;
    DesktopNav.instance.setBadge('cash', cashRequests);
    DesktopNav.instance.setBadge('expenses', _pendingExpenses.length);
    DesktopNav.instance.setBadge('payroll', _advances.length);

    if (desktop) return _desktopBody(pipeline, day, trend, sales, activity);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _hero(pipeline, day)),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                  16, 16, 16, 28 + MediaQuery.of(context).padding.bottom),
              sliver: SliverList.list(
                children: [
                  ..._alerts(pipeline),
                  // Biznes uchun eng muhimi birinchi: savdo, keyin sex.
                  _salesCard(sales),
                  const SizedBox(height: 16),
                  _workshopCard(pipeline, activity, day),
                  const SizedBox(height: 20),
                  // Har bir bo'limga bosh sahifadan bitta yo'l: kunlik
                  // hisobot, daromad va qarzdorlar "Boshqaruv" panelida.
                  _QuickActions(actions: [
                    _QuickAction(
                      icon: Icons.add_rounded,
                      label: 'Buyurtma',
                      color: AppColors.primary,
                      onTap: () => _push((_) => NewOrderScreen(
                            currentUserId: widget.currentUserId,
                            currentUserName: widget.currentUserName,
                            access: _access,
                          )),
                    ),
                    _QuickAction(
                      icon: Icons.assignment_ind_rounded,
                      label: 'Nazorat',
                      color: AppColors.accent,
                      badge: unassigned,
                      onTap: _openDispatch,
                    ),
                    _QuickAction(
                      icon: Icons.point_of_sale_rounded,
                      label: 'Kassa',
                      color: AppColors.success,
                      badge: cashRequests,
                      onTap: _openCash,
                    ),
                    _QuickAction(
                      icon: Icons.receipt_long_rounded,
                      label: 'Chiqim',
                      color: AppColors.danger,
                      badge: _pendingExpenses.length,
                      onTap: () => _push((_) => ExpensesScreen(
                            currentUserId: widget.currentUserId,
                            currentUserName: widget.currentUserName,
                          )),
                    ),
                  ]),
                  const SizedBox(height: 24),
                  _cashCard(day),
                  const SizedBox(height: 24),
                  _pipelineCard(pipeline),
                  const SizedBox(height: 24),
                  _trendCard(trend),
                  const SizedBox(height: 24),
                  _teamCard(day),
                  if (widget.branches.length > 1) ...[
                    const SizedBox(height: 24),
                    _branchesCard(pipeline, day),
                  ],
                  const SizedBox(height: 24),
                  _servicesCard(day),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Desktop ko'rinishi: xuddi shu kartalar, lekin keng ekranni
  /// to'ldirish uchun ikki ustunda.
  ///
  /// Tezkor tugmalar (Buyurtma, Nazorat, Kassa, Chiqim) bu yerda yo'q -
  /// ularning hammasi doimiy yon panelda turadi.
  Widget _desktopBody(
    DashboardPipeline pipeline,
    DashboardDay? day,
    List<DayPoint>? trend,
    SalesSummary? sales,
    WorkshopActivity? activity,
  ) {
    const gap = SizedBox(height: 24);
    final alerts = _alerts(pipeline);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _hero(pipeline, day)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: Breakpoints.wideMaxWidth),
                  child: LayoutBuilder(builder: (context, constraints) {
                    final left = [
                      _pipelineCard(pipeline),
                      gap,
                      _trendCard(trend),
                      gap,
                      _servicesCard(day),
                    ];
                    final right = [
                      _cashCard(day),
                      gap,
                      _teamCard(day),
                      if (widget.branches.length > 1) ...[
                        gap,
                        _branchesCard(pipeline, day),
                      ],
                    ];
                    // Yon panel bilan birga tor oynada ikki ustun sig'maydi.
                    final twoColumns = constraints.maxWidth >= 860;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...alerts,
                        // Eng muhimi tepada: savdo va sex ishi yonma-yon.
                        if (twoColumns)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 5, child: _salesCard(sales)),
                              const SizedBox(width: 24),
                              Expanded(
                                flex: 4,
                                child: _workshopCard(pipeline, activity, day),
                              ),
                            ],
                          )
                        else ...[
                          _salesCard(sales),
                          gap,
                          _workshopCard(pipeline, activity, day),
                        ],
                        gap,
                        if (twoColumns)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: left,
                                ),
                              ),
                              const SizedBox(width: 24),
                              Expanded(
                                flex: 4,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: right,
                                ),
                              ),
                            ],
                          )
                        else ...[
                          ...left,
                          gap,
                          ...right,
                        ],
                      ],
                    );
                  }),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- sarlavha

  Widget _hero(DashboardPipeline pipeline, DashboardDay? day) {
    final top = MediaQuery.of(context).padding.top;
    final income = day?.report.income;
    final desktop = AppLayout.isDesktop(context);
    final kassa = _kassa;

    final picker = PeriodPickerBar(
      selection: _selection,
      onChanged: _setSelection,
      onDark: true,
    );
    final stats = [
      _GlassStat(
        value: '${pipeline.active.length}',
        label: 'Faol buyurtma',
      ),
      _GlassStat(
        value: income == null ? '…' : _compact(income.total),
        label: _selection.isToday ? 'Bugungi tushum' : 'Tushum',
      ),
      _GlassStat(
        value: kassa == null ? '…' : _compact(kassa.total),
        label: 'Kassada',
        onTap: _openCash,
      ),
    ];

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: AppColors.heroGradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            // Fonning bezagi - yumshoq doiralar.
            Positioned(
              right: -60,
              top: -40,
              child: _Glow(size: 220, opacity: 0.10),
            ),
            Positioned(
              left: -80,
              bottom: -90,
              child: _Glow(size: 240, opacity: 0.07),
            ),
            _heroContent(
                desktop: desktop,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(desktop ? 18 : 12,
                      top + (desktop ? 12 : 6), desktop ? 18 : 12, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconButtonTheme(
                        data: IconButtonThemeData(
                          style: IconButton.styleFrom(
                              foregroundColor: Colors.white),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: BranchSwitcher(
                                  branch: widget.branch,
                                  branches: widget.branches,
                                  onSelect: widget.onSelectBranch,
                                  onDark: true,
                                ),
                              ),
                            ),
                            OrderSearchAction(
                              orders: widget.orders,
                              currentUserId: widget.currentUserId,
                              currentUserName: widget.currentUserName,
                              access: _access,
                            ),
                            AdminPanelAction(
                              currentUserId: widget.currentUserId,
                              currentUserName: widget.currentUserName,
                              access: _access,
                            ),
                            SectionMenuAction(
                              currentUserId: widget.currentUserId,
                              currentUserName: widget.currentUserName,
                              access: _access,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: desktop
                            ? Row(
                                children: [
                                  SizedBox(width: 380, child: picker),
                                  const SizedBox(width: 16),
                                  for (var i = 0; i < stats.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 10),
                                    Expanded(child: stats[i]),
                                  ],
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  picker,
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      for (var i = 0;
                                          i < stats.length;
                                          i++) ...[
                                        if (i > 0) const SizedBox(width: 8),
                                        Expanded(child: stats[i]),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }

  /// Ixcham summa (manfiy bo'lsa minus bilan): "1.3 mln", "-250 ming".
  static String _compact(double value) =>
      value < 0 ? '-${compactSom(-value)}' : compactSom(value);

  /// Desktopda sarlavha foni butun enni egallaydi, ichidagi ma'lumot esa
  /// pastdagi kartalar bilan bir chiziqda turadi.
  Widget _heroContent({required bool desktop, required Widget child}) {
    if (!desktop) return child;
    return Center(
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: Breakpoints.wideMaxWidth + 24),
        child: child,
      ),
    );
  }

  // ---------------------------------------------------------- ogohlantirish

  /// Faqat boshqa joyda ko'rinmaydigan ogohlantirishlar. Biriktirilmagan
  /// buyurtmalar va kassaga topshirish so'rovlari "Nazorat" va "Kassa"
  /// tugmalaridagi raqamda turadi - bu yerda takrorlanmaydi.
  List<Widget> _alerts(DashboardPipeline p) {
    final alerts = <Widget>[
      if (widget.branch.paused)
        _AlertCard(
          color: AppColors.warning,
          icon: Icons.pause_circle_rounded,
          title: 'Filial faoliyati to\'xtatilgan',
          subtitle: 'Xodimlar tizimga kira olmaydi',
          action: TextButton(
            onPressed: _resumeBranch,
            child: const Text('Tiklash'),
          ),
        ),
      if (p.overdue.isNotEmpty)
        _AlertCard(
          color: AppColors.danger,
          icon: Icons.event_busy_rounded,
          title: '${p.overdue.length} ta buyurtma muddati o\'tgan',
          onTap: () => _openActive(
            title: 'Muddati o\'tgan',
            icon: Icons.event_busy_rounded,
            color: AppColors.danger,
            select: (p) => p.overdue,
          ),
        ),
      if (p.rework.isNotEmpty)
        _AlertCard(
          color: AppColors.danger,
          icon: Icons.replay_rounded,
          title: '${p.reworkVolume.itemCount} ta xizmat qayta yuvishda',
          onTap: () => _openActive(
            title: 'Qayta yuvishda',
            icon: Icons.replay_rounded,
            color: AppColors.danger,
            select: (p) => p.rework,
            itemsOf: _itemsWhere((i) => i.status == ItemStatus.qaytaYuvildi),
          ),
        ),
    ];
    if (alerts.isEmpty) return const [];
    return [
      for (final a in alerts) ...[a, const SizedBox(height: 10)],
      const SizedBox(height: 8),
    ];
  }

  // ------------------------------------------------------------ ish oqimi

  Widget _pipelineCard(DashboardPipeline p) {
    final stages = [
      _Stage(
        label: 'Olib kelish',
        icon: Icons.move_to_inbox_rounded,
        color: AppColors.statusPickup,
        count: p.pickup.length,
        caption: 'mijozdan olinadi',
        onTap: () => _openActive(
          title: 'Olib kelish',
          icon: Icons.move_to_inbox_rounded,
          color: AppColors.statusPickup,
          select: (p) => p.pickup,
        ),
      ),
      _Stage(
        label: 'Yuvishda',
        icon: Icons.local_laundry_service_rounded,
        color: AppColors.statusWashing,
        count: p.washing.length,
        caption: _volumeCaption(p.washingVolume),
        onTap: () => _openActive(
          title: 'Yuvishda',
          icon: Icons.local_laundry_service_rounded,
          color: AppColors.statusWashing,
          select: (p) => p.washing,
          itemsOf: _itemsWhere((i) =>
              i.status == ItemStatus.yuvilmoqda ||
              i.status == ItemStatus.qaytaYuvildi),
        ),
      ),
      _Stage(
        label: 'Qadoqlashda',
        icon: Icons.inventory_2_rounded,
        color: AppColors.statusReadyDelivery,
        count: p.packaging.length,
        caption: _volumeCaption(p.packagingVolume),
        onTap: () => _openActive(
          title: 'Qadoqlashda',
          icon: Icons.inventory_2_rounded,
          color: AppColors.statusReadyDelivery,
          select: (p) => p.packaging,
          itemsOf: _itemsWhere((i) => i.status == ItemStatus.qadoqlashda),
        ),
      ),
      _Stage(
        label: 'Topshirishga tayyor',
        icon: Icons.local_shipping_rounded,
        color: AppColors.statusDelivered,
        count: p.ready.length,
        caption: _volumeCaption(p.readyVolume),
        onTap: () => _openActive(
          title: 'Topshirishga tayyor',
          icon: Icons.local_shipping_rounded,
          color: AppColors.statusDelivered,
          select: (p) => p.ready,
          itemsOf: _itemsWhere((i) => i.status == ItemStatus.tayyor),
        ),
      ),
      _Stage(
        label: 'Omborxonada',
        icon: Icons.warehouse_rounded,
        color: AppColors.statusWarehouse,
        count: _warehouse?.length ?? 0,
        caption: 'uzoq olib ketilmagan',
        onTap: () => _push((_) => WarehouseScreen(
              currentUserId: widget.currentUserId,
              currentUserName: widget.currentUserName,
              access: _access,
            )),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          title: 'Ish oqimi',
          live: true,
          actionLabel: 'Barchasi',
          onAction: () => _openActive(
            title: 'Faol buyurtmalar',
            icon: Icons.receipt_long_rounded,
            color: AppColors.primary,
            select: (p) => p.active,
          ),
        ),
        AppCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _StageBar(stages: stages),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < stages.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, indent: 46, color: context.colorBorder),
                _StageRow(stage: stages[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static String _volumeCaption(ItemVolume v) {
    if (v.isEmpty) return 'xizmat yo\'q';
    final label = v.label;
    return label.isEmpty
        ? '${v.itemCount} xizmat'
        : '${v.itemCount} xizmat · $label';
  }

  // ------------------------------------------------------- haftalik grafik

  Widget _trendCard(List<DayPoint>? trend) {
    final theme = Theme.of(context);
    // Tungi rejimda logotip ko'ki to'q fonda yomon o'qiladi - ochiqrog'i.
    final color = _chartIncome
        ? AppColors.success
        : context.isDarkMode
            ? AppColors.primaryLight
            : AppColors.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          title: 'Haftalik dinamika',
          trailing: _ChartToggle(
            income: _chartIncome,
            onChanged: (v) => setState(() => _chartIncome = v),
          ),
        ),
        AppCard(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
          child: trend == null
              ? const _Loading()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Builder(builder: (context) {
                      final total = _chartIncome
                          ? trend.fold<double>(0, (s, d) => s + d.income)
                          : trend.fold<double>(
                              0, (s, d) => s + d.washed.squareMeters);
                      final avg = total / trend.length;
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('7 kunda',
                                    style: theme.textTheme.bodySmall),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    _chartIncome
                                        ? fmtSom(total)
                                        : '${compactQuantity(total)} m²',
                                    style: theme.textTheme.titleLarge,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              _chartIncome
                                  ? 'o\'rtacha ${compactSom(avg)}/kun'
                                  : 'o\'rtacha ${compactQuantity(avg)} m²/kun',
                              textAlign: TextAlign.end,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      );
                    }),
                    const SizedBox(height: 14),
                    WeekBarChart(
                      color: color,
                      bars: [
                        for (final d in trend)
                          ChartBar(
                            label: weekdayShort(d.day),
                            value:
                                _chartIncome ? d.income : d.washed.squareMeters,
                            valueLabel: _chartIncome
                                ? compactSom(d.income)
                                : compactQuantity(d.washed.squareMeters),
                            highlighted: isSameDay(d.day, _trendEnd),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------ savdo

  Widget _salesCard(SalesSummary? s) {
    final title = _selection.isToday ? 'Bugungi savdo' : 'Savdo';
    final subtitle = _selection.isToday
        ? 'Sexga kelgan xizmatlar bo\'yicha'
        : '${_selection.fullLabel} · sexga kelganlar';
    if (s == null) {
      return MetricListCard(
        title: title,
        subtitle: subtitle,
        icon: Icons.trending_up_rounded,
        color: AppColors.success,
        rows: const [_Loading()],
      );
    }
    const maxRows = 6;
    final rows = s.rows;
    return MetricListCard(
      title: title,
      subtitle: subtitle,
      icon: Icons.trending_up_rounded,
      color: AppColors.success,
      onTap: _openSales,
      rows: [
        MetricRow(
          icon: Icons.note_add_rounded,
          color: AppColors.primary,
          label: 'Yangi zakaz',
          value: '${s.newOrders.length} ta',
          caption: s.arrived.isEmpty
              ? null
              : 'sexga keldi: ${s.arrived.length} ta buyurtma',
        ),
        if (rows.isEmpty)
          const MetricRow(
            color: AppColors.statusWarehouse,
            label: 'Sexga hali xizmat kelmagan',
            value: '—',
            dense: true,
          )
        else
          for (final r in rows.take(maxRows))
            MetricRow(
              color: AppColors.statusWashing,
              label: r.name,
              value: '${r.value} keldi',
              valueCaption: r.revenue > 0
                  ? fmtSom(r.revenue)
                  : 'narxi o\'lchangach',
              dense: true,
            ),
        if (rows.length > maxRows)
          MetricRow(
            color: AppColors.statusWarehouse,
            label: 'Yana ${rows.length - maxRows} ta xizmat turi',
            value: 'Batafsil',
            dense: true,
            onTap: _openSales,
          ),
      ],
      total: MetricTotalRow(
        label: 'Jami savdo',
        value: fmtSom(s.total),
        color: AppColors.success,
        caption: s.prepaidTotal > 0
            ? 'Oldindan olingan: ${fmtSom(s.prepaidTotal)}'
            : null,
      ),
    );
  }

  // ------------------------------------------------------ ishxona faoliyati

  Widget _workshopCard(
    DashboardPipeline p,
    WorkshopActivity? a,
    DashboardDay? day,
  ) {
    final queue = p.washingVolume;
    final rows = <Widget>[
      MetricRow(
        icon: Icons.hourglass_top_rounded,
        color: AppColors.warning,
        label: 'Navbatda',
        caption: _volCaption(queue, live: true),
        value: _vol(queue),
        onTap: queue.isEmpty
            ? null
            : () => _openActive(
                  title: 'Yuvish navbatida',
                  icon: Icons.hourglass_top_rounded,
                  color: AppColors.warning,
                  select: (p) => p.washing,
                  itemsOf: _itemsWhere((i) =>
                      i.status == ItemStatus.yuvilmoqda ||
                      i.status == ItemStatus.qaytaYuvildi),
                ),
      ),
    ];
    if (a == null) {
      rows.add(const _Loading());
    } else {
      final orders = _weekOrders ?? const <Order>[];
      final pickups = orders.where((o) {
        final h = pickupEntryOf(o);
        return h != null && isWithinRange(h.at, _day, _end);
      }).toList();
      final rework = day?.reworkLog ?? const <WorkLogEntry>[];
      final returned = day?.report.returnedOrders ?? const <Order>[];
      rows.addAll([
        MetricRow(
          icon: Icons.local_laundry_service_rounded,
          color: AppColors.statusWashing,
          label: 'Yuvildi',
          caption: _volCaption(a.washed),
          value: _vol(a.washed),
          onTap: a.washLog.isEmpty
              ? null
              : () => _openWorkLog(
                  '$_periodLabel yuvilgan', a.washLog, WorkStage.yuvildi),
        ),
        MetricRow(
          icon: Icons.inventory_2_rounded,
          color: AppColors.statusReadyDelivery,
          label: 'Qadoqlandi',
          caption: _volCaption(a.packed),
          value: _vol(a.packed),
          onTap: a.packLog.isEmpty
              ? null
              : () => _openWorkLog('$_periodLabel qadoqlangan', a.packLog,
                  WorkStage.qadoqlandi),
        ),
        MetricRow(
          icon: Icons.task_alt_rounded,
          color: AppColors.statusDelivered,
          label: 'Yetgazildi',
          value: '${a.delivered.length} ta zakaz',
          valueCaption: fmtSom(a.deliveredTotal),
          onTap: a.delivered.isEmpty
              ? null
              : () => _openDay(
                    title: '$_periodLabel topshirilgan',
                    icon: Icons.task_alt_rounded,
                    color: AppColors.statusDelivered,
                    select: (orders) => deliveredBetween(orders, _day, _end),
                  ),
        ),
        MetricRow(
          icon: Icons.move_to_inbox_rounded,
          color: AppColors.statusPickup,
          label: 'Olib kelindi',
          value: '${pickups.length} ta zakaz',
          dense: true,
          onTap: pickups.isEmpty
              ? null
              : () => _openDay(
                    title: '$_periodLabel olib kelingan',
                    icon: Icons.move_to_inbox_rounded,
                    color: AppColors.statusPickup,
                    select: (orders) => orders.where((o) {
                      final h = pickupEntryOf(o);
                      return h != null && isWithinRange(h.at, _day, _end);
                    }).toList(),
                  ),
        ),
        if (rework.isNotEmpty)
          MetricRow(
            icon: Icons.replay_rounded,
            color: AppColors.danger,
            label: 'Qayta yuvishga qaytdi',
            value: '${rework.length} ta',
            dense: true,
            onTap: () => _openWorkLog(
                'Qayta yuvishga qaytarilgan', rework, WorkStage.yuvildi),
          ),
        if (returned.isNotEmpty)
          MetricRow(
            icon: Icons.assignment_return_rounded,
            color: AppColors.danger,
            label: 'Mijoz qaytardi',
            value: '${returned.length} ta zakaz',
            dense: true,
            onTap: () => _openDay(
              title: '$_periodLabel qaytarilgan',
              icon: Icons.assignment_return_rounded,
              color: AppColors.danger,
              select: (orders) => orders
                  .where((o) =>
                      o.returnedAt != null &&
                      isWithinRange(o.returnedAt!, _day, _end))
                  .toList(),
            ),
          ),
      ]);
    }
    return MetricListCard(
      title: 'Ishxona faoliyati',
      subtitle: _selection.fullLabel,
      icon: Icons.factory_rounded,
      color: AppColors.statusWashing,
      rows: rows,
    );
  }

  /// Hajm: "45 m² | 5 dona | 3 m"; faqat o'lchanmaganlar bo'lsa - "4 ta".
  static String _vol(ItemVolume v) {
    if (v.isEmpty) return '0';
    if (v.volumes.isEmpty) return '${v.itemCount} ta';
    return v.volumes
        .map((x) => formatUnitVolume(x.quantity, x.unit))
        .join(' | ');
  }

  static String? _volCaption(ItemVolume v, {bool live = false}) {
    if (v.isEmpty) return live ? 'navbat bo\'sh' : null;
    final measured = v.volumes.fold<int>(0, (s, x) => s + x.itemCount);
    final rest = v.itemCount - measured;
    return [
      '${v.itemCount} ta xizmat',
      if (rest > 0 && v.volumes.isNotEmpty) '$rest tasi o\'lchanmagan',
    ].join(' · ');
  }

  // ------------------------------------------------------------------ jamoa

  Widget _teamCard(DashboardDay? day) {
    final header = SectionTitle(
      title: 'Jamoa',
      subtitle: _selection.isToday ? 'Bugungi natijalar' : _selection.fullLabel,
    );
    if (day == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, const AppCard(child: _Loading())],
      );
    }
    if (day.employees.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          DashEmpty(
            icon: Icons.groups_outlined,
            text: _selection.isToday
                ? 'Bugun hali ish belgilanmagan'
                : 'Bu davrda ish belgilanmagan',
          ),
        ],
      );
    }
    final maxWork = day.employees.fold<double>(0, (m, w) {
      final v = w.washed.squareMeters + w.packaged.squareMeters;
      return v > m ? v : m;
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < day.employees.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, indent: 64, color: context.colorBorder),
                _TeamRow(
                  rank: i + 1,
                  work: day.employees[i],
                  inHand: _balances[day.employees[i].id],
                  maxWork: maxWork,
                  onTap: () {
                    final w = day.employees[i];
                    if (w.washLog.isNotEmpty) {
                      _openWorkLog(
                          '${w.name} - yuvgan', w.washLog, WorkStage.yuvildi);
                    } else if (w.packLog.isNotEmpty) {
                      _openWorkLog('${w.name} - qadoqlagan', w.packLog,
                          WorkStage.qadoqlandi);
                    }
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------ kassa

  Widget _cashCard(DashboardDay? day) {
    final theme = Theme.of(context);
    final names = {for (final e in _employees) e.id: e.fullName};
    String nameOf(CashBalance b) {
      final n = names[b.employeeId] ?? '';
      if (n.isNotEmpty) return n;
      return b.name.isEmpty ? 'Xodim' : b.name;
    }

    final inHand = _balances.values.where((b) => b.hasMoneyInHand).toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    final total = inHand.fold<double>(0, (s, b) => s + b.total);
    final pendingIds = {for (final h in _pending) h.employeeId};
    final income = day?.report.income.total ?? 0;
    final expenses = day?.report.expenseTotal ?? 0;
    final net = income - expenses;
    final debts = _debts;
    final debtSum = debts == null
        ? 0.0
        : som(debts.fold<double>(0, (s, o) => s + o.debtAmount));
    final kassa = _kassa;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          title: 'Kassa',
          actionLabel: 'Ochish',
          onAction: _openCash,
        ),
        for (final r in _advances) ...[
          AdvanceRequestCard(
            request: r,
            onApprove: () => _finance.approveAdvance(context, r, kassa: _kassa),
            onReject: () => _finance.rejectAdvance(context, r),
          ),
          const SizedBox(height: 10),
        ],
        for (final h in _pending) ...[
          HandoverRequestCard(
            handover: h,
            onConfirm: () => _cash.confirm(context, h),
            onReject: () => _cash.reject(context, h),
          ),
          const SizedBox(height: 10),
        ],
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Asosiy kassa - bosib turilsa 0 ga tushirish oynasi.
              InkWell(
                onTap: _openCash,
                onLongPress: kassa == null
                    ? null
                    : () => _finance.resetKassa(context, kassa),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 14),
                  child: Row(
                    children: [
                      const IconBubble(
                        icon: Icons.account_balance_rounded,
                        color: AppColors.success,
                        size: 44,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Asosiy kassa',
                                style: theme.textTheme.bodySmall),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                kassa == null ? '…' : fmtSom(kassa.total),
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: (kassa?.total ?? 0) < 0
                                      ? AppColors.danger
                                      : null,
                                ),
                              ),
                            ),
                            if (kassa != null)
                              Text(
                                'naqd ${formatAmount(kassa.cash)} · '
                                'karta ${formatAmount(kassa.card)}',
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          color: context.colorTextSecondary),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: context.colorBorder),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Xodimlar qo\'lida',
                          style: theme.textTheme.titleSmall),
                    ),
                    Text(
                      fmtSom(total),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: hasMoney(total) ? AppColors.warning : null,
                      ),
                    ),
                  ],
                ),
              ),
              if (inHand.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text('Hamma pul kassaga topshirilgan',
                      style: theme.textTheme.bodySmall),
                )
              else
                for (final b in inHand)
                  _InHandRow(
                    name: nameOf(b),
                    balance: b,
                    requested: pendingIds.contains(b.employeeId),
                    onReceive: () => _cash.receive(context,
                        balance: b, employeeName: nameOf(b)),
                  ),
              Divider(height: 1, color: context.colorBorder),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: _LabeledAmount(
                        label: 'Tushum',
                        value: fmtSom(income),
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _LabeledAmount(
                        label: 'Chiqim',
                        value: fmtSom(expenses),
                        color: AppColors.danger,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _LabeledAmount(
                        label: 'Sof qoldiq',
                        value: fmtSom(net),
                        color: net < 0 ? AppColors.danger : AppColors.success,
                        end: true,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: context.colorBorder),
              NavRow(
                icon: Icons.account_balance_wallet_outlined,
                color: AppColors.warning,
                title: 'Mijozlar qarzi',
                subtitle: debts == null ? null : '${debts.length} ta buyurtma',
                value: debts == null ? '…' : fmtSom(debtSum),
                onTap: () => _push((_) => DebtorsScreen(
                      currentUserId: widget.currentUserId,
                      currentUserName: widget.currentUserName,
                      access: _access,
                    )),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            'Tushum, chiqim va sof qoldiq - ${_selection.fullLabel.toLowerCase()} '
            'bo\'yicha. Asosiy kassani bosib tursangiz - 0 ga tushirish.',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------- filiallar

  Widget _branchesCard(DashboardPipeline current, DashboardDay? day) {
    final theme = Theme.of(context);
    final rows = <Widget>[];
    for (final branch in widget.branches) {
      final isCurrent = branch.id == widget.branch.id;
      final orders = isCurrent ? null : _branchOrders[branch.id];
      final int? active;
      final double? income;
      if (isCurrent) {
        active = current.active.length;
        income = day?.report.income.total;
      } else if (orders == null) {
        active = null;
        income = null;
      } else {
        active = orders.where(isActiveOrder).length;
        income = incomeForRange(orders, _day, _end).total;
      }
      rows.add(InkWell(
        onTap: isCurrent || widget.onSelectBranch == null
            ? null
            : () => widget.onSelectBranch!(branch),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              IconBubble(
                icon: Icons.storefront_rounded,
                color:
                    isCurrent ? AppColors.primary : AppColors.statusWarehouse,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Nom butun qatorni oladi - holat yorlig'i tor
                    // ekranda uni siqib chiqarmasligi uchun ikkinchi
                    // qatorda. Joriy filial ko'k ikonkasidan taniladi.
                    Text(
                      branch.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text.rich(
                      TextSpan(children: [
                        if (branch.paused)
                          const TextSpan(
                            text: 'To\'xtatilgan · ',
                            style: TextStyle(
                              color: AppColors.warning,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        TextSpan(
                          text:
                              active == null ? '…' : '$active ta faol buyurtma',
                        ),
                      ]),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    income == null ? '…' : fmtSom(income),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ),
              if (!isCurrent)
                Icon(Icons.chevron_right_rounded,
                    color: context.colorTextSecondary),
            ],
          ),
        ),
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          title: 'Filiallar',
          subtitle: 'Tushum · ${_selection.fullLabel}',
        ),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, indent: 64, color: context.colorBorder),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- xizmatlar

  /// Har bir xizmat turi bo'yicha bugungi ish: nechta buyurtma olindi,
  /// sexga keldi, yuvildi va qadoqlandi.
  Widget _servicesCard(DashboardDay? day) {
    final header = SectionTitle(
      title: 'Xizmatlar bo\'yicha',
      subtitle: 'Buyurtma va sexdagi ish · ${_selection.fullLabel}',
    );
    if (day == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, const AppCard(child: _Loading())],
      );
    }
    final services = day.services;
    if (services.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const DashEmpty(
            icon: Icons.layers_outlined,
            text: 'Bu davrda xizmatlar bo\'yicha ish yo\'q',
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < services.length; i++) ...[
                if (i > 0) Divider(height: 1, color: context.colorBorder),
                _ServiceRow(stats: services[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Bo'laklar
// ---------------------------------------------------------------------------

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.2),
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: opacity),
      ),
    );
  }
}

class _GlassStat extends StatelessWidget {
  const _GlassStat({required this.value, required this.label, this.onTap});

  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final box = Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          OneLineLabel(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white70,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: box,
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.color,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.action,
  });

  final Color color;
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      color: color.withValues(alpha: context.isDarkMode ? 0.14 : 0.07),
      borderColor: color.withValues(alpha: 0.35),
      radius: 16,
      child: Row(
        children: [
          IconBubble(icon: icon, color: color, size: 34, filled: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                if (subtitle != null)
                  Text(subtitle!, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          action ??
              Icon(Icons.chevron_right_rounded,
                  color: context.colorTextSecondary),
        ],
      ),
    );
  }
}

class _QuickAction {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final int badge;
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.actions});

  final List<_QuickAction> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: AppCard(
              onTap: actions[i].onTap,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 3),
              radius: 18,
              child: Column(
                children: [
                  Badge(
                    isLabelVisible: actions[i].badge > 0,
                    label: Text('${actions[i].badge}'),
                    child: IconBubble(
                      icon: actions[i].icon,
                      color: actions[i].color,
                      size: 42,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OneLineLabel(
                    actions[i].label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: context.colorTextPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Stage {
  const _Stage({
    required this.label,
    required this.icon,
    required this.color,
    required this.count,
    required this.caption,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final int count;
  final String caption;
  final VoidCallback onTap;
}

/// Bosqichlar ulushi - bitta segmentli chiziq.
class _StageBar extends StatelessWidget {
  const _StageBar({required this.stages});

  final List<_Stage> stages;

  @override
  Widget build(BuildContext context) {
    final total = stages.fold<int>(0, (s, x) => s + x.count);
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(
        height: 10,
        child: total == 0
            ? ColoredBox(color: context.colorSurfaceMuted)
            : Row(
                children: [
                  for (final s in stages)
                    if (s.count > 0)
                      Expanded(
                        flex: s.count,
                        child: Container(
                          margin: const EdgeInsets.only(right: 2),
                          color: s.color,
                        ),
                      ),
                ],
              ),
      ),
    );
  }
}

class _StageRow extends StatelessWidget {
  const _StageRow({required this.stage});

  final _Stage stage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: stage.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconBubble(icon: stage.icon, color: stage.color, size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(stage.label, style: theme.textTheme.titleSmall),
                  Text(
                    stage.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Text(
              '${stage.count}',
              style: theme.textTheme.titleLarge?.copyWith(
                color: stage.count > 0 ? null : context.colorTextSecondary,
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                color: context.colorTextSecondary),
          ],
        ),
      ),
    );
  }
}

class _ChartToggle extends StatelessWidget {
  const _ChartToggle({required this.income, required this.onChanged});

  final bool income;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(String label, bool selected, bool value) => GestureDetector(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: selected ? context.colorSurface : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              boxShadow: selected ? context.softShadow : null,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected
                    ? context.colorTextPrimary
                    : context.colorTextSecondary,
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg('Yuvish', !income, false),
          seg('Tushum', income, true),
        ],
      ),
    );
  }
}

class _TeamRow extends StatelessWidget {
  const _TeamRow({
    required this.rank,
    required this.work,
    required this.inHand,
    required this.maxWork,
    required this.onTap,
  });

  final int rank;
  final EmployeeWork work;
  final CashBalance? inHand;
  final double maxWork;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final day = work.day;
    final washed = work.washed;
    final packaged = work.packaged;
    final parts = <String>[
      if (work.washLog.isNotEmpty)
        'Yuvdi ${washed.squareMeters > 0 ? '${compactQuantity(washed.squareMeters)} m²' : '${washed.itemCount} ta'}',
      if (work.packLog.isNotEmpty)
        'Qadoqladi ${packaged.squareMeters > 0 ? '${compactQuantity(packaged.squareMeters)} m²' : '${packaged.itemCount} ta'}',
      if (day.createdOrders > 0) 'Ochdi ${day.createdOrders}',
      if (day.delivery.deliveredCount > 0)
        'Topshirdi ${day.delivery.deliveredCount}',
      if (day.delivery.pickedUpCount > 0)
        'Olib keldi ${day.delivery.pickedUpCount}',
    ];
    final amount = washed.squareMeters + packaged.squareMeters;
    final hand = inHand;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          children: [
            SizedBox(
              width: 38,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  InitialsAvatar(name: work.name, size: 38),
                  if (rank <= 3)
                    Positioned(
                      right: -4,
                      bottom: -2,
                      child: Container(
                        width: 18,
                        height: 18,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const [
                            Color(0xFFF5B301),
                            Color(0xFF9AA5B1),
                            Color(0xFFCD7F32),
                          ][rank - 1],
                          shape: BoxShape.circle,
                          border:
                              Border.all(color: context.colorSurface, width: 2),
                        ),
                        child: Text(
                          '$rank',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          work.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      if (hand != null && hand.hasMoneyInHand)
                        Pill(
                          label: compactSom(hand.total),
                          color: AppColors.success,
                          icon: Icons.account_balance_wallet_rounded,
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    parts.join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  if (maxWork > 0 && amount > 0) ...[
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: amount / maxWork,
                        minHeight: 5,
                        backgroundColor: context.colorSurfaceMuted,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InHandRow extends StatelessWidget {
  const _InHandRow({
    required this.name,
    required this.balance,
    required this.requested,
    required this.onReceive,
  });

  final String name;
  final CashBalance balance;
  final bool requested;
  final VoidCallback onReceive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 10, 6),
      child: Row(
        children: [
          InitialsAvatar(name: name, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall),
                Text(
                  [
                    if (hasMoney(balance.cash))
                      'naqd ${formatAmount(balance.cash)}',
                    if (hasMoney(balance.card))
                      'karta ${formatAmount(balance.card)}',
                    if (requested) 'so\'rov yubordi',
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          FilledButton.tonal(
            onPressed: onReceive,
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            child: const Text('Qabul'),
          ),
        ],
      ),
    );
  }
}

/// Bitta xizmat turining bugungi ko'rsatkichlari - to'rt ustunda.
class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.stats});

  final ServiceDayStats stats;

  /// Hajm bo'lsa asosiy birlikdagi miqdor ("42.5 m²") va ostida soni,
  /// bo'lmasa faqat soni.
  static (String, String?) _volume(ItemVolume v) {
    if (v.isEmpty) return ('0', null);
    if (v.volumes.isEmpty) return ('${v.itemCount} ta', null);
    final main = v.volumes.first;
    final rest = v.volumes.skip(1).map((x) => formatVolume(x.quantity, x.unit));
    return (
      formatVolume(main.quantity, main.unit),
      ['${v.itemCount} ta', ...rest].join(' · '),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final arrived = _volume(stats.arrived);
    final washed = _volume(stats.washed);
    final packaged = _volume(stats.packaged);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBubble(
                icon: Icons.layers_rounded,
                color: AppColors.primary,
                size: 28,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  stats.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final metrics = [
              _ServiceMetric(
                label: 'Buyurtma',
                value: '${stats.orders}',
                caption: stats.orderedItems > stats.orders
                    ? '${stats.orderedItems} ta xizmat'
                    : null,
                color: AppColors.primary,
                active: stats.orders > 0,
              ),
              _ServiceMetric(
                label: 'Sexga keldi',
                value: arrived.$1,
                caption: arrived.$2,
                color: AppColors.statusPickup,
                active: !stats.arrived.isEmpty,
              ),
              _ServiceMetric(
                label: 'Yuvildi',
                value: washed.$1,
                caption: washed.$2,
                color: AppColors.statusWashing,
                active: !stats.washed.isEmpty,
              ),
              _ServiceMetric(
                label: 'Qadoqlandi',
                value: packaged.$1,
                caption: packaged.$2,
                color: AppColors.statusReadyDelivery,
                active: !stats.packaged.isEmpty,
              ),
            ];
            Widget row(List<Widget> cells) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final c in cells) Expanded(child: c)],
                );
            // Tor ekranda (yoki katta shriftda) to'rt ustun sig'maydi -
            // ikki qatorga bo'linadi, yozuvlar kichraymaydi.
            final minColumn = MediaQuery.textScalerOf(context).scale(76);
            if (constraints.maxWidth / 4 >= minColumn) return row(metrics);
            return Column(
              children: [
                row(metrics.sublist(0, 2)),
                const SizedBox(height: 10),
                row(metrics.sublist(2)),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _ServiceMetric extends StatelessWidget {
  const _ServiceMetric({
    required this.label,
    required this.value,
    required this.caption,
    required this.color,
    required this.active,
  });

  final String label;
  final String value;
  final String? caption;
  final Color color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = context.colorTextSecondary;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Raqam hech qachon kesilmaydi - joy yetmasa kichrayadi.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: active ? color : muted,
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (caption != null)
            Text(
              caption!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 10.5),
            ),
        ],
      ),
    );
  }
}

class _LabeledAmount extends StatelessWidget {
  const _LabeledAmount({
    required this.label,
    required this.value,
    required this.color,
    this.end = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment:
          end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: end ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800, color: color),
          ),
        ),
      ],
    );
  }
}
