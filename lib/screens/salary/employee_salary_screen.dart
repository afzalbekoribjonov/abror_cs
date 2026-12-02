import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/finance.dart';
import '../../models/order.dart';
import '../../models/payroll.dart';
import '../../services/finance_service.dart';
import '../../services/order_service.dart';
import '../../services/payroll_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../utils/salary_math.dart';
import '../../widgets/money_form_sheet.dart';
import '../../widgets/ui_kit.dart';
import '../cash/finance_actions.dart';
import 'salary_widgets.dart';

/// Bitta xodimning oylik hisobi.
///
/// Boshqaruvchi uchun - to'liq boshqaruv: "Oylik berildi", avans, bonus,
/// mukofot, jarima, qat'iy oylik, yozuvni bekor qilish. Xodimning o'zi
/// uchun ([readOnly]) - faqat ko'rish ("Daromadim").
class EmployeeSalaryScreen extends StatefulWidget {
  const EmployeeSalaryScreen({
    super.key,
    required this.employeeId,
    required this.employeeName,
    required this.currentUserId,
    required this.currentUserName,
    this.initialMonth,
    this.readOnly = false,
  });

  final String employeeId;
  final String employeeName;
  final String currentUserId;
  final String currentUserName;
  final DateTime? initialMonth;
  final bool readOnly;

  @override
  State<EmployeeSalaryScreen> createState() => _EmployeeSalaryScreenState();
}

class _EmployeeSalaryScreenState extends State<EmployeeSalaryScreen> {
  final _finance = FinanceService();
  late DateTime _month = _monthOf(widget.initialMonth ?? DateTime.now());

  EmployeeMonth? _data;
  EmployeeMonth? _previous;
  FixedSalary? _fixed;
  Payroll? _payroll;
  List<Order>? _orders;
  List<AdvanceRequest> _requests = const [];
  Object? _error;

  /// O'tgan oylar tarixi (yangisi birinchi).
  List<({DateTime month, EmployeeMonth data})>? _history;

  final _monthSubs = <StreamSubscription<Object?>>[];
  final _staticSubs = <StreamSubscription<Object?>>[];

  static DateTime _monthOf(DateTime d) => DateTime(d.year, d.month);

