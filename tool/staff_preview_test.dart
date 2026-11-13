// "Xodimlar faoliyati" sahifalarini namuna ma'lumot bilan rasmga oladi -
// dizaynni telefonsiz tekshirish uchun.
//
// Ishga tushirish (loyiha ildizidan):
//   flutter test tool/staff_preview_test.dart
//
// Natija: build/preview/staff_*.png
//
// Tor telefon (320) va kattalashtirilgan shriftda ham chiziladi - biror
// narsa sig'may qolsa test o'zi xato beradi.

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/layout/desktop_frame.dart';
import 'package:gilam_yuvish/layout/desktop_nav.dart';
import 'package:gilam_yuvish/models/cash.dart';
import 'package:gilam_yuvish/models/employee.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/payroll.dart';
import 'package:gilam_yuvish/models/product.dart';
import 'package:gilam_yuvish/models/staff_access.dart';
import 'package:gilam_yuvish/screens/admin/dispatchers_screen.dart';
import 'package:gilam_yuvish/screens/staff/drivers_screen.dart';
import 'package:gilam_yuvish/screens/staff/payroll_screen.dart';
import 'package:gilam_yuvish/screens/staff/workers_screen.dart';
import 'package:gilam_yuvish/services/staff_report_sources.dart';
import 'package:gilam_yuvish/theme/app_theme.dart';
import 'package:gilam_yuvish/utils/wash_stats.dart';

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> bytes(String name) =>
      File('$dir/$name').readAsBytes().then((b) => ByteData.view(b.buffer));

  final roboto = FontLoader('Roboto');
  for (final f in [
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
    'roboto-black.ttf',
  ]) {
    roboto.addFont(bytes(f));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')
        ..addFont(bytes('materialicons-regular.otf')))
      .load();
}

int _t(int hour, [int minute = 0]) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour, minute)
      .millisecondsSinceEpoch;
}

const _names = {
  'e1': 'Bobur Qodirov',
  'e2': 'Aziza Nazarova',
  'e3': 'Kamola Yusupova',
  'e4': 'Rustam Ergashev',
  'e5': 'Shahzod Abdurahmonov',
  'e6': 'Farrux Tursunov',
  'e7': 'Dilnoza Karimova',
};

Map<String, Object?> _item(
        String productId, String name, String status, double qty,
        {String unit = 'm2', String? by, int? at}) =>
    {
      'productId': productId,
      'productName': name,
      'hajm': unit == 'm2' ? '${qty.toStringAsFixed(1)} m²' : '$qty $unit',
      'price': qty * 12000,
      'status': status,
      'unit': unit,
      'quantity': qty,
      if (by != null) 'deliveredBy': by,
      if (by != null) 'deliveredByName': _names[by],
      if (at != null) 'deliveredAt': at,
    };

Map<String, Object?> _move(
        String key, String from, String to, String by, int at) =>
    {
      'type': 'item_status_changed',
      'byEmployeeId': by,
      'byName': _names[by],
      'at': at,
      'fromStatus': from,
      'toStatus': to,
      'itemKey': key,
    };

Map<String, Object?> _status(String from, String to, String by, int at) => {
      'type': 'status_changed',
      'byEmployeeId': by,
      'byName': _names[by],
      'at': at,
      'fromStatus': from,
      'toStatus': to,
    };

Map<String, Object?> _pay(double amount, String method, String by, int at,
        {String kind = 'delivery'}) =>
    {
      'amount': amount,
      'method': method,
      'at': at,
      'byEmployeeId': by,
      'byName': _names[by],
      'kind': kind,
    };

