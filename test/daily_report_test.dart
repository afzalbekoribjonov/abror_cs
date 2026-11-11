import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/employee.dart';
import 'package:gilam_yuvish/models/expense.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/receipt_settings.dart';
import 'package:gilam_yuvish/utils/daily_report.dart';
import 'package:gilam_yuvish/utils/daily_report_receipt.dart';
import 'package:gilam_yuvish/utils/receipt.dart';

final _day = DateTime(2026, 9, 25);
int _t(int hour, [int minute = 0]) =>
    DateTime(2026, 9, 25, hour, minute).millisecondsSinceEpoch;

Employee _employee(
        String id, String first, String last, List<String> sections) =>
    Employee.fromMap(id, {
      'firstName': first,
      'lastName': last,
      'sections': {for (final s in sections) s: true},
    });

Order _order(
  int id, {
  required String status,
  required String phone,
  String address = '',
  double total = 100000,
  double debt = 0,
  int? deliveredAt,
  int createdAt = 0,
  String createdBy = '',
  List<Map<String, Object?>> payments = const [],
  List<Map<String, Object?>> history = const [],
  List<Map<String, Object?>> items = const [],
}) =>
    Order.fromMap('$id', {
      'customerName': 'Mijoz $id',
      'customerPhone': phone,
      'address': address,
      'createdAt': createdAt == 0 ? _t(9) : createdAt,
      'createdBy': createdBy,
      'status': status,
      'totalPrice': total,
      'debtAmount': debt,
      if (deliveredAt != null) 'deliveredAt': deliveredAt,
      if (payments.isNotEmpty)
        'payments': {
          for (var i = 0; i < payments.length; i++) 'p$i': payments[i],
        },
      if (history.isNotEmpty)
        'history': {
          for (var i = 0; i < history.length; i++) 'h$i': history[i],
        },
      if (items.isNotEmpty)
        'items': {
          for (var i = 0; i < items.length; i++) '${i + 1}': items[i],
        },
    });

Map<String, Object?> _pay(double amount, String method, int at, String by) => {
      'amount': amount,
      'method': method,
      'at': at,
      'byEmployeeId': by,
      'byName': 'X',
      'kind': 'delivery',
    };

Map<String, Object?> _washed(String itemKey, String by, int at) => {
      'type': 'item_status_changed',
      'byEmployeeId': by,
      'byName': 'X',
      'at': at,
      'fromStatus': 'yuvilmoqda',
      'toStatus': 'qadoqlashda',
      'itemKey': itemKey,
      'itemProductName': 'Gilam',
    };

Map<String, Object?> _delivered(String by, int at) => {
      'type': 'status_changed',
      'byEmployeeId': by,
      'byName': 'X',
      'at': at,
      'fromStatus': 'yetgazishga_tayyor',
      'toStatus': 'yetgazildi',
    };

Map<String, Object?> _item(double quantity) => {
      'productName': 'Gilam',
      'hajm': '2x3 m',
      'price': 50000,
      'status': 'qadoqlashda',
      'unit': 'm2',
      'quantity': quantity,
    };

/// Har bir qator qog'ozga sig'ishi kerak. Kattalashtirilgan qatorda
/// belgi ikki barobar keng bo'ladi, ya'ni ikki barobar kam sig'adi.
void _expectFits(List<ReceiptPrintLine> lines, int width) {
  for (final line in lines) {
    final limit = width ~/ line.scale.widthScale;
    expect(line.text.length, lessThanOrEqualTo(limit),
        reason: '"${line.text}" (${line.text.length} > $limit)');
  }
}

