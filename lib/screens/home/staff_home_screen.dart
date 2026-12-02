import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/finance.dart';
import '../../models/order.dart';
import '../../models/payroll.dart';
import '../../models/staff_access.dart';
import '../../models/staff_permission.dart';
import '../../models/work_section.dart';
import '../../services/finance_service.dart';
import '../../services/order_service.dart';
import '../../services/payroll_service.dart';
import '../../services/workspace.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../utils/salary_math.dart';
import '../../utils/sales_stats.dart' show volumeLine;
import '../../utils/wash_stats.dart' show WorkLogEntry, WorkStage;
import '../../widgets/employee_app_bar_title.dart';
import '../../widgets/metric_list.dart';
import '../../widgets/money_form_sheet.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/section_menu_action.dart';
import '../../widgets/ui_kit.dart';
import '../activity/delivery_orders_screen.dart';
import '../cash/my_cash_card.dart';
import '../salary/employee_salary_screen.dart';
import '../salary/salary_widgets.dart';
import '../work/work_log_list_screen.dart';

/// Xodimning bosh sahifasi ("Asosiy").
///
/// Kalendar bo'yicha o'zi nima qilgani (yuvdi, qadoqladi, qabul qildi,
/// olib keldi, yetkazdi), qo'lidagi pul va kassaga topshirish, daromadi
/// (ishbay, oylik holati, qarz) va avans so'rash. Ko'rinadigan bloklar
/// xodimning bo'limlari va vakolatlariga qarab tanlanadi.
class StaffHomeScreen extends StatefulWidget {
  const StaffHomeScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  State<StaffHomeScreen> createState() => _StaffHomeScreenState();
}

class _StaffHomeScreenState extends State<StaffHomeScreen> {
  final _finance = FinanceService();
  final _orderService = OrderService();

  PeriodSelection _selection = PeriodSelection.today();
  late Stream<List<Order>> _ordersStream = _buildOrders();

  Payroll? _payroll;
  FixedSalary? _fixed;
  EmployeeMonth? _monthData;
  EmployeeMonth? _prevData;
  List<AdvanceRequest> _requests = const [];
  bool _requesting = false;

  final _subs = <StreamSubscription<Object?>>[];

  /// Daromad bloki doim JORIY oy bo'yicha.
  final DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  String get _me => widget.currentUserId;

  Stream<List<Order>> _buildOrders() => _selection.isMonth
      // Oy tanlansa - omborxonadagilar ham (ishbay to'liq bo'lishi uchun).
      ? _orderService.streamPayrollOrders(_selection.start, _selection.end)
      : _orderService.streamPeriodOrders(_selection.start, _selection.end);

