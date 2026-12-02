import 'dart:async';

import 'package:flutter/material.dart';

import '../../layout/desktop_nav.dart';
import '../../models/cash.dart';
import '../../models/employee.dart';
import '../../models/expense.dart';
import '../../models/finance.dart';
import '../../services/cash_service.dart';
import '../../services/employee_service.dart';
import '../../services/expense_service.dart';
import '../../services/finance_service.dart';
import '../../services/workspace.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../widgets/cash_widgets.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/ui_kit.dart';
import '../admin/expenses_screen.dart';
import '../dashboard/dashboard_widgets.dart' show DashEmpty;
import 'cash_actions.dart';
import 'finance_actions.dart';

/// Filial kassasi.
///
///  * Asosiy kassa - xodimlardan qabul qilingan va boshqaruvchi olgan pul
///    shu yerda yig'iladi; chiqim, avans va oyliklar shu yerdan ayiriladi.
///    Summani bosib turilsa - 0 ga tushirish oynasi.
///  * So'rovlar - avans so'rovlari va kassaga topshirish so'rovlari.
///  * Xodimlar qo'lida - hali kassaga topshirilmagan pul.
///  * Tarix - tanlangan davrdagi har bir kirim va chiqim.
class CashScreen extends StatefulWidget {
  const CashScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
  });

  final String currentUserId;
  final String currentUserName;

  @override
  State<CashScreen> createState() => _CashScreenState();
}

class _CashScreenState extends State<CashScreen> {
  final _cash = CashService();
  final _finance = FinanceService();
  final _subs = <StreamSubscription<Object?>>[];
  StreamSubscription<List<KassaLogEntry>>? _logSub;

  Map<String, CashBalance>? _balances;
  List<Handover> _pending = const [];
  Map<String, Employee> _employees = const {};
  KassaBalance? _kassa;
  List<AdvanceRequest> _advances = const [];
  List<Expense> _pendingExpenses = const [];
  List<KassaLogEntry>? _log;
  PeriodSelection _period = PeriodSelection.today();

  late final _actions = CashActions(
    adminId: widget.currentUserId,
    adminName: widget.currentUserName,
  );

  late final _fin = FinanceActions(
    adminId: widget.currentUserId,
    adminName: widget.currentUserName,
    service: _finance,
  );

  void Function(T) _set<T>(void Function(T v) apply) => (T v) {
        if (mounted) setState(() => apply(v));
      };

  @override
  void initState() {
    super.initState();
    _subs
      ..add(_cash.streamBalances().listen(_set((v) => _balances = v),
          onError: (_) {}))
      ..add(_cash.streamPending().listen(_set((v) => _pending = v),
          onError: (_) {}))
      ..add(_finance.streamKassa().listen(_set((v) => _kassa = v),
          onError: (_) {}))
      ..add(_finance
          .streamPendingRequests()
          .listen(_set((v) => _advances = v), onError: (_) {}))
      ..add(ExpenseService()
          .streamPending()
          .listen(_set((v) => _pendingExpenses = v), onError: (_) {}))
      ..add(EmployeeService().streamEmployees().listen(
            _set((v) => _employees = {for (final e in v) e.id: e}),
            onError: (_) {},
          ));
    _listenLog();
  }

  void _listenLog() {
    _logSub?.cancel();
    _log = null;
    _logSub = _finance
        .streamLog(_period.start, _period.end)
        .listen(_set((v) => _log = v), onError: (_) {});
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    _logSub?.cancel();
    super.dispose();
  }

  String _nameOf(CashBalance balance) {
    final employee = _employees[balance.employeeId];
    if (employee != null && employee.fullName.isNotEmpty) {
      return employee.fullName;
    }
    return balance.name.isEmpty ? 'Xodim' : balance.name;
  }

