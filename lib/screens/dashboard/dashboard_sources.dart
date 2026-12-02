import '../../models/cash.dart';
import '../../models/employee.dart';
import '../../models/expense.dart';
import '../../models/finance.dart';
import '../../models/order.dart';
import '../../services/cash_service.dart';
import '../../services/employee_service.dart';
import '../../services/expense_service.dart';
import '../../services/finance_service.dart';
import '../../services/order_service.dart';

/// Bosh sahifa ma'lumot manbalari.
///
/// Ekran ma'lumotni qayerdan olishini bilmaydi - shu sabab uni namuna
/// ma'lumot bilan ham chizish mumkin (qarang: tool/dashboard_preview_test).
abstract class DashboardSources {
  /// Kundalik ish oqimi - ro'yxatlar shu umumiy, keshlangan oqimdan.
  Stream<List<Order>> workday();

  /// Tanlangan kunga tegishli buyurtmalar (faol + o'sha kuni yaratilgan,
  /// topshirilgan yoki pul to'langan).
  Stream<List<Order>> dayOrders(DateTime start, DateTime end);

  Stream<List<Expense>> expenses(DateTime start, DateTime end);
  Stream<List<Employee>> employees();
  Stream<Map<String, CashBalance>> balances();
  Stream<List<Handover>> pending();
  Stream<List<Order>> warehouse();
  Stream<List<Order>> debts();

  /// Asosiy kassa.
  Stream<KassaBalance> kassa();

  /// Tasdiq kutayotgan avans so'rovlari.
  Stream<List<AdvanceRequest>> advanceRequests();

  /// Xodimlar yozgan, tasdiq kutayotgan chiqimlar.
  Stream<List<Expense>> pendingExpenses();

  /// Boshqa filialning shu davrdagi buyurtmalari - filiallarni
  /// solishtirish uchun.
  Stream<List<Order>> branchOrders(
      String branchId, DateTime start, DateTime end);
}

/// Haqiqiy manba - joriy filialning Firebase ma'lumotlari.
class FirebaseDashboardSources implements DashboardSources {
  FirebaseDashboardSources();

  late final _orders = OrderService();
  late final _cash = CashService();

  @override
  Stream<List<Order>> workday() => _orders.streamWorkdayOrders();

  @override
  Stream<List<Order>> dayOrders(DateTime start, DateTime end) =>
      _orders.streamPeriodOrders(start, end);

  @override
  Stream<List<Expense>> expenses(DateTime start, DateTime end) =>
      ExpenseService().streamExpensesBetween(start, end);

  @override
  Stream<List<Employee>> employees() => EmployeeService().streamEmployees();

  @override
  Stream<Map<String, CashBalance>> balances() => _cash.streamBalances();

  @override
  Stream<List<Handover>> pending() => _cash.streamPending();

  @override
  Stream<List<Order>> warehouse() => _orders.streamWarehouseOrders();

  @override
  Stream<List<Order>> debts() => _orders.streamOpenDebts();

  late final _finance = FinanceService();

  @override
  Stream<KassaBalance> kassa() => _finance.streamKassa();

  @override
  Stream<List<AdvanceRequest>> advanceRequests() =>
      _finance.streamPendingRequests();

  @override
  Stream<List<Expense>> pendingExpenses() => ExpenseService().streamPending();

  @override
  Stream<List<Order>> branchOrders(
          String branchId, DateTime start, DateTime end) =>
      OrderService(branchId: branchId).streamPeriodOrders(start, end);
}