  @override
  void initState() {
    super.initState();
    final prev = DateTime(_month.year, _month.month - 1);
    _subs.addAll([
      PayrollService().stream().listen(
            (v) => setState(() => _payroll = v),
            onError: (_) {},
          ),
      _finance.streamFixedOf(_me).listen(
            (v) => setState(() => _fixed = v),
            onError: (_) {},
          ),
      _finance.streamEmployeeMonth(_me, _month).listen(
            (v) => setState(() => _monthData = v),
            onError: (_) {},
          ),
      _finance.streamEmployeeMonth(_me, prev).listen(
            (v) => setState(() => _prevData = v),
            onError: (_) {},
          ),
      _finance.streamRequestsOf(_me, limit: 5).listen(
            (v) => setState(() => _requests = v),
            onError: (_) {},
          ),
    ]);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  void _setSelection(PeriodSelection s) {
    if (s == _selection) return;
    setState(() {
      _selection = s;
      _ordersStream = _buildOrders();
    });
  }

  void _retry() => setState(() {
        _orderService.retryAllOrders();
        _ordersStream = _buildOrders();
      });

  void _push(WidgetBuilder builder) =>
      Navigator.of(context).push(MaterialPageRoute(builder: builder));

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  bool get _handlesMoney =>
      widget.access.has(WorkSection.yetgazma) ||
      widget.access.can(StaffPermission.debtors);

  String get _firstName {
    final parts = widget.currentUserName.trim().split(RegExp(r'\s+'));
    return parts.isEmpty || parts.first.isEmpty ? 'xodim' : parts.first;
  }

  // ---------------------------------------------------------------------
  // Avans
  // ---------------------------------------------------------------------

  Future<void> _requestAdvance() async {
    final result = await showMoneyFormSheet(
      context,
      title: 'Avans so\'rash',
      subtitle: 'Boshqaruvchi tasdiqlagach beriladi',
      confirmLabel: 'So\'rov yuborish',
      icon: Icons.volunteer_activism_rounded,
      color: AppColors.statusPickup,
      noteLabel: 'Sabab',
      noteHint: 'masalan: oilaviy xarajat',
      noteRequired: true,
      warning: 'Berilgan avans oyligingizdan ushlab qolinadi.',
    );
    if (result == null || !mounted) return;
    setState(() => _requesting = true);
    try {
      await _finance.requestAdvance(
        employeeId: _me,
        employeeName: widget.currentUserName,
        amount: result.amount,
        note: result.note,
      );
      if (mounted) {
        _toast('So\'rov yuborildi. Boshqaruvchi javobini shu yerda ko\'rasiz.');
      }
    } catch (_) {
      if (mounted) _toast('Yuborib bo\'lmadi. Qayta urining.');
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  Future<void> _cancelRequest(AdvanceRequest r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('So\'rovni bekor qilish'),
        content: Text('${fmtSom(r.amount)} avans so\'rovi qaytarib olinadi.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Yo\'q'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Bekor qilish'),
          ),
        ],
      ),
    );
    if (ok == true) await _finance.cancelRequest(r);
  }