  void _openExpenses() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ExpensesScreen(
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final balances = _balances;
    final withMoney = (balances?.values ?? const <CashBalance>[])
        .where((b) => b.hasMoneyInHand)
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    final handCash = withMoney.fold<double>(0, (s, b) => s + b.cash);
    final handCard = withMoney.fold<double>(0, (s, b) => s + b.card);
    final requests = _advances.length + _pending.length;
    DesktopNav.instance.setBadge('cash', requests);

    return Scaffold(
      appBar: AppBar(
        title: Text('Kassa · ${Workspace.instance.branchName}'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Amallar',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) {
              if (v == 'income') _fin.addIncome(context);
              if (v == 'reset' && _kassa != null) {
                _fin.resetKassa(context, _kassa!);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'income',
                child: ListTile(
                  leading: Icon(Icons.add_card_rounded),
                  title: Text('Kassaga kirim qo\'shish'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'reset',
                child: ListTile(
                  leading: Icon(Icons.restart_alt_rounded),
                  title: Text('Kassani 0 ga tushirish'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: balances == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(
                  16, 8, 16, 24 + MediaQuery.of(context).padding.bottom),
              children: [
                _KassaHero(
                  kassa: _kassa,
                  inHand: handCash + handCard,
                  onLongPress: _kassa == null
                      ? null
                      : () => _fin.resetKassa(context, _kassa!),
                ),
                if (requests > 0 || _pendingExpenses.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  SectionTitle(
                    title: 'So\'rovlar',
                    subtitle: '${requests + _pendingExpenses.length} ta '
                        'tasdiq kutmoqda',
                  ),
                  for (final r in _advances) ...[
                    AdvanceRequestCard(
                      request: r,
                      onApprove: () =>
                          _fin.approveAdvance(context, r, kassa: _kassa),
                      onReject: () => _fin.rejectAdvance(context, r),
                    ),
                    const SizedBox(height: 10),
                  ],
                  for (final h in _pending) ...[
                    HandoverRequestCard(
                      handover: h,
                      onConfirm: () => _actions.confirm(context, h),
                      onReject: () => _actions.reject(context, h),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_pendingExpenses.isNotEmpty)
                    NavGroup(children: [
                      NavRow(
                        icon: Icons.receipt_long_rounded,
                        color: AppColors.danger,
                        title: '${_pendingExpenses.length} ta chiqim '
                            'tasdiq kutmoqda',
                        subtitle: 'Jami ${fmtSom(_pendingExpenses.fold<double>(0, (s, e) => s + e.amount))}',
                        onTap: _openExpenses,
                      ),
                    ]),
                ],
                const SizedBox(height: 22),
                SectionTitle(
                  title: 'Xodimlar qo\'lida',
                  subtitle: withMoney.isEmpty
                      ? null
                      : 'naqd ${formatAmount(handCash)} · karta '
                          '${formatAmount(handCard)}',
                ),
                if (withMoney.isEmpty)
                  const DashEmpty(
                    icon: Icons.check_circle_outline_rounded,
                    text: 'Hamma pul kassaga topshirilgan.',
                  )
                else
                  ResponsiveCards(
                    minCardWidth: 340,
                    maxColumns: 2,
                    children: [
                      for (final b in withMoney)
                        _BalanceCard(
                          name: _nameOf(b),
                          balance: b,
                          requested:
                              _pending.any((h) => h.employeeId == b.employeeId),
                          onReceive: () => _actions.receive(
                            context,
                            balance: b,
                            employeeName: _nameOf(b),
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 22),
                const SectionTitle(title: 'Kassa tarixi'),
                PeriodPickerBar(
                  selection: _period,
                  onChanged: (p) => setState(() {
                    _period = p;
                    _listenLog();
                  }),
                ),
                const SizedBox(height: 12),
                ..._history(),
              ],
            ),
    );
  }

  List<Widget> _history() {
    final log = _log;
    if (log == null) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 30),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (log.isEmpty) {
      return const [
        DashEmpty(
          icon: Icons.history_rounded,
          text: 'Bu davrda kassada harakat bo\'lmagan.',
        ),
      ];
    }
    final income = log
        .where((e) => e.total > 0)
        .fold<double>(0, (s, e) => s + e.total);
    final outcome = log
        .where((e) => e.total < 0)
        .fold<double>(0, (s, e) => s + e.total);
    return [
      Row(
        children: [
          Expanded(
            child: _FlowTile(
              label: 'Kirdi',
              value: income,
              color: AppColors.success,
              icon: Icons.south_west_rounded,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _FlowTile(
              label: 'Chiqdi',
              value: -outcome,
              color: AppColors.danger,
              icon: Icons.north_east_rounded,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      AppCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (var i = 0; i < log.length; i++) ...[
              if (i > 0)
                Divider(height: 1, indent: 64, color: context.colorBorder),
              KassaLogTile(entry: log[i]),
            ],
          ],
        ),
      ),
    ];
  }
}

/// Asosiy kassa paneli.
class _KassaHero extends StatelessWidget {
  const _KassaHero({
    required this.kassa,
    required this.inHand,
    required this.onLongPress,
  });

  final KassaBalance? kassa;
  final double inHand;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final k = kassa;
    return GestureDetector(
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: AppColors.heroGradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.account_balance_rounded,
                    size: 17, color: AppColors.brandLime),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Asosiy kassa',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: Colors.white70),
                  ),
                ),
                const Icon(Icons.touch_app_outlined,
                    size: 16, color: Colors.white54),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                k == null ? '…' : fmtSom(k.total),
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 32,
                ),
              ),
            ),
            const SizedBox(height: 12),
            CashSplit(cash: k?.cash ?? 0, card: k?.card ?? 0, onDark: true),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.back_hand_rounded,
                      size: 16, color: Colors.white70),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Xodimlar qo\'lida (hali topshirilmagan)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: Colors.white70),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    fmtSom(inHand),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Summani bosib turing - kassani 0 ga tushirish',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: Colors.white60, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _FlowTile extends StatelessWidget {
  const _FlowTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final double value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      radius: 16,
      child: Row(
        children: [
          IconBubble(icon: icon, color: color, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodySmall),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    fmtSom(value),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Kassa tarixidagi bitta harakat.
class KassaLogTile extends StatelessWidget {
  const KassaLogTile({super.key, required this.entry});

  final KassaLogEntry entry;

  static IconData iconOf(KassaLogType type) => switch (type) {
        KassaLogType.handover => Icons.move_down_rounded,
        KassaLogType.payment => Icons.point_of_sale_rounded,
        KassaLogType.income => Icons.add_card_rounded,
        KassaLogType.expense => Icons.receipt_long_rounded,
        KassaLogType.refund => Icons.undo_rounded,
        KassaLogType.advance => Icons.volunteer_activism_rounded,
        KassaLogType.salary => Icons.workspace_premium_rounded,
        KassaLogType.reset => Icons.restart_alt_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final incoming = entry.total >= 0;
    final color = incoming ? AppColors.success : AppColors.danger;
    final at = DateTime.fromMillisecondsSinceEpoch(entry.at);
    final title = [
      entry.type.label,
      if (entry.employeeName.isNotEmpty) entry.employeeName,
    ].join(' · ');
    final details = [
      if (entry.note.isNotEmpty) entry.note,
      [
        timeLabel(at),
        if (!isSameDay(at, DateTime.now())) dayLabel(at),
        if (entry.byName.isNotEmpty) entry.byName,
      ].join(' · '),
    ];
    final split = [
      if (entry.cash != 0) 'naqd',
      if (entry.card != 0) 'karta',
    ].join(' + ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(iconOf(entry.type), size: 19, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                for (final d in details)
                  Text(
                    d,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${incoming ? '+' : '−'}${formatAmount(entry.total.abs())}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
              if (split.isNotEmpty)
                Text(split, style: theme.textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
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
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InitialsAvatar(name: name, size: 38),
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
                      requested
                          ? 'Topshirish so\'rovini yubordi'
                          : 'Jami ${fmtSom(balance.total)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: requested ? AppColors.warning : null,
                        fontWeight: requested ? FontWeight.w700 : null,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: onReceive,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Qabul qilish'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          CashSplit(cash: balance.cash, card: balance.card),
        ],
      ),
    );
  }
}