Order _order(
  int id,
  String status, {
  required String createdBy,
  List<Map<String, Object?>> items = const [],
  List<Map<String, Object?>> history = const [],
  List<Map<String, Object?>> payments = const [],
  String deliveryType = 'olib_kelish',
  int? deliveredAt,
  double debt = 0,
}) =>
    Order.fromMap('$id', {
      'customerName': [
        'Dilshod Karimov',
        'Malika Yusupova',
        'Sardor Aliyev',
        'Nodira Rahimova',
        'Javohir Toshev',
      ][id % 5],
      'customerPhone': '99890123456${id % 10}',
      'address': 'Marg\'ilon sh., Mustaqillik ko\'chasi ${id * 3}',
      'status': status,
      'createdAt': _t(8, id % 60),
      'createdBy': createdBy,
      'createdByName': _names[createdBy],
      'deliveryType': deliveryType,
      'totalPrice': items.fold<double>(0, (s, i) => s + (i['price'] as double)),
      'debtAmount': debt,
      if (deliveredAt != null) 'deliveredAt': deliveredAt,
      'items': {
        for (var i = 0; i < items.length; i++)
          '${i + 1}': {...items[i], 'itemId': '$id/${i + 1}'},
      },
      'history': {
        for (var i = 0; i < history.length; i++) 'h$i': history[i],
      },
      'payments': {
        for (var i = 0; i < payments.length; i++) 'p$i': payments[i],
      },
    });

List<Order> _orders() => [
      _order(41, 'yuvishda', createdBy: 'e3', items: [
        _item('p1', 'Gilam', 'qadoqlashda', 12.5),
        _item('p1', 'Gilam', 'tayyor', 8.2),
        _item('p3', 'Yakandoz', 'qadoqlashda', 2, unit: 'kichik'),
      ], history: [
        _status('olib_kelish', 'yuvishda', 'e4', _t(9)),
        _move('1', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(10)),
        _move('2', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(10, 20)),
        _move('3', 'yuvilmoqda', 'qadoqlashda', 'e5', _t(10, 40)),
        _move('2', 'qadoqlashda', 'tayyor', 'e2', _t(12)),
      ], payments: [
        _pay(50000, 'Naqd pul', 'e3', _t(8, 41), kind: 'advance'),
      ]),
      _order(42, 'yuvishda',
          createdBy: 'e7',
          items: [
            _item('p1', 'Gilam', 'qadoqlashda', 18),
            _item('p2', 'Ko\'rpa', 'qadoqlashda', 4.5, unit: 'kg'),
          ],
          history: [
            _move('1', 'yuvilmoqda', 'qadoqlashda', 'e5', _t(9, 30)),
            _move('1', 'qadoqlashda', 'qayta_yuvildi', 'e2', _t(11)),
            _move('1', 'qayta_yuvildi', 'qadoqlashda', 'e1', _t(13)),
            _move('2', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(13, 30)),
          ],
          deliveryType: 'ozi_keldi'),
      _order(43, 'yetgazildi', createdBy: 'e3', deliveredAt: _t(15), items: [
        _item('p1', 'Gilam', 'tayyor', 24, by: 'e4', at: _t(15)),
        _item('p4', 'Parda va tyul (maxsus yuvish, dazmollash bilan)', 'tayyor',
            3,
            unit: 'kg', by: 'e4', at: _t(11)),
      ], history: [
        _move('1', 'yuvilmoqda', 'qadoqlashda', 'e1', _t(8, 30)),
        _move('1', 'qadoqlashda', 'tayyor', 'e2', _t(9, 30)),
        _status('yetgazishga_tayyor', 'yetgazildi', 'e4', _t(15)),
      ], payments: [
        _pay(220000, 'Naqd pul', 'e4', _t(15)),
        _pay(104000, 'Karta', 'e4', _t(15)),
      ]),
      _order(44, 'yetgazildi',
          createdBy: 'e7',
          deliveredAt: _t(16),
          items: [
            _item('p1', 'Gilam', 'tayyor', 15, by: 'e6', at: _t(16)),
          ],
          history: [
            _status('yetgazishga_tayyor', 'yetgazildi', 'e6', _t(16)),
          ],
          payments: [
            _pay(120000, 'Naqd pul', 'e6', _t(16)),
          ],
          debt: 60000),
      _order(45, 'olib_kelish', createdBy: 'e3'),
      _order(46, 'bekor_qilindi', createdBy: 'e7'),
      _order(47, 'yuvishda', createdBy: 'e3', items: [
        _item('p1', 'Gilam', 'yuvilmoqda', 0),
      ], history: [
        _status('olib_kelish', 'yuvishda', 'e6', _t(14)),
      ]),
    ];