void main() {
  final employees = [
    _employee('e1', 'Sardor', 'Aliyev', ['yetgazma']),
    _employee('e2', 'Botir', 'Valiyev', ['yuvish', 'qadoqlash']),
  ];

  final orders = [
    _order(
      412,
      status: 'yuvishda',
      phone: '998901234567',
      createdAt: _t(9),
      createdBy: 'e2',
      items: [_item(6)],
      history: [_washed('1', 'e2', _t(11))],
    ),
    _order(
      398,
      status: 'yetgazildi',
      phone: '998911112233',
      address: 'Chilonzor tumani, 5-kvartal, 12-uy, 45-xonadon',
      total: 1240000,
      debt: 120000,
      deliveredAt: _t(16),
      payments: [_pay(1120000, 'Naqd pul', _t(16), 'e1')],
      history: [_delivered('e1', _t(16))],
    ),
  ];

  final expenses = [
    Expense.fromMap('x1', {
      'title': 'Kimyo',
      'amount': 210000,
      'spentAt': _t(12),
    }),
  ];

  DailyReport report() => buildDailyReport(
        orders: orders,
        expenses: expenses,
        employees: employees,
        day: _day,
      );

  group('hisobot ma\'lumoti', () {
    test('pul va sof foyda to\'g\'ri hisoblanadi', () {
      final r = report();
      expect(r.income.cash, 1120000);
      expect(r.income.card, 0);
      expect(r.expenseTotal, 210000);
      expect(r.profit, 910000);
    });

    test('yangi va yetgazilgan buyurtmalar ajratiladi', () {
      final r = report();
      expect(r.createdOrders.map((o) => o.id), [412, 398]);
      expect(r.deliveredOrders.map((o) => o.id), [398]);
      expect(r.newDebt, 120000);
    });

    test('har bir xodim o\'z ishi bilan ko\'rinadi', () {
      final r = report();
      final byId = {for (final e in r.employees) e.id: e};

      final driver = byId['e1']!;
      expect(driver.isDriver, isTrue);
      expect(driver.delivery.deliveredCount, 1);
      expect(driver.delivery.cashTotal, 1120000);
      expect(driver.washed.isEmpty, isTrue);

      final washer = byId['e2']!;
      expect(washer.createdOrders, 1);
      expect(washer.washed.single.productName, 'Gilam');
      expect(washer.washed.single.volumes.single.quantity, 6);
      expect(washer.isDriver, isFalse);
    });

    test('ish qilmagan xodim ro\'yxatga kirmaydi', () {
      final r = buildDailyReport(
        orders: const [],
        expenses: const [],
        employees: employees,
        day: _day,
      );
      expect(r.employees, isEmpty);
    });

    test('dastavchik ro\'yxatda birinchi turadi', () {
      expect(report().employees.first.id, 'e1');
    });
  });

  group('chek qatorlari', () {
    test('58 mm qog\'ozga hamma qator sig\'adi', () {
      final lines =
          dailyReportLines(report(), const ReceiptSettings(), width: 32);
      _expectFits(lines, 32);
    });

    test('80 mm qog\'ozga ham sig\'adi', () {
      final lines =
          dailyReportLines(report(), const ReceiptSettings(), width: 48);
      _expectFits(lines, 48);
    });

    test('kerakli bo\'limlar chekda bor', () {
      final text = dailyReportLines(report(), const ReceiptSettings())
          .map((l) => l.text)
          .join('\n');
      expect(text, contains('KUNLIK HISOBOT'));
      expect(text, contains('Naqd:'));
      expect(text, contains('Sof foyda:'));
      expect(text, contains('YANGI BUYURTMA - 2 ta'));
      expect(text, contains('YETGAZILGAN - 1 ta'));
      expect(text, contains('#398'));
      expect(text, contains('+998 91 111 22 33'));
      expect(text, contains('Sardor Aliyev'));
      expect(text, contains('Botir Valiyev'));
      expect(text, contains('Yetgazdi: 1 ta'));
      expect(text, contains('Yuvdi: Gilam 1 ta - 6 m2'));
    });

    test('uzun manzil kesilmaydi, bo\'linadi', () {
      final text = dailyReportLines(report(), const ReceiptSettings())
          .map((l) => l.text)
          .join('\n');
      expect(text, contains('Chilonzor tumani'));
      expect(text, contains('45-xonadon'));
    });

    test('sof foyda kattaroq harf bilan chiqadi', () {
      final lines = dailyReportLines(report(), const ReceiptSettings());
      final profit = lines.firstWhere((l) => l.text.startsWith('Sof foyda:'));
      expect(profit.scale, ReceiptTextScale.tall);
      expect(profit.bold, isTrue);
    });

    test('bo\'sh kun ham tushunarli chiqadi', () {
      final empty = buildDailyReport(
        orders: const [],
        expenses: const [],
        employees: const [],
        day: _day,
      );
      final lines = dailyReportLines(empty, const ReceiptSettings());
      final text = lines.map((l) => l.text).join('\n');
      _expectFits(lines, 32);
      expect(text, contains('Bugun yangi buyurtma yo\'q'));
      expect(text, contains('Bugun faollik qayd etilmadi'));
    });

    test('qaytarilgan buyurtma alohida bo\'limda chiqadi', () {
      final returned = Order.fromMap('401', {
        'customerName': 'Mijoz',
        'customerPhone': '998901112233',
        'createdAt': _t(8),
        'status': 'olib_kelish',
        'totalPrice': 300000,
        'returnedAt': _t(17),
        'returnReason':
            'Gilamning chekkasida dog\' qolgan, qaytadan yuvish kerak',
        'returnCount': 1,
      });
      final r = buildDailyReport(
        orders: [returned],
        expenses: const [],
        employees: const [],
        day: _day,
      );
      expect(r.returnedOrders.single.id, 401);

      final lines = dailyReportLines(r, const ReceiptSettings());
      final text = lines.map((l) => l.text).join('\n');
      _expectFits(lines, 32);
      expect(text, contains('QAYTARILGAN - 1 ta'));
      expect(text, contains('#401'));
      expect(text, contains('chekkasida'));
      expect(text, contains('Qayta yuvish hajmga kirmaydi'));
    });

    test('ketma-ket ikkita ajratuvchi chiziq bo\'lmaydi', () {
      final lines = dailyReportLines(report(), const ReceiptSettings());
      for (var i = 1; i < lines.length; i++) {
        final both = lines[i].text.startsWith('---') &&
            lines[i - 1].text.startsWith('---');
        expect(both, isFalse);
      }
    });
  });

  test('NAMUNA - chekning haqiqiy ko\'rinishi', () {
    final lines = dailyReportLines(report(), const ReceiptSettings());
    final buffer = StringBuffer('\n|${'-' * 32}|\n');
    for (final line in lines) {
      // Kattalashtirilgan qator ">>" bilan belgilanadi.
      final mark = line.scale == ReceiptTextScale.normal ? '' : ' <<katta';
      buffer.writeln('${line.text}$mark');
    }
    buffer.write('|${'-' * 32}|');
    // ignore: avoid_print
    print(buffer.toString());
  });
}