  // ---------------------------------------------------------------------
  // Ko'rinish
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: EmployeeAppBarTitle(
          title: 'Asosiy',
          employeeName: widget.currentUserName,
          access: widget.access,
          icon: Icons.space_dashboard_rounded,
        ),
        actions: [
          SectionMenuAction(
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
          ),
        ],
      ),
      body: StreamBuilder<List<Order>>(
        stream: _ordersStream,
        builder: (context, snapshot) {
          final bottom = MediaQuery.of(context).padding.bottom;
          final orders = snapshot.data;
          final activity = orders == null || _payroll == null
              ? null
              : myActivityOf(
                  orders: orders,
                  employeeId: _me,
                  payroll: _payroll!,
                  start: _selection.start,
                  end: _selection.end,
                );
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 28 + bottom),
            children: [
              _hero(),
              const SizedBox(height: 18),
              if (snapshot.hasError)
                AppCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Faoliyatni yuklab bo\'lmadi',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      TextButton(
                        onPressed: _retry,
                        child: const Text('Qayta urinish'),
                      ),
                    ],
                  ),
                )
              else
                _activityCard(activity),
              if (_handlesMoney) ...[
                const SizedBox(height: 22),
                const SectionTitle(title: 'Qo\'limdagi pul'),
                MyCashCard(
                  employeeId: _me,
                  employeeName: widget.currentUserName,
                ),
              ],
              const SizedBox(height: 22),
              _incomeCard(activity),
              const SizedBox(height: 14),
              _advanceCard(),
            ],
          );
        },
      ),
    );
  }

  Widget _hero() {
    final theme = Theme.of(context);
    final branch = Workspace.instance.branchName;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppColors.heroGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Assalomu alaykum, $_firstName!',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            [
              dayWithWeekdayLabel(DateTime.now()),
              if (branch.isNotEmpty) branch,
            ].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white.withValues(alpha: 0.85),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          PeriodPickerBar(
            selection: _selection,
            onChanged: _setSelection,
            onDark: true,
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------ mening faoliyatim

  Widget _activityCard(MyActivity? a) {
    final title =
        _selection.isToday ? 'Mening bugungi faoliyatim' : 'Mening faoliyatim';
    final subtitle = _selection.fullLabel;
    if (a == null) {
      return MetricListCard(
        title: title,
        subtitle: subtitle,
        icon: Icons.person_rounded,
        color: AppColors.primary,
        rows: const [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 22),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ),
          ),
        ],
      );
    }
    final access = widget.access;
    final label = _selection.title;
    final rows = <Widget>[
      if (access.has(WorkSection.yuvish) || a.washLog.isNotEmpty)
        MetricRow(
          icon: Icons.local_laundry_service_rounded,
          color: AppColors.statusWashing,
          label: 'Yuvdim',
          value: volumeLine(a.washed, empty: '0'),
          caption: a.washLog.isEmpty ? null : '${a.washLog.length} xizmat',
          onTap: a.washLog.isEmpty
              ? null
              : () =>
                  _openLog('$label yuvganlarim', a.washLog, WorkStage.yuvildi),
        ),
      if (access.has(WorkSection.qadoqlash) || a.packLog.isNotEmpty)
        MetricRow(
          icon: Icons.inventory_2_rounded,
          color: AppColors.statusReadyDelivery,
          label: 'Qadoqladim',
          value: volumeLine(a.packed, empty: '0'),
          caption: a.packLog.isEmpty ? null : '${a.packLog.length} xizmat',
          onTap: a.packLog.isEmpty
              ? null
              : () => _openLog(
                  '$label qadoqlaganlarim', a.packLog, WorkStage.qadoqlandi),
        ),
      if (access.has(WorkSection.yangi) || a.created.isNotEmpty)
        MetricRow(
          icon: Icons.add_task_rounded,
          color: AppColors.primary,
          label: 'Zakaz yaratdim',
          value: '${a.created.length} ta',
          onTap: a.created.isEmpty
              ? null
              : () => _openOrders('$label qabul qilganlarim', a.created),
        ),
      if (access.has(WorkSection.yetgazma) || a.pickedUp.isNotEmpty)
        MetricRow(
          icon: Icons.move_to_inbox_rounded,
          color: AppColors.statusPickup,
          label: 'Olib keldim',
          value: '${a.pickedUp.length} ta',
          valueCaption: a.pickedUp.isEmpty ? null : fmtSom(a.pickedUpTotal),
          onTap: a.pickedUp.isEmpty
              ? null
              : () => _openOrders('$label olib kelganlarim', a.pickedUp),
        ),
      if (access.has(WorkSection.yetgazma) || a.delivered.isNotEmpty)
        MetricRow(
          icon: Icons.local_shipping_rounded,
          color: AppColors.statusDelivered,
          label: 'Yetgazdim',
          value: '${a.delivered.length} ta',
          valueCaption: a.delivered.isEmpty ? null : fmtSom(a.deliveredTotal),
          onTap: a.delivered.isEmpty
              ? null
              : () => _openOrders('$label yetkazganlarim', a.delivered),
        ),
    ];
    final ish = a.ishbay;
    final parts = [
      if (ish.wash > 0) 'yuvish ${formatAmount(ish.wash)}',
      if (ish.pack > 0) 'qadoqlash ${formatAmount(ish.pack)}',
      if (ish.delivery > 0) 'yetkazish ${formatAmount(ish.delivery)}',
    ];
    return MetricListCard(
      title: title,
      subtitle: subtitle,
      icon: Icons.person_rounded,
      color: AppColors.primary,
      rows: rows,
      emptyText: 'Sizga hali ish bo\'limi biriktirilmagan',
      total: _payroll?.isConfigured == true
          ? MetricTotalRow(
              label: 'Ishbay',
              value: fmtSom(ish.total),
              color: AppColors.success,
              caption: parts.isEmpty ? null : parts.join(' · '),
            )
          : null,
    );
  }

  void _openLog(String title, List<WorkLogEntry> entries, WorkStage stage) =>
      _push((_) => WorkLogListScreen(
            title: title,
            entries: entries,
            stage: stage,
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
          ));

  void _openOrders(String title, List<Order> orders) =>
      _push((_) => DeliveryOrdersScreen(
            title: title,
            orders: orders,
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
          ));

  // --------------------------------------------------------------- daromadim

  void _openIncome() => _push((_) => EmployeeSalaryScreen(
        employeeId: _me,
        employeeName: widget.currentUserName,
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
        readOnly: true,
      ));

  Widget _incomeCard(MyActivity? a) {
    final data = _monthData;
    final prev = _prevData;
    final fixed = _fixed;
    final now = DateTime.now();
    if (data == null || prev == null || fixed == null) {
      return MetricListCard(
        title: 'Daromadim',
        subtitle: monthLabel(_month),
        icon: Icons.account_balance_wallet_rounded,
        color: AppColors.success,
        rows: const [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 22),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ),
          ),
        ],
      );
    }
    // Joriy oy tanlangan bo'lsa - oyning to'liq ishbayi shu yerda bor va
    // qoldiq aniq hisoblanadi. Aks holda oy hisobi "Batafsil" sahifasida.
    final fullMonth = a != null &&
        _selection.isMonth &&
        _selection.month.year == _month.year &&
        _selection.month.month == _month.month;
    final summary = fullMonth
        ? salarySummaryFor(
            month: _month,
            data: data,
            previous: prev,
            fixed: fixed,
            ishbay: a.ishbay,
            now: now,
          )
        : summaryFromClose(_month, data, now);
    final carry = data.close?.carryIn ?? carryFrom(prev);
    final fixedAmount = data.close?.fixed ?? fixed.forMonth(_month);
    final bonus =
        data.sumOf(SalaryEntryType.bonus) + data.sumOf(SalaryEntryType.reward);
    final fine = data.sumOf(SalaryEntryType.fine);
    final advances = data.sumOf(SalaryEntryType.advance);
    final payouts = data.sumOf(SalaryEntryType.salary);
    final prevMonth = DateTime(_month.year, _month.month - 1);
    final prevSummary = summaryFromClose(prevMonth, prev, now);

    final rows = <Widget>[
      if (a != null && !fullMonth && _payroll?.isConfigured == true)
        MetricRow(
          icon: Icons.handyman_rounded,
          color: AppColors.success,
          label: '${_selection.title} ishbay',
          value: fmtSom(a.ishbay.total),
        ),
      MetricSubheader(monthLabel(_month)),
      if (fixedAmount > 0)
        MetricRow(
          icon: Icons.event_repeat_rounded,
          label: 'Qat\'iy oylik',
          value: fmtSom(fixedAmount),
        ),
      if (summary != null)
        MetricRow(
          icon: Icons.handyman_rounded,
          color: AppColors.success,
          label: 'Ishbay (oy)',
          value: fmtSom(summary.ishbay.total),
        ),
      if (bonus > 0)
        MetricRow(
          icon: salaryEntryIcon(SalaryEntryType.bonus),
          color: AppColors.success,
          label: 'Bonus va mukofot',
          value: '+${fmtSom(bonus)}',
          valueColor: AppColors.success,
        ),
      if (fine > 0)
        MetricRow(
          icon: salaryEntryIcon(SalaryEntryType.fine),
          color: AppColors.danger,
          label: 'Jarima',
          value: '−${fmtSom(fine)}',
          valueColor: AppColors.danger,
        ),
      if (carry.abs() >= 1)
        MetricRow(
          icon: Icons.history_rounded,
          color: carry > 0 ? AppColors.success : AppColors.danger,
          label: carry > 0 ? 'O\'tgan oydan qoldiq' : 'O\'tgan oydan qarz',
          value: carry > 0 ? '+${fmtSom(carry)}' : '−${fmtSom(-carry)}',
          valueColor: carry > 0 ? AppColors.success : AppColors.danger,
        ),
      if (advances > 0)
        MetricRow(
          icon: salaryEntryIcon(SalaryEntryType.advance),
          color: salaryEntryColor(SalaryEntryType.advance),
          label: 'Avans olindi',
          value: '−${fmtSom(advances)}',
        ),
      if (payouts > 0)
        MetricRow(
          icon: salaryEntryIcon(SalaryEntryType.salary),
          color: salaryEntryColor(SalaryEntryType.salary),
          label: 'Oylik olindi',
          value: '−${fmtSom(payouts)}',
        ),
      MetricRow(
        icon: Icons.calendar_month_rounded,
        color: prevSummary == null
            ? AppColors.statusWarehouse
            : salaryStatusColor(prevSummary.status),
        label: monthLabel(prevMonth),
        value: prevSummary == null
            ? (prev.entries.isEmpty ? '—' : 'Yopilmagan')
            : prevSummary.status.label,
        valueColor: prevSummary == null
            ? context.colorTextSecondary
            : salaryStatusColor(prevSummary.status),
      ),
    ];

    final bal = summary == null ? null : balanceLabel(summary);
    return MetricListCard(
      title: 'Daromadim',
      subtitle: fullMonth || summary != null
          ? 'Joriy oy hisobi'
          : 'Oy bo\'yicha to\'liq hisob - "Batafsil"da',
      icon: Icons.account_balance_wallet_rounded,
      color: AppColors.success,
      onTap: _openIncome,
      trailing:
          summary == null ? null : SalaryStatusPill(status: summary.status),
      rows: rows,
      total: summary == null
          ? null
          : MetricTotalRow(
              label: bal!.label,
              value: fmtSom(summary.balance.abs()),
              color: bal.color,
            ),
      footer: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: TextButton.icon(
          onPressed: _openIncome,
          icon: const Icon(Icons.receipt_long_rounded, size: 18),
          label: const Text('Batafsil hisob va oylar tarixi'),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ avans

  Widget _advanceCard() {
    final theme = Theme.of(context);
    AdvanceRequest? pending;
    for (final r in _requests) {
      if (r.isPending) {
        pending = r;
        break;
      }
    }
    final recent = _requests
        .where((r) =>
            !r.isPending &&
            r.decidedAt != null &&
            DateTime.now()
                    .difference(
                        DateTime.fromMillisecondsSinceEpoch(r.decidedAt!))
                    .inDays <
                7)
        .take(2)
        .toList();

    if (pending != null) {
      final p = pending;
      return AppCard(
        color: AppColors.warning.withValues(alpha: 0.07),
        borderColor: AppColors.warning.withValues(alpha: 0.45),
        child: Row(
          children: [
            const IconBubble(
              icon: Icons.hourglass_top_rounded,
              color: AppColors.warning,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Avans so\'rovi · ${fmtSom(p.amount)}',
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    'Boshqaruvchi javobini kutmoqda'
                    '${p.note.isEmpty ? '' : ' · ${p.note}'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _cancelRequest(p),
              child: const Text('Bekor qilish'),
            ),
          ],
        ),
      );
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBubble(
                icon: salaryEntryIcon(SalaryEntryType.advance),
                color: salaryEntryColor(SalaryEntryType.advance),
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Avans', style: theme.textTheme.titleSmall),
                    Text(
                      'Kerak bo\'lsa summani va sababini yozib so\'rang',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: _requesting ? null : _requestAdvance,
                child: const Text('So\'rash'),
              ),
            ],
          ),
          for (final r in recent) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  r.status == RequestStatus.approved
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
                  size: 18,
                  color: r.status == RequestStatus.approved
                      ? AppColors.success
                      : AppColors.danger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    r.status == RequestStatus.approved
                        ? 'Avans berildi: ${fmtSom(r.approvedAmount > 0 ? r.approvedAmount : r.amount)}'
                        : 'Avans rad etildi: ${fmtSom(r.amount)}'
                            '${r.decisionNote.isEmpty ? '' : ' · ${r.decisionNote}'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: context.colorTextPrimary),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