Employee _emp(String id, List<String> sections) {
  final parts = _names[id]!.split(' ');
  return Employee.fromMap(id, {
    'firstName': parts.first,
    'lastName': parts.last,
    'phone': '99890700${id.substring(1).padLeft(4, '0')}',
    'sections': {for (final s in sections) s: true},
  });
}

class _FakeSources extends StaffReportSources {
  const _FakeSources({this.paid = true});

  final bool paid;

  @override
  Stream<List<Order>> periodOrders(DateTime start, DateTime end) =>
      Stream.value(_orders());
  @override
  Stream<List<Order>> createdOrders(DateTime start, DateTime end) =>
      Stream.value(_orders());
  @override
  Stream<List<Employee>> employees() => Stream.value([
        _emp('e1', ['yuvish']),
        _emp('e2', ['qadoqlash']),
        _emp('e3', ['yangi']),
        _emp('e4', ['yetgazma']),
        _emp('e5', ['yuvish', 'qadoqlash']),
        _emp('e6', ['yetgazma', 'yangi']),
        _emp('e7', ['yangi']),
      ]);
  @override
  Stream<Payroll> payroll() => Stream.value(paid
      ? Payroll([
          PayrollVersion(
            key: '0',
            from: 0,
            deliveryPercent: 5,
            savedAt: _t(7),
            rates: const {
              'p1': ProductRates(wash: 2000, pack: 600),
              'p2': ProductRates(wash: 3000, pack: 1000),
              'p3': ProductRates(
                  washSmall: 5000, washLarge: 9000, packSmall: 1000),
            },
          ),
        ])
      : Payroll.empty);
  @override
  Stream<List<Product>> products() => Stream.value([
        Product.fromMap(
            'p1', {'name': 'Gilam', 'method': 'm2', 'price': 12000}),
        Product.fromMap('p2', {'name': 'Ko\'rpa', 'method': 'kg'}),
        Product.fromMap('p3', {'name': 'Yakandoz', 'method': 'kichik_katta'}),
        Product.fromMap('p4', {
          'name': 'Parda va tyul (maxsus yuvish, dazmollash bilan)',
          'method': 'kg',
        }),
      ]);
  @override
  Stream<Map<String, CashBalance>> balances() => Stream.value({
        'e4': CashBalance.fromMap('e4', {'cash': 640000, 'card': 215000}),
      });
  @override
  void retry() {}
}

Future<void> _shoot(
  WidgetTester tester,
  String name,
  Widget page, {
  double width = 412,
  double height = 2200,
  double textScale = 1,
  bool dark = false,
  bool desktop = false,
  Future<void> Function(WidgetTester tester)? then,
}) async {
  tester.view.physicalSize = Size(width, height);
  const owner = Object();
  if (desktop) {
    DesktopNav.instance.bind(
      owner,
      user: (id: 'admin', name: 'direktor'),
      branchName: "Marg'ilon",
      tabs: const [
        DesktopTab(label: 'Asosiy', icon: Icons.space_dashboard_rounded),
        DesktopTab(label: 'Yuvish', icon: Icons.local_laundry_service_rounded),
      ],
      tabIndex: 0,
      onSelectTab: (_) {},
      badges: const {},
    );
  }
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark
            ? AppTheme.dark(fontFamily: 'Roboto')
            : AppTheme.light(fontFamily: 'Roboto'),
        navigatorObservers: [DesktopNav.instance.observer],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: DesktopFrame(child: child!),
        ),
        home: page,
      ),
    ),
  );
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  if (then != null) {
    await then(tester);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
  });
  await tester.pump();

  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: width > 900 ? 1 : 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/preview/staff_$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
  await tester.pumpWidget(const SizedBox.shrink());
  DesktopNav.instance.unbind(owner);
  await tester.pump();
}

