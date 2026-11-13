import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/employee.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/payroll.dart';
import 'package:gilam_yuvish/services/payroll_service.dart';
import 'package:gilam_yuvish/utils/date_utils.dart';
import 'package:gilam_yuvish/utils/dispatcher_stats.dart';
import 'package:gilam_yuvish/utils/staff_stats.dart';
import 'package:gilam_yuvish/utils/wash_stats.dart';
import 'package:gilam_yuvish/widgets/period_calendar.dart';

final _start = DateTime(2026, 10, 1);
final _end = endOfMonth(DateTime(2026, 10, 1));
int _t(int day, [int hour = 12]) =>
    DateTime(2026, 10, day, hour).millisecondsSinceEpoch;

Employee _emp(String id, String first, List<String> sections,
        {bool active = true}) =>
    Employee.fromMap(id, {
      'firstName': first,
      'lastName': 'Xodim',
      'active': active,
      'sections': {for (final s in sections) s: true},
    });

Map<String, Object?> _item({
  String productId = 'p1',
  double quantity = 6,
  String unit = 'm2',
  String status = 'qadoqlashda',
  double price = 60000,
  String? deliveredBy,
  int? deliveredAt,
}) =>
    {
      'productId': productId,
      'productName': 'Gilam',
      'hajm': '$quantity m²',
      'price': price,
      'status': status,
      if (quantity > 0) 'unit': unit,
      if (quantity > 0) 'quantity': quantity,
      if (deliveredBy != null) 'deliveredBy': deliveredBy,
      if (deliveredBy != null) 'deliveredByName': 'Dastavchi $deliveredBy',
      if (deliveredAt != null) 'deliveredAt': deliveredAt,
    };

Map<String, Object?> _move(
        String itemKey, String from, String to, String by, int at) =>
    {
      'type': 'item_status_changed',
      'byEmployeeId': by,
      'byName': 'Tarixdagi $by',
      'at': at,
      'fromStatus': from,
      'toStatus': to,
      'itemKey': itemKey,
      'itemProductName': 'Gilam',
    };

Map<String, Object?> _status(String from, String to, String by, int at) => {
      'type': 'status_changed',
      'byEmployeeId': by,
      'byName': 'Tarixdagi $by',
      'at': at,
      'fromStatus': from,
      'toStatus': to,
    };

Order _order(
  int id, {
  String status = 'yuvishda',
  List<Map<String, Object?>> items = const [],
  List<Map<String, Object?>> history = const [],
  List<Map<String, Object?>> payments = const [],
  String createdBy = 'd1',
  String deliveryType = 'olib_kelish',
  int? deliveredAt,
  double total = 60000,
  double debt = 0,
}) =>
    Order.fromMap('$id', {
      'customerName': 'Mijoz $id',
      'customerPhone': '998901234567',
      'status': status,
      'createdAt': _t(1, 9),
      'createdBy': createdBy,
      'createdByName': 'Dispetcher $createdBy',
      'deliveryType': deliveryType,
      'totalPrice': total,
      'debtAmount': debt,
      if (deliveredAt != null) 'deliveredAt': deliveredAt,
      'items': {
        for (var i = 0; i < items.length; i++) '${i + 1}': items[i],
      },
      if (history.isNotEmpty)
        'history': {
          for (var i = 0; i < history.length; i++) 'h$i': history[i],
        },
      if (payments.isNotEmpty)
        'payments': {
          for (var i = 0; i < payments.length; i++) 'p$i': payments[i],
        },
    });

Payroll _payroll({
  double wash = 2000,
  double pack = 500,
  double percent = 10,
}) =>
    Payroll([
      PayrollVersion(
        key: '0',
        from: 0,
        deliveryPercent: percent,
        rates: {'p1': ProductRates(wash: wash, pack: pack)},
      ),
    ]);

