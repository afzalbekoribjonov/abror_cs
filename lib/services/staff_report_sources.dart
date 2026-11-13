import '../models/cash.dart';
import '../models/employee.dart';
import '../models/order.dart';
import '../models/payroll.dart';
import '../models/product.dart';
import 'cash_service.dart';
import 'employee_service.dart';
import 'order_service.dart';
import 'payroll_service.dart';
import 'product_service.dart';

/// "Xodimlar faoliyati" sahifalari ma'lumot oladigan oqimlar.
///
/// Standart holatda - joriy filialning Firebase ma'lumotlari. Sinovlarda
/// va oldindan ko'rishda tayyor ma'lumot beradigan voris bilan
/// almashtiriladi - sahifa kodi o'zgarmaydi.
class StaffReportSources {
  const StaffReportSources();

  /// Tanlangan davrga tegishli buyurtmalar: faol buyurtmalar + shu davrda
  /// yaratilgan, topshirilgan yoki pul to'langanlari. Butun baza hech
  /// qachon yuklanmaydi.
  Stream<List<Order>> periodOrders(DateTime start, DateTime end) =>
      OrderService().streamPeriodOrders(start, end);

  /// Faqat shu davrda YARATILGAN buyurtmalar - dispetcherlar uchun.
  Stream<List<Order>> createdOrders(DateTime start, DateTime end) =>
      OrderService().streamCreatedBetween(start, end);

  Stream<List<Employee>> employees() => EmployeeService().streamEmployees();

  Stream<Payroll> payroll() => PayrollService().stream();

  Stream<List<Product>> products() => ProductService().streamProducts();

  /// Xodimlarning hozir qo'lidagi (kassaga topshirilmagan) puli.
  Stream<Map<String, CashBalance>> balances() => CashService().streamBalances();

  /// Xatodan keyin qayta ulanish.
  void retry() => OrderService().retryAllOrders();
}
