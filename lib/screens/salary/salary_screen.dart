import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/employee.dart';
import '../../models/finance.dart';
import '../../models/order.dart';
import '../../models/payroll.dart';
import '../../services/employee_service.dart';
import '../../services/finance_service.dart';
import '../../services/order_service.dart';
import '../../services/payroll_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../utils/salary_math.dart';
import '../../widgets/report_hero.dart';
import '../../widgets/ui_kit.dart';
import '../cash/finance_actions.dart';
import '../staff/payroll_screen.dart';
import 'employee_salary_screen.dart';
import 'salary_widgets.dart';

/// "Maosh" - boshqaruvchi uchun: tanlangan oyda har bir xodimga qancha
/// hisoblangan, qancha berilgan, qoldiq/qarz va holat ("To'landi",
/// "Qarzdor"...). Xodim bosilsa - uning oylik sahifasi.
class SalaryScreen extends StatefulWidget {
  const SalaryScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
  });

  final String currentUserId;
  final String currentUserName;

  @override
  State<SalaryScreen> createState() => _SalaryScreenState();
}

class _SalaryScreenState extends State<SalaryScreen> {
  final _finance = FinanceService();
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  List<Employee>? _employees;
  Payroll? _payroll;
  Map<String, FixedSalary>? _fixed;
  List<AdvanceRequest> _requests = const [];
  Map<String, EmployeeMonth>? _data;
  Map<String, EmployeeMonth>? _previous;
  List<Order>? _orders;
  Object? _error;

