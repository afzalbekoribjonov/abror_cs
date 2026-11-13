import 'package:flutter/material.dart';

import '../../models/cash.dart';
import '../../models/employee.dart';
import '../../models/order.dart';
import '../../models/payroll.dart';
import '../../services/staff_report_sources.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/stream_error_view.dart';

/// Hisobot sahifasi uchun tayyor ma'lumotlar.
class StaffReportData {
  const StaffReportData({
    required this.orders,
    required this.employees,
    required this.payroll,
    required this.balances,
  });

  final List<Order> orders;
  final List<Employee> employees;
  final Payroll payroll;

  /// Xodimlarning hozir qo'lidagi puli (kassaga topshirilmagan).
  final Map<String, CashBalance> balances;
}

/// Hisobot uchun buyurtmalar qaysi kesimda so'ralishi.
enum StaffOrdersScope {
  /// Faol + davrda yaratilgan/topshirilgan/to'langan (yuvish, qadoqlash,
  /// dastavchilar).
  period,

  /// Faqat davrda yaratilgan (dispetcherlar).
  created,
}

/// "Xodimlar faoliyati" sahifalarining umumiy karkasi: davr paneli,
/// ma'lumot oqimlari, yuklanish va xato holatlari.
///
/// Xodimlar, maosh va kassa - kichik tugunlar, bir marta ochiladi.
/// Buyurtmalar esa faqat davr o'zgarganda qayta so'raladi.
class StaffReportPage extends StatefulWidget {
  const StaffReportPage({
    super.key,
    required this.title,
    required this.builder,
    this.scope = StaffOrdersScope.period,
    this.actions = const [],
    this.sources = const StaffReportSources(),
    this.initial,
    this.withMoney = true,
  });

  final String title;

  /// Maosh va kassa (qo'ldagi pul) ham kerakmi. Dispetcherlar sahifasiga
  /// kerak emas - ortiqcha tugunlar ochilmaydi.
  final bool withMoney;
  final StaffOrdersScope scope;
  final List<Widget> actions;

  /// Ma'lumot manbai (standart - Firebase).
  final StaffReportSources sources;

  /// Boshlang'ich davr (standart - bugun).
  final PeriodSelection? initial;

  /// Davr paneli ostidagi kontent.
  final List<Widget> Function(
    BuildContext context,
    PeriodSelection selection,
    StaffReportData data,
  ) builder;

  @override
  State<StaffReportPage> createState() => _StaffReportPageState();
}

class _StaffReportPageState extends State<StaffReportPage> {
  late PeriodSelection _selection = widget.initial ?? PeriodSelection.today();
  late Stream<List<Order>> _ordersStream = _buildStream();
  late Stream<List<Employee>> _employeesStream = widget.sources.employees();
  late Stream<Payroll> _payrollStream = _buildPayroll();
  late Stream<Map<String, CashBalance>> _balancesStream = _buildBalances();

  Stream<Payroll> _buildPayroll() => widget.withMoney
      ? widget.sources.payroll()
      : Stream<Payroll>.value(Payroll.empty);

  Stream<Map<String, CashBalance>> _buildBalances() => widget.withMoney
      ? widget.sources.balances()
      : Stream<Map<String, CashBalance>>.value(const {});

  Stream<List<Order>> _buildStream() => switch (widget.scope) {
        StaffOrdersScope.period =>
          widget.sources.periodOrders(_selection.start, _selection.end),
        StaffOrdersScope.created =>
          widget.sources.createdOrders(_selection.start, _selection.end),
      };

  void _onPeriodChanged(PeriodSelection selection) {
    if (selection == _selection) return;
    setState(() {
      _selection = selection;
      _ordersStream = _buildStream();
    });
  }

  void _retry() => setState(() {
        widget.sources.retry();
        _ordersStream = _buildStream();
        _employeesStream = widget.sources.employees();
        _payrollStream = _buildPayroll();
        _balancesStream = _buildBalances();
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), actions: widget.actions),
      body: StreamBuilder<List<Order>>(
        stream: _ordersStream,
        builder: (context, orderSnap) {
          return StreamBuilder<List<Employee>>(
            stream: _employeesStream,
            builder: (context, empSnap) {
              return StreamBuilder<Payroll>(
                stream: _payrollStream,
                builder: (context, paySnap) {
                  return StreamBuilder<Map<String, CashBalance>>(
                    stream: _balancesStream,
                    builder: (context, cashSnap) {
                      final error =
                          orderSnap.error ?? empSnap.error ?? paySnap.error;
                      // To'rttala oqim kelmaguncha hisoblanmaydi - aks
                      // holda yarim ma'lumot bilan noto'g'ri raqam chiqib,
                      // keyin sakrab o'zgarardi. Kassa ma'lumoti bo'lmasa
                      // ham sahifa ochiladi (u faqat qo'shimcha).
                      final loading = !orderSnap.hasData ||
                          !empSnap.hasData ||
                          !paySnap.hasData ||
                          (!cashSnap.hasData && !cashSnap.hasError);

                      return ListView(
                        padding: EdgeInsets.fromLTRB(16, 12, 16,
                            24 + MediaQuery.of(context).padding.bottom),
                        children: [
                          PeriodPickerBar(
                            selection: _selection,
                            onChanged: _onPeriodChanged,
                          ),
                          const SizedBox(height: 14),
                          if (error != null)
                            SizedBox(
                              height: 360,
                              child: StreamErrorView(
                                  error: error, onRetry: _retry),
                            )
                          else if (loading)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 60),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else
                            ...widget.builder(
                              context,
                              _selection,
                              StaffReportData(
                                orders: orderSnap.data!,
                                employees: empSnap.data!,
                                payroll: paySnap.data!,
                                balances: cashSnap.data ?? const {},
                              ),
                            ),
                        ],
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