void main() {
  group('yuvuvchilar', () {
    test('ish "Yuvildi" ni bosgan xodimga yoziladi, o\'lchaganga emas', () {
      // e9 xizmatni qo'shgan va o'lchagan, e1 esa "Yuvildi" ni bosgan.
      final order = _order(1, items: [
        _item(),
      ], history: [
        _move('1', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(5)),
      ]);
      final stats = workerStatsFor(
        orders: [order],
        employees: [
          _emp('e1', 'Ali', ['yuvish']),
          _emp('e9', 'Olim', ['yuvish', 'yangi']),
        ],
        payroll: _payroll(),
        start: _start,
        end: _end,
        stage: WorkStage.yuvildi,
      );

      expect(stats.map((s) => s.employeeId), ['e1', 'e9']);
      final ali = stats.first;
      expect(ali.name, 'Ali Xodim', reason: 'ism xodimlar ro\'yxatidan');
      expect(ali.itemCount, 1);
      expect(ali.volume.squareMeters, 6);
      expect(ali.earnings, 12000); // 6 m² × 2 000
      expect(stats.last.isIdle, isTrue);
      expect(stats.last.earnings, 0);
    });

    test('qayta yuvish alohida turadi va ishbayga kirmaydi', () {
      final order = _order(1, items: [
        _item(),
      ], history: [
        _move('1', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(5, 10)),
        _move('1', 'qadoqlashda', 'qayta_yuvildi', 'e3', _t(5, 11)),
        _move('1', 'qayta_yuvildi', 'qadoqlashda', 'e2', _t(5, 12)),
      ]);
      final stats = workerStatsFor(
        orders: [order],
        employees: const [],
        payroll: _payroll(),
        start: _start,
        end: _end,
        stage: WorkStage.yuvildi,
      );
      final byId = {for (final s in stats) s.employeeId: s};

      expect(byId['e1']!.itemCount, 1);
      expect(byId['e1']!.earnings, 12000);
      expect(byId['e2']!.itemCount, 0);
      expect(byId['e2']!.reworkEntries, hasLength(1));
      expect(byId['e2']!.earnings, 0);
      expect(byId['e2']!.name, 'Tarixdagi e2',
          reason: 'ro\'yxatda yo\'q xodim ismi tarixdan olinadi');

      final totals = WorkerTotals(stats);
      expect(totals.reworks, 1);
      expect(totals.working, 1);
      expect(totals.earnings, 12000);
    });

    test('qadoqlovchiga "Qadoqlandi" ni bosgani yoziladi', () {
      final order = _order(1, items: [
        _item(status: 'tayyor'),
      ], history: [
        _move('1', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(5, 10)),
        _move('1', 'qadoqlashda', 'tayyor', 'e4', _t(6, 10)),
      ]);
      final stats = workerStatsFor(
        orders: [order],
        employees: [
          _emp('e4', 'Vali', ['qadoqlash'])
        ],
        payroll: _payroll(),
        start: _start,
        end: _end,
        stage: WorkStage.qadoqlandi,
      );
      expect(stats.single.employeeId, 'e4');
      expect(stats.single.earnings, 3000); // 6 m² × 500
    });

    test('davrdan tashqaridagi ish hisobga olinmaydi', () {
      final order = _order(1, items: [
        _item(),
      ], history: [
        _move('1', 'yuvilmoqda', 'qadoqlashda', 'e1',
            DateTime(2026, 9, 30, 23).millisecondsSinceEpoch),
      ]);
      final stats = workerStatsFor(
        orders: [order],
        employees: const [],
        payroll: _payroll(),
        start: _start,
        end: _end,
        stage: WorkStage.yuvildi,
      );
      expect(stats, isEmpty);
    });
  });

  group('maosh versiyalari', () {
    test('ish bajarilgan kundagi narx olinadi', () {
      final payroll = Payroll([
        PayrollVersion(
          key: '20261010',
          from: DateTime(2026, 10, 10).millisecondsSinceEpoch,
          deliveryPercent: 5,
          rates: const {'p1': ProductRates(wash: 3000)},
        ),
        const PayrollVersion(
          key: '0',
          from: 0,
          deliveryPercent: 0,
          rates: {'p1': ProductRates(wash: 1000)},
        ),
      ]);
      final item = _order(1, items: [_item()]).items.single;

      expect(payroll.current!.key, '20261010');
      expect(payroll.washPay(item, _t(5)), 6000);
      expect(payroll.washPay(item, _t(12)), 18000);
      expect(payroll.deliveryPay(item, _t(5)), 0);
      expect(payroll.deliveryPay(item, _t(12)), 3000);
    });

    test('kichik/katta o\'lchamlar alohida narxlanadi', () {
      final payroll = Payroll(const [
        PayrollVersion(
          key: '0',
          from: 0,
          deliveryPercent: 0,
          rates: {'p2': ProductRates(washSmall: 5000, washLarge: 9000)},
        ),
      ]);
      final order = _order(1, items: [
        _item(productId: 'p2', quantity: 2, unit: 'kichik'),
        _item(productId: 'p2', quantity: 1, unit: 'katta'),
      ]);
      expect(payroll.washPay(order.items[0], _t(5)), 10000);
      expect(payroll.washPay(order.items[1], _t(5)), 9000);
    });

    test('o\'lchanmagan xizmat uchun ishbay yo\'q', () {
      final item = _order(1, items: [_item(quantity: 0)]).items.single;
      expect(_payroll().washPay(item, _t(5)), 0);
    });

    test('saqlash kaliti: birinchi, bugungi va yangi kun', () {
      final now = DateTime(2026, 10, 12, 15);
      expect(PayrollService.versionKeyFor(Payroll.empty, now),
          (key: '0', from: 0));

      final savedYesterday = Payroll([
        PayrollVersion(
          key: '0',
          from: 0,
          deliveryPercent: 0,
          rates: const {},
          savedAt: DateTime(2026, 10, 11, 9).millisecondsSinceEpoch,
        ),
      ]);
      expect(PayrollService.versionKeyFor(savedYesterday, now), (
        key: '20261012',
        from: DateTime(2026, 10, 12).millisecondsSinceEpoch,
      ));

      final savedToday = Payroll([
        PayrollVersion(
          key: '0',
          from: 0,
          deliveryPercent: 0,
          rates: const {},
          savedAt: DateTime(2026, 10, 12, 9).millisecondsSinceEpoch,
        ),
      ]);
      expect(
          PayrollService.versionKeyFor(savedToday, now), (key: '0', from: 0));
    });

    test('bazadagi ma\'lumot to\'g\'ri o\'qiladi', () {
      final payroll = PayrollService.parse({
        '0': {
          'from': 0,
          'deliveryPercent': 7.5,
          'rates': {
            'p1': {'wash': 2000, 'pack': 400},
          },
        },
        'buzuq': 'x',
      });
      expect(payroll.versions, hasLength(1));
      expect(payroll.current!.deliveryPercent, 7.5);
      expect(payroll.current!.ratesFor('p1').pack, 400);
      expect(payroll.current!.ratesFor('yoq').isEmpty, isTrue);
    });
  });

  group('dastavchilar', () {
    test('qismlab topshirilgan va eski yozuvli xizmatlar', () {
      final partial = _order(
        1,
        status: 'yetgazildi',
        deliveredAt: _t(8),
        items: [
          _item(status: 'tayyor', deliveredBy: 'e5', deliveredAt: _t(6)),
          _item(status: 'tayyor', deliveredBy: 'e5', deliveredAt: _t(8)),
        ],
        history: [_status('yetgazishga_tayyor', 'yetgazildi', 'e5', _t(8))],
      );
      final legacy = _order(
        2,
        status: 'yetgazildi',
        deliveredAt: _t(9),
        items: [_item(status: 'tayyor', price: 100000)],
        history: [_status('yetgazishga_tayyor', 'yetgazildi', 'e6', _t(9))],
      );

      final handed = handedItemsInRange([partial, legacy], _start, _end);
      expect(handed, hasLength(3));
      expect(handed.where((h) => h.partial), hasLength(1));
      expect(handed.firstWhere((h) => h.order.id == 2).byEmployeeId, 'e6');

      final stats = driverStatsFor(
        orders: [partial, legacy],
        employees: [
          _emp('e5', 'Sardor', ['yetgazma'])
        ],
        payroll: _payroll(percent: 10),
        start: _start,
        end: _end,
      );
      final byId = {for (final s in stats) s.employeeId: s};
      expect(byId['e5']!.name, 'Sardor Xodim');
      expect(byId['e5']!.handed, hasLength(2));
      expect(byId['e5']!.partialHandovers, 1);
      expect(byId['e5']!.handedValue, 120000);
      expect(byId['e5']!.earnings, 12000);
      expect(byId['e5']!.delivered, hasLength(1));
      expect(byId['e6']!.name, 'Tarixdagi e6');
      expect(byId['e6']!.earnings, 10000);
    });

    test('olib kelgan xodim va faoliyatsiz dastavchi', () {
      final order = _order(1, items: [
        _item(),
      ], history: [
        _status('olib_kelish', 'yuvishda', 'e7', _t(3)),
      ]);
      final stats = driverStatsFor(
        orders: [order],
        employees: [
          _emp('e7', 'Bek', ['yetgazma']),
          _emp('e8', 'Jasur', ['yetgazma']),
          _emp('e10', 'Nofaol', ['yetgazma'], active: false),
        ],
        payroll: Payroll.empty,
        start: _start,
        end: _end,
      );
      expect(stats.map((s) => s.employeeId), ['e7', 'e8']);
      expect(stats.first.pickedUp, hasLength(1));
      expect(stats.last.isIdle, isTrue);
    });
  });

  group('dispetcherlar', () {
    test('ko\'rsatkichlar bekor qilinganlarsiz hisoblanadi', () {
      final orders = [
        _order(1,
            status: 'yetgazildi',
            items: [_item(), _item()],
            deliveredAt: _t(4),
            payments: [
              {
                'amount': 20000,
                'method': 'naqd',
                'at': _t(1, 10),
                'byEmployeeId': 'd1',
                'byName': 'X',
                'kind': 'advance',
              },
              {
                'amount': 40000,
                'method': 'naqd',
                'at': _t(4),
                'byEmployeeId': 'e5',
                'byName': 'Y',
                'kind': 'delivery',
              },
            ]),
        _order(2, items: [_item()], deliveryType: 'ozi_keldi', debt: 15000),
        _order(3, status: 'bekor_qilindi', items: [_item()]),
      ];
      final stats = dispatcherStats(
        orders: orders,
        employees: [
          _emp('d1', 'Dilnoza', ['yangi'])
        ],
        start: _start,
        end: _end,
      );
      final d = stats.single;
      expect(d.count, 3);
      expect(d.cancelledCount, 1);
      expect(d.itemCount, 3);
      expect(d.deliveredCount, 1);
      expect(d.openCount, 1);
      expect(d.prepaidTaken, 20000);
      expect(d.receivedTotal, 60000);
      expect(d.debtTotal, 15000);
      expect(d.pickupCount, 1);
      expect(d.selfCount, 1);
    });
  });

  group('davr', () {
    test('kun va oy bo\'yicha oldinga-orqaga', () {
      final day = PeriodSelection.day(DateTime(2026, 3, 1));
      expect(day.previous().start, DateTime(2026, 2, 28));
      expect(day.next().start, DateTime(2026, 3, 2));

      final month = PeriodSelection.month(DateTime(2026, 1, 15));
      expect(month.isMonth, isTrue);
      expect(month.previous().start, DateTime(2025, 12, 1));
      expect(month.next().end, endOfMonth(DateTime(2026, 2)));

      expect(PeriodSelection.today().hasNext, isFalse);
      expect(PeriodSelection.today().isToday, isTrue);
      expect(PeriodSelection.today().previous().isYesterday, isTrue);
      expect(PeriodSelection.today().title, 'Bugun');
      expect(PeriodSelection.day(DateTime(2026, 3, 1)),
          PeriodSelection.day(DateTime(2026, 3, 1, 18)));
    });
  });

  test('hajm matnlari', () {
    expect(compactNumber(38.5), '38.5');
    expect(compactNumber(38.25), '38.25');
    expect(compactNumber(148.4), '148');
    expect(compactNumber(12), '12');
  });
}