const _access = StaffAccess.admin();

Widget _washers({bool paid = true}) => WorkersScreen(
      stage: WorkStage.yuvildi,
      currentUserId: 'admin',
      currentUserName: 'direktor',
      access: _access,
      sources: _FakeSources(paid: paid),
    );

Widget _packers() => const WorkersScreen(
      stage: WorkStage.qadoqlandi,
      currentUserId: 'admin',
      currentUserName: 'direktor',
      access: _access,
      sources: _FakeSources(),
    );

Widget _drivers() => const DriversScreen(
      currentUserId: 'admin',
      currentUserName: 'direktor',
      access: _access,
      sources: _FakeSources(),
    );

Widget _dispatchers() => const DispatchersScreen(
      currentUserId: 'admin',
      currentUserName: 'direktor',
      access: _access,
      sources: _FakeSources(),
    );

Widget _payroll() => const PayrollScreen(sources: _FakeSources());

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
}

void main() {
  testWidgets('xodimlar faoliyati ko\'rinishi', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Telefon.
    await _shoot(tester, 'washers', _washers());
    await _shoot(tester, 'washers_unpaid', _washers(paid: false));
    await _shoot(tester, 'washer_detail', _washers(),
        then: (t) => _tapText(t, 'Bobur Qodirov'));
    await _shoot(tester, 'packers', _packers());
    await _shoot(tester, 'drivers', _drivers());
    await _shoot(tester, 'driver_detail', _drivers(),
        then: (t) => _tapText(t, 'Rustam Ergashev'));
    await _shoot(tester, 'dispatchers', _dispatchers());
    await _shoot(tester, 'dispatcher_detail', _dispatchers(),
        height: 2600, then: (t) => _tapText(t, 'Kamola Yusupova'));
    await _shoot(tester, 'payroll', _payroll());
    await _shoot(tester, 'picker', _washers(),
        height: 900, then: (t) => _tapText(t, 'Bugun'));
    await _shoot(tester, 'picker_month', _washers(), height: 900,
        then: (t) async {
      await _tapText(t, 'Bugun');
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 60));
      }
      await _tapText(t, "Oy bo'yicha");
    });
    await _shoot(tester, 'drivers_dark', _drivers(), dark: true);

    // Tor telefon va katta shrift.
    for (final (name, page) in [
      ('washers', _washers()),
      ('drivers', _drivers()),
      ('dispatchers', _dispatchers()),
      ('payroll', _payroll()),
    ]) {
      await _shoot(tester, '${name}_narrow', page,
          width: 320, height: 2800, textScale: 1.3);
    }
    await _shoot(tester, 'driver_detail_narrow', _drivers(),
        width: 320,
        height: 3000,
        textScale: 1.3,
        then: (t) => _tapText(t, 'Rustam Ergashev'));
    await _shoot(tester, 'picker_narrow', _washers(),
        width: 320,
        height: 900,
        textScale: 1.3,
        then: (t) => _tapText(t, 'Bugun'));

    // Kompyuter: yon panel + keng ustunlar.
    await _shoot(tester, 'washers_desktop', _washers(),
        width: 1440, height: 1100, desktop: true);
    await _shoot(tester, 'drivers_desktop', _drivers(),
        width: 1440, height: 1100, desktop: true);
    await _shoot(tester, 'payroll_desktop', _payroll(),
        width: 1440, height: 1300, desktop: true);
    await _shoot(tester, 'picker_desktop', _drivers(),
        width: 1440,
        height: 1000,
        desktop: true,
        then: (t) => _tapText(t, 'Bugun'));
  });
}
