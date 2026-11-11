import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/cash.dart';
import '../../models/employee.dart';
import '../../services/cash_service.dart';
import '../../services/employee_service.dart';
import '../../services/workspace.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../widgets/cash_widgets.dart';
import '../dashboard/dashboard_widgets.dart';
import 'cash_actions.dart';

/// Filial kassasi: xodimlar qo'lidagi pul, tasdiq kutayotgan
/// topshirishlar va oxirgi kunlar tarixi.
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
  final _service = CashService();
  final _subs = <StreamSubscription<Object?>>[];

  Map<String, CashBalance>? _balances;
  List<Handover> _pending = const [];
  List<Handover> _history = const [];
  Map<String, Employee> _employees = const {};

  /// Tarix necha kunlik ko'rsatiladi.
  static const _historyDays = 7;

  late final _actions = CashActions(
    adminId: widget.currentUserId,
    adminName: widget.currentUserName,
  );

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _subs
      ..add(_service.streamBalances().listen(
            (v) => setState(() => _balances = v),
            onError: (_) {},
          ))
      ..add(_service.streamPending().listen(
            (v) => setState(() => _pending = v),
            onError: (_) {},
          ))
      ..add(_service
          .streamHandoversBetween(
            startOfDay(now.subtract(const Duration(days: _historyDays - 1))),
            endOfDay(now),
          )
          .listen(
            (v) => setState(() => _history = v),
            onError: (_) {},
          ))
      ..add(EmployeeService().streamEmployees().listen(
            (v) => setState(() => _employees = {for (final e in v) e.id: e}),
            onError: (_) {},
          ));
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }

  String _nameOf(CashBalance balance) {
    final employee = _employees[balance.employeeId];
    if (employee != null && employee.fullName.isNotEmpty) {
      return employee.fullName;
    }
    return balance.name.isEmpty ? 'Xodim' : balance.name;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balances = _balances;
    final withMoney = (balances?.values ?? const <CashBalance>[])
        .where((b) => b.hasMoneyInHand)
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    final totalCash = withMoney.fold<double>(0, (s, b) => s + b.cash);
    final totalCard = withMoney.fold<double>(0, (s, b) => s + b.card);
    final history = _history.where((h) => !h.isPending).toList();

    return Scaffold(
      appBar: AppBar(title: Text('Kassa · ${Workspace.instance.branchName}')),
      body: balances == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(
                  16, 16, 16, 24 + MediaQuery.of(context).padding.bottom),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: AppColors.brandGradient,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Xodimlar qo\'lida - kassaga topshirilmagan',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: Colors.white70),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        fmtSom(totalCash + totalCard),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      CashSplit(cash: totalCash, card: totalCard, onDark: true),
                    ],
                  ),
                ),
                if (_pending.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  DashSection(
                    title: 'Tasdiq kutilmoqda',
                    subtitle: '${_pending.length} ta so\'rov',
                  ),
                  for (final h in _pending) ...[
                    HandoverRequestCard(
                      handover: h,
                      onConfirm: () => _actions.confirm(context, h),
                      onReject: () => _actions.reject(context, h),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
                const SizedBox(height: 22),
                const DashSection(
                  title: 'Xodimlar qo\'lida',
                ),
                if (withMoney.isEmpty)
                  const DashEmpty(
                    icon: Icons.check_circle_outline_rounded,
                    text: 'Hamma pul kassaga topshirilgan.',
                  )
                else
                  for (final b in withMoney) ...[
                    _BalanceCard(
                      name: _nameOf(b),
                      balance: b,
                      onReceive: () => _actions.receive(
                        context,
                        balance: b,
                        employeeName: _nameOf(b),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                const SizedBox(height: 22),
                const DashSection(
                  title: 'Tarix',
                  subtitle: 'Oxirgi $_historyDays kun',
                ),
                if (history.isEmpty)
                  const DashEmpty(
                    icon: Icons.history_rounded,
                    text: 'Bu davrda kassaga topshirish bo\'lmagan.',
                  )
                else
                  for (final h in history) ...[
                    HandoverTile(handover: h, showEmployee: true),
                    const SizedBox(height: 8),
                  ],
              ],
            ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.name,
    required this.balance,
    required this.onReceive,
  });

  final String name;
  final CashBalance balance;
  final VoidCallback onReceive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colorSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colorBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                child: Text(
                  name.isEmpty ? '?' : name[0].toUpperCase(),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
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