  @override
  void initState() {
    super.initState();
    _staticSubs.addAll([
      _finance.streamFixedOf(widget.employeeId).listen(
            (v) => setState(() => _fixed = v),
            onError: _onError,
          ),
      PayrollService().stream().listen(
            (v) => setState(() => _payroll = v),
            onError: _onError,
          ),
      _finance.streamRequestsOf(widget.employeeId, limit: 10).listen(
            (v) => setState(() => _requests = v),
            // So'rovlar ixtiyoriy - xatosi butun sahifani to'xtatmaydi.
            onError: (_) {},
          ),
    ]);
    _listenMonth();
    _loadHistory();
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
      _finance.streamEmployeeMonth(widget.employeeId, _month).listen(
            (v) => setState(() => _data = v),
            onError: _onError,
          ),
      _finance.streamEmployeeMonth(widget.employeeId, prev).listen(
            (v) => setState(() => _previous = v),
            onError: _onError,
          ),
      OrderService()
          .streamPayrollOrders(_month, endOfMonth(_month))
          .listen((v) => setState(() => _orders = v), onError: _onError),
    ]);
  }

  /// Oxirgi 6 oy (joriy oydan oldingilar) - bir martalik o'qish.
  Future<void> _loadHistory() async {
    final now = DateTime.now();
    final months = [
      for (var i = 1; i <= 6; i++) DateTime(now.year, now.month - i),
    ];
    try {
      final data = await Future.wait(
          months.map((m) => _finance.fetchEmployeeMonth(widget.employeeId, m)));
      if (!mounted) return;
      setState(() => _history = [
            for (var i = 0; i < months.length; i++)
              (month: months[i], data: data[i]),
          ]);
    } catch (_) {
      if (mounted) setState(() => _history = const []);
    }
  }

  @override
  void dispose() {
    for (final s in [..._monthSubs, ..._staticSubs]) {
      s.cancel();
    }
    super.dispose();
  }

  void _setMonth(DateTime month) {
    setState(() {
      _month = _monthOf(month);
      _error = null;
    });
    _listenMonth();
  }

  bool get _ready =>
      _data != null &&
      _previous != null &&
      _fixed != null &&
      _payroll != null &&
      _orders != null;

  IshbayBreakdown get _ishbay =>
      ishbayByEmployee(
        orders: _orders!,
        payroll: _payroll!,
        start: _month,
        end: endOfMonth(_month),
      )[widget.employeeId] ??
      IshbayBreakdown.zero;

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) _toast(done);
    } catch (e) {
      if (mounted) _toast('Saqlab bo\'lmadi: $e');
    }
  }

  // ---------------------------------------------------------------------
  // Amallar (boshqaruvchi)
  // ---------------------------------------------------------------------

  Future<void> _paySalary(SalarySummary s) async {
    final name = widget.employeeName;
    final running = s.isRunning;
    final close = s.toClose(
      at: DateTime.now().millisecondsSinceEpoch,
      byName: widget.currentUserName,
    );
    if (s.balance < 1) {
      // Beriladigan pul yo'q: oy faqat yopiladi (qarz keyingi oyga o'tadi).
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Oyni yopish'),
          content: Text(
            s.isDebt
                ? '$name ${monthLabel(_month)} uchun ${fmtSom(-s.balance)} '
                    'qarzdor. Oy yopiladi va bu qarz keyingi oy oyligidan '
                    'ushlab qolinadi.'
                : '${monthLabel(_month)} hisobi teng. Oy "To\'landi" deb '
                    'yopiladi.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Bekor qilish'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Yopish'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await _run(
        () => _finance.writeClose(
          employeeId: widget.employeeId,
          month: _month,
          close: close,
        ),
        '${monthLabel(_month)} yopildi',
      );
      _loadHistory();
      return;
    }
    final result = await showMoneyFormSheet(
      context,
      title: 'Oylik berish',
      subtitle: '$name · ${monthLabel(_month)} · '
          'qoldiq ${fmtSom(s.balance)}',
      confirmLabel: 'Oylik berildi',
      icon: Icons.payments_rounded,
      color: AppColors.success,
      initialAmount: s.balance,
      askMethod: true,
      noteLabel: 'Izoh (ixtiyoriy)',
      warning: [
        'Summa asosiy kassadan ayiriladi va oy hisobi yopiladi.',
        'Qoldiqdan kam bersangiz - farq keyingi oyga o\'tadi; '
            'ko\'p bersangiz - xodim qarzdor bo\'ladi.',
        if (running)
          'Oy hali tugamagan: oyning qolgan kunlaridagi ishbay keyin '
              '"Hisobni yangilash" orqali qo\'shiladi.',
      ].join(' '),
    );
    if (result == null) return;
    await _run(
      () => _finance.addEntry(
        employeeId: widget.employeeId,
        employeeName: name,
        month: _month,
        type: SalaryEntryType.salary,
        amount: result.amount,
        method: result.method,
        note: result.note,
        byId: widget.currentUserId,
        byName: widget.currentUserName,
        close: close,
      ),
      '$name ga ${fmtSom(result.amount)} oylik berildi',
    );
    _loadHistory();
  }

  Future<void> _giveAdvance() async {
    final result = await showMoneyFormSheet(
      context,
      title: 'Avans berish',
      subtitle: '${widget.employeeName} · ${monthLabel(_month)} hisobiga',
      confirmLabel: 'Avans berildi',
      icon: salaryEntryIcon(SalaryEntryType.advance),
      color: salaryEntryColor(SalaryEntryType.advance),
      askMethod: true,
      noteLabel: 'Sabab (ixtiyoriy)',
      warning: 'Summa asosiy kassadan ayiriladi va shu oy oyligidan '
          'ushlab qolinadi.',
    );
    if (result == null) return;
    await _run(
      () => _finance.addEntry(
        employeeId: widget.employeeId,
        employeeName: widget.employeeName,
        month: _month,
        type: SalaryEntryType.advance,
        amount: result.amount,
        method: result.method,
        note: result.note,
        byId: widget.currentUserId,
        byName: widget.currentUserName,
      ),
      'Avans yozildi · ${fmtSom(result.amount)}',
    );
  }

  Future<void> _addAdjustment(SalaryEntryType type) async {
    final isFine = type == SalaryEntryType.fine;
    final result = await showMoneyFormSheet(
      context,
      title: type.label,
      subtitle: '${widget.employeeName} · ${monthLabel(_month)}',
      confirmLabel: isFine ? 'Jarima yozish' : 'Qo\'shish',
      icon: salaryEntryIcon(type),
      color: salaryEntryColor(type),
      noteLabel: 'Sabab',
      noteHint:
          isFine ? 'masalan: kechikib keldi' : 'masalan: yaxshi ish uchun',
      noteRequired: isFine,
      warning: isFine
          ? 'Summa shu oy oyligidan ayiriladi. Kassaga ta\'sir qilmaydi.'
          : 'Summa shu oy oyligiga qo\'shiladi va oylik berilganda '
              'kassadan chiqadi.',
    );
    if (result == null) return;
    await _run(
      () => _finance.addEntry(
        employeeId: widget.employeeId,
        employeeName: widget.employeeName,
        month: _month,
        type: type,
        amount: result.amount,
        note: result.note,
        byId: widget.currentUserId,
        byName: widget.currentUserName,
      ),
      '${type.label} yozildi · ${fmtSom(result.amount)}',
    );
  }

  Future<void> _setFixed() async {
    final current = _fixed?.forMonth(_month) ?? 0;
    final result = await showMoneyFormSheet(
      context,
      title: 'Qat\'iy oylik',
      subtitle: '${widget.employeeName} · ${monthLabel(_month)} dan boshlab',
      confirmLabel: 'Saqlash',
      icon: Icons.event_repeat_rounded,
      color: AppColors.primary,
      initialAmount: current,
      allowZero: true,
      noteLabel: 'Izoh (ixtiyoriy)',
      warning: 'Har oy ishbayga qo\'shib hisoblanadi. 0 - qat\'iy oylik '
          'yo\'q (faqat ishbay). Yopilgan oylarga ta\'sir qilmaydi.',
    );
    if (result == null) return;
    await _run(
      () => _finance.setFixed(
        employeeId: widget.employeeId,
        month: _month,
        amount: result.amount,
      ),
      result.amount <= 0
          ? 'Qat\'iy oylik olib tashlandi'
          : 'Qat\'iy oylik: ${fmtSom(result.amount)}',
    );
  }

  Future<void> _refreshClose(SalarySummary live) async {
    final closed = _data?.close;
    if (closed == null) return;
    await _run(
      () => _finance.writeClose(
        employeeId: widget.employeeId,
        month: _month,
        close: MonthClose(
          fixed: live.fixed,
          ishbay: live.ishbay.total,
          carryIn: live.carryIn,
          at: closed.at,
          byName: closed.byName,
        ),
      ),
      'Hisob yangilandi',
    );
  }

  Future<void> _deleteEntry(SalaryEntry entry) async {
    final payout = entry.type.payout;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${entry.type.label} bekor qilinsinmi?'),
        content: Text(
          '${fmtSom(entry.amount)} yozuvi o\'chiriladi.'
          '${payout ? ' Berilgan pul kassaga qaytariladi.' : ''}'
          '${entry.reqId.isNotEmpty ? ' Xodimning avans so\'rovi "rad etildi" holatiga o\'tadi.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Yo\'q'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Bekor qilish'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(
      () => _finance.deleteEntry(
        employeeId: widget.employeeId,
        employeeName: widget.employeeName,
        month: _month,
        entry: entry,
        byId: widget.currentUserId,
        byName: widget.currentUserName,
      ),
      'Yozuv bekor qilindi',
    );
  }

  // ---------------------------------------------------------------------
  // Ko'rinish
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isAdmin = !widget.readOnly;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.readOnly ? 'Daromadim' : widget.employeeName),
        actions: [
          if (isAdmin)
            IconButton(
              tooltip: 'Qat\'iy oylik',
              icon: const Icon(Icons.event_repeat_rounded),
              onPressed: _setFixed,
            ),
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
        constraints: const BoxConstraints(maxWidth: 820),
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
    final isAdmin = !widget.readOnly;
    final ishbay = _ishbay;
    final live = liveSalarySummary(
      month: _month,
      data: _data!,
      previous: _previous!,
      fixed: _fixed!,
      ishbay: ishbay,
      now: now,
    );
    final s = salarySummaryFor(
      month: _month,
      data: _data!,
      previous: _previous!,
      fixed: _fixed!,
      ishbay: ishbay,
      now: now,
    );
    final closed = _data!.close;
    final drift = closed == null
        ? 0.0
        : (live.earned + live.carryIn) - (s.earned + s.carryIn);
    final pending = _requests.where((r) => r.isPending).toList();
    final monthRequests = _requests
        .where((r) => !r.isPending && r.month == monthKey(_month))
        .toList();

    return [
      _SummaryHero(summary: s),
      if (closed != null && drift.abs() >= 1 && isAdmin) ...[
        const SizedBox(height: 12),
        AppCard(
          color: AppColors.primary.withValues(alpha: 0.06),
          borderColor: AppColors.primary.withValues(alpha: 0.3),
          child: Row(
            children: [
              const IconBubble(
                icon: Icons.sync_rounded,
                color: AppColors.primary,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Oy yopilgandan keyin hisob o\'zgargan: '
                  '${drift > 0 ? '+' : '−'}${fmtSom(drift.abs())} '
                  '(ishbay yoki qat\'iy oylik).',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: context.colorTextPrimary),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: () => _refreshClose(live),
                child: const Text('Yangilash'),
              ),
            ],
          ),
        ),
      ],
      if (isAdmin) ...[
        const SizedBox(height: 14),
        _Actions(
          summary: s,
          onPay: () => _paySalary(s),
          onAdvance: _giveAdvance,
          onBonus: () => _addAdjustment(SalaryEntryType.bonus),
          onReward: () => _addAdjustment(SalaryEntryType.reward),
          onFine: () => _addAdjustment(SalaryEntryType.fine),
        ),
      ],
      if (pending.isNotEmpty) ...[
        const SizedBox(height: 22),
        SectionTitle(
          title: 'Avans so\'rovi',
          subtitle: '${pending.length} ta kutmoqda',
        ),
        for (final r in pending) ...[
          if (isAdmin)
            AdvanceRequestCard(
              request: r,
              onApprove: () => FinanceActions(
                adminId: widget.currentUserId,
                adminName: widget.currentUserName,
              ).approveAdvance(context, r),
              onReject: () => FinanceActions(
                adminId: widget.currentUserId,
                adminName: widget.currentUserName,
              ).rejectAdvance(context, r),
            )
          else
            _RequestRow(request: r),
          const SizedBox(height: 10),
        ],
      ],
      const SizedBox(height: 22),
      SalaryBreakdownCard(summary: s),
      const SizedBox(height: 22),
      SectionTitle(
        title: 'Yozuvlar',
        subtitle: _data!.entries.isEmpty
            ? 'Bu oyda yozuv yo\'q'
            : '${_data!.entries.length} ta',
      ),
      if (_data!.entries.isEmpty)
        AppCard(
          child: Text(
            isAdmin
                ? 'Avans, bonus, mukofot, jarima va oylik to\'lovlari shu '
                    'yerda ko\'rinadi.'
                : 'Bu oyda avans yoki to\'lov yozilmagan.',
            style: theme.textTheme.bodySmall,
          ),
        )
      else
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < _data!.entries.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, indent: 62, color: context.colorBorder),
                SalaryEntryTile(
                  entry: _data!.entries[i],
                  onDelete:
                      isAdmin ? () => _deleteEntry(_data!.entries[i]) : null,
                ),
              ],
            ],
          ),
        ),
      if (monthRequests.isNotEmpty) ...[
        const SizedBox(height: 22),
        const SectionTitle(title: 'Avans so\'rovlari'),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (final r in monthRequests) _RequestRow(request: r),
            ],
          ),
        ),
      ],
      const SizedBox(height: 22),
      const SectionTitle(title: 'O\'tgan oylar'),
      _HistoryCard(
        history: _history,
        now: now,
        selected: _month,
        onTap: _setMonth,
      ),
    ];
  }
}