  final _staticSubs = <StreamSubscription<Object?>>[];
  final _monthSubs = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    _staticSubs.addAll([
      EmployeeService().streamEmployees().listen(
            (v) => setState(() => _employees = v),
            onError: _onError,
          ),
      PayrollService().stream().listen(
            (v) => setState(() => _payroll = v),
            onError: _onError,
          ),
      _finance.streamFixedAll().listen(
            (v) => setState(() => _fixed = v),
            onError: _onError,
          ),
      _finance.streamPendingRequests().listen(
            (v) => setState(() => _requests = v),
            onError: (_) {},
          ),
    ]);
    _listenMonth();
  }

  void _onError(Object e) {
    if (mounted) setState(() => _error = e);
  }

  void _listenMonth() {
    for (final s in _monthSubs) {
      s.cancel();
    }
    _monthSubs.clear();
    _data = null;
    _previous = null;
    _orders = null;
    final prev = DateTime(_month.year, _month.month - 1);
    _monthSubs.addAll([
      _finance.streamMonth(_month).listen(
            (v) => setState(() => _data = v),
            onError: _onError,
          ),
      _finance.streamMonth(prev).listen(
            (v) => setState(() => _previous = v),
            onError: _onError,
          ),
      OrderService()
          .streamPayrollOrders(_month, endOfMonth(_month))
          .listen((v) => setState(() => _orders = v), onError: _onError),
    ]);
  }

  @override
  void dispose() {
    for (final s in [..._staticSubs, ..._monthSubs]) {
      s.cancel();
    }
    super.dispose();
  }

  void _setMonth(DateTime month) {
    setState(() {
      _month = DateTime(month.year, month.month);
      _error = null;
    });
    _listenMonth();
  }

  bool get _ready =>
      _employees != null &&
      _payroll != null &&
      _fixed != null &&
      _data != null &&
      _previous != null &&
      _orders != null;

  FinanceActions get _actions => FinanceActions(
        adminId: widget.currentUserId,
        adminName: widget.currentUserName,
      );

  void _open(String id, String name) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EmployeeSalaryScreen(
        employeeId: id,
        employeeName: name,
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
        initialMonth: _month,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Maosh'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const PayrollScreen(),
            )),
            icon: const Icon(Icons.tune_rounded, size: 20),
            label: const Text('Ishbay narxlari'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    final bottom = MediaQuery.of(context).padding.bottom;
    final children = <Widget>[
      MonthSwitcher(month: _month, onChanged: _setMonth),
      const SizedBox(height: 14),
    ];
    if (_error != null && !_ready) {
      children.add(AppCard(
        child: Column(
          children: [
            Text('Ma\'lumotni yuklab bo\'lmadi',
                style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                setState(() => _error = null);
                _listenMonth();
              },
              child: const Text('Qayta urinish'),
            ),
          ],
        ),
      ));
    } else if (!_ready) {
      children.add(const Padding(
        padding: EdgeInsets.symmetric(vertical: 60),
        child: Center(child: CircularProgressIndicator()),
      ));
    } else {
      children.addAll(_content());
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + bottom),
          children: children,
        ),
      ),
    );
  }

  List<Widget> _content() {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final ishbay = ishbayByEmployee(
      orders: _orders!,
      payroll: _payroll!,
      start: _month,
      end: endOfMonth(_month),
    );
    final names = {for (final e in _employees!) e.id: e.fullName};
    // Faol xodimlar + shu oyda hisobi bor (keyin o'chirilgan/bloklangan)
    // xodimlar.
    final ids = <String>{
      for (final e in _employees!)
        if (e.active) e.id,
      ..._data!.keys,
      for (final entry in ishbay.entries)
        if (entry.value.total > 0) entry.key,
    };
    final rows = [
      for (final id in ids)
        (
          id: id,
          name: (names[id] ?? '').isEmpty ? 'Xodim' : names[id]!,
          employee: _employees!.where((e) => e.id == id).firstOrNull,
          summary: salarySummaryFor(
            month: _month,
            data: _data![id] ?? EmployeeMonth.empty,
            previous: _previous![id] ?? EmployeeMonth.empty,
            fixed: _fixed![id] ?? FixedSalary.none,
            ishbay: ishbay[id] ?? IshbayBreakdown.zero,
            now: now,
          ),
        ),
    ]..sort((a, b) {
        final ae = a.summary.status == SalaryStatus.none;
        final be = b.summary.status == SalaryStatus.none;
        if (ae != be) return ae ? 1 : -1;
        final byEarned = (b.summary.earned + b.summary.carryIn)
            .compareTo(a.summary.earned + a.summary.carryIn);
        return byEarned != 0
            ? byEarned
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    double sum(double Function(SalarySummary s) f) =>
        rows.fold<double>(0, (t, r) => t + f(r.summary));
    final earned = sum((s) => s.earned);
    final paid = sum((s) => s.paid);
    final owed = sum((s) => s.balance > 0 ? s.balance : 0);
    final debt = sum((s) => s.balance < 0 ? -s.balance : 0);
    final paidCount =
        rows.where((r) => r.summary.status == SalaryStatus.paid).length;
    final debtCount = rows.where((r) => r.summary.isDebt).length;
    final running = !now.isAfter(endOfMonth(_month));

    return [
      ReportHero(
        icon: Icons.workspace_premium_rounded,
        caption: 'Maosh fondi · ${monthLabel(_month)}',
        value: fmtSom(earned),
        chips: [
          HeroChip(
            icon: Icons.payments_rounded,
            label: 'Berildi ${formatAmount(paid)}',
          ),
          HeroChip(
            icon: Icons.schedule_rounded,
            label: '${running ? 'Hozircha qoldiq' : 'Berilishi kerak'} '
                '${formatAmount(owed)}',
          ),
          if (debt >= 1)
            HeroChip(
              icon: Icons.error_outline_rounded,
              label: 'Qarzlar ${formatAmount(debt)}',
            ),
        ],
        stats: [
          HeroStat(value: '${rows.length}', label: 'Xodim'),
          HeroStat(value: '$paidCount', label: 'To\'landi'),
          HeroStat(value: '$debtCount', label: 'Qarzdor'),
        ],
      ),
      if (!_payroll!.isConfigured) ...[
        const SizedBox(height: 12),
        AppCard(
          color: AppColors.warning.withValues(alpha: 0.08),
          borderColor: AppColors.warning.withValues(alpha: 0.4),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => const PayrollScreen(),
          )),
          child: Row(
            children: [
              const IconBubble(
                icon: Icons.tune_rounded,
                color: AppColors.warning,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Ishbay narxlari kiritilmagan - ishbay 0 hisoblanadi. '
                  'Narxlarni kiritish uchun bosing.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: context.colorTextPrimary),
                ),
              ),
            ],
          ),
        ),
      ],
      if (_requests.isNotEmpty) ...[
        const SizedBox(height: 22),
        SectionTitle(
          title: 'Avans so\'rovlari',
          subtitle: '${_requests.length} ta tasdiq kutmoqda',
        ),
        ResponsiveCards(children: [
          for (final r in _requests)
            AdvanceRequestCard(
              request: r,
              onApprove: () => _actions.approveAdvance(context, r),
              onReject: () => _actions.rejectAdvance(context, r),
            ),
        ]),
      ],
      const SizedBox(height: 22),
      SectionTitle(
        title: 'Xodimlar',
        subtitle: running
            ? 'Oy davom etmoqda - summalar jonli hisoblanadi'
            : 'Oylik berilganda "Oylik berildi" ni bosing',
      ),
      if (rows.isEmpty)
        AppCard(
          child: Text('Faol xodim yo\'q', style: theme.textTheme.bodySmall),
        )
      else
        ResponsiveCards(
          minCardWidth: 360,
          children: [
            for (final r in rows)
              _EmployeeSalaryCard(
                name: r.name,
                subtitle: r.employee == null
                    ? 'O\'chirilgan xodim'
                    : !r.employee!.active
                        ? 'Bloklangan'
                        : r.employee!.sectionsLabel,
                summary: r.summary,
                onTap: () => _open(r.id, r.name),
              ),
          ],
        ),
    ];
  }
}

class _EmployeeSalaryCard extends StatelessWidget {
  const _EmployeeSalaryCard({
    required this.name,
    required this.subtitle,
    required this.summary,
    required this.onTap,
  });

  final String name;
  final String subtitle;
  final SalarySummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = summary;
    final bal = balanceLabel(s);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InitialsAvatar(name: name, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SalaryStatusPill(status: s.status),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _Figure(
                label: 'Hisoblangan',
                value: s.earned + s.carryIn,
              ),
              _Figure(label: 'Berildi', value: s.paid),
              _Figure(
                label: s.isDebt ? 'Qarz' : 'Qoldiq',
                value: s.balance.abs(),
                color: bal.color,
                alignEnd: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({
    required this.label,
    required this.value,
    this.color,
    this.alignEnd = false,
  });

  final String label;
  final double value;
  final Color? color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment:
            alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatAmount(value),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: color ?? context.colorTextPrimary,
              ),
            ),
          ),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