class _SummaryHero extends StatelessWidget {
  const _SummaryHero({required this.summary});

  final SalarySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = summary;
    final bal = balanceLabel(s);
    final status = s.status;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: AppColors.heroGradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    bal.label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(salaryStatusIcon(status),
                          size: 14, color: salaryStatusColor(status)),
                      const SizedBox(width: 4),
                      Text(
                        status.label,
                        style: TextStyle(
                          color: salaryStatusColor(status),
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                fmtSom(s.balance.abs()),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _HeroFigure(label: 'Hisoblangan', value: s.earned + s.carryIn),
                _HeroFigure(label: 'Berildi', value: s.paid),
                _HeroFigure(label: 'Ishbay', value: s.ishbay.total),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroFigure extends StatelessWidget {
  const _HeroFigure({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatAmount(value),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.summary,
    required this.onPay,
    required this.onAdvance,
    required this.onBonus,
    required this.onReward,
    required this.onFine,
  });

  final SalarySummary summary;
  final VoidCallback onPay;
  final VoidCallback onAdvance;
  final VoidCallback onBonus;
  final VoidCallback onReward;
  final VoidCallback onFine;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final payLabel = s.balance >= 1
        ? 'Oylik berildi · ${fmtSom(s.balance)}'
        : s.data.isClosed
            ? 'Oy yopilgan'
            : 'Oyni yopish';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: s.balance < 1 && s.data.isClosed ? null : onPay,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.success,
            minimumSize: const Size.fromHeight(50),
          ),
          icon: const Icon(Icons.payments_rounded),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(payLabel),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final (i, a) in [
              (SalaryEntryType.advance, onAdvance),
              (SalaryEntryType.bonus, onBonus),
              (SalaryEntryType.reward, onReward),
              (SalaryEntryType.fine, onFine),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _SmallAction(type: a.$1, onTap: a.$2)),
            ],
          ],
        ),
      ],
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({required this.type, required this.onTap});

  final SalaryEntryType type;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = salaryEntryColor(type);
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            children: [
              Icon(salaryEntryIcon(type), color: color, size: 22),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  type == SalaryEntryType.advance ? 'Avans' : type.label,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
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

class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.request});

  final AdvanceRequest request;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = request;
    final color = switch (r.status) {
      RequestStatus.pending => AppColors.warning,
      RequestStatus.approved => AppColors.success,
      RequestStatus.rejected => AppColors.danger,
    };
    final at = DateTime.fromMillisecondsSinceEpoch(r.createdAt);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          IconBubble(
            icon: salaryEntryIcon(SalaryEntryType.advance),
            color: color,
            size: 36,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Avans so\'rovi · ${fmtSom(r.amount)}',
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  [
                    dayLabel(at),
                    if (r.note.isNotEmpty) r.note,
                    if (r.decisionNote.isNotEmpty) r.decisionNote,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pill(
            label: r.status == RequestStatus.approved &&
                    r.approvedAmount > 0 &&
                    r.approvedAmount != r.amount
                ? '${r.status.label}: ${formatAmount(r.approvedAmount)}'
                : r.status.label,
            color: color,
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.history,
    required this.now,
    required this.selected,
    required this.onTap,
  });

  final List<({DateTime month, EmployeeMonth data})>? history;
  final DateTime now;
  final DateTime selected;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = history;
    if (list == null) {
      return const AppCard(
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
      );
    }
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < list.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: 16, color: context.colorBorder),
            _historyRow(context, theme, list[i].month, list[i].data),
          ],
        ],
      ),
    );
  }

  Widget _historyRow(
      BuildContext context, ThemeData theme, DateTime month, EmployeeMonth d) {
    final s = summaryFromClose(month, d, now);
    final paid =
        d.sumOf(SalaryEntryType.advance) + d.sumOf(SalaryEntryType.salary);
    final status = s?.status;
    final isSelected =
        month.year == selected.year && month.month == selected.month;
    return InkWell(
      onTap: () => onTap(month),
      child: Container(
        color: isSelected ? AppColors.primary.withValues(alpha: 0.06) : null,
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(monthLabel(month), style: theme.textTheme.titleSmall),
                  Text(
                    s == null
                        ? (paid > 0
                            ? 'Berilgan: ${fmtSom(paid)} · oy yopilmagan'
                            : 'Oy yopilmagan')
                        : 'Hisoblangan ${fmtSom(s.earned + s.carryIn)} · '
                            'berildi ${fmtSom(s.paid)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (status != null)
              SalaryStatusPill(status: status)
            else
              Pill(
                label: 'Yopilmagan',
                color: AppColors.statusWarehouse,
                icon: Icons.lock_open_rounded,
              ),
            Icon(Icons.chevron_right_rounded,
                color: context.colorTextSecondary),
          ],
        ),
      ),
    );
  }
}
