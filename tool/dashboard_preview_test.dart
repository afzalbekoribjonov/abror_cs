// Bosh sahifaning ko'rinishini namuna ma'lumot bilan rasmga oladi -
// dizaynni telefonsiz tekshirish uchun.
//
// Ishga tushirish (loyiha ildizidan):
//   flutter test tool/dashboard_preview_test.dart
//
// Natija: build/preview/dashboard_light.png va dashboard_dark.png

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/layout/desktop_frame.dart';
import 'package:gilam_yuvish/layout/desktop_nav.dart';
import 'package:gilam_yuvish/models/branch.dart';
import 'package:gilam_yuvish/models/cash.dart';
import 'package:gilam_yuvish/models/employee.dart';
import 'package:gilam_yuvish/models/expense.dart';
import 'package:gilam_yuvish/models/finance.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/screens/dashboard/dashboard_screen.dart';
import 'package:gilam_yuvish/screens/dashboard/dashboard_sources.dart';
import 'package:gilam_yuvish/theme/app_theme.dart';

const _width = 412.0;
const _height = 4600.0;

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

Map<String, Object?> _item(String name, String status, double m2,
        {String unit = 'm2', int? deliveredAt}) =>
    {
      'itemId': '',
      'productName': name,
      'hajm': unit == 'm2' ? '${m2.toStringAsFixed(1)} m²' : '$m2 $unit',
      'price': m2 * 12000,
      'status': status,
      'unit': unit,
      'quantity': m2,
      if (deliveredAt != null) 'deliveredAt': deliveredAt,
    };

Map<String, Object?> _move(
        String key, String to, String by, String name, int at) =>
    {
      'type': 'item_status_changed',
      'byEmployeeId': by,
      'byName': name,
      'at': at,
      'toStatus': to,
      'itemKey': key,
    };

Order _order(int id, String status,
    {List<Map<String, Object?>> items = const [],
    List<Map<String, Object?>> history = const [],
    List<Map<String, Object?>> payments = const [],
    int? deadline,
    int? deliveredAt}) {
  return Order.fromMap('$id', {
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
    'createdAt': _t(8, id),
    'createdBy': 'e3',
    'createdByName': 'Kamola',
    'totalPrice': items.fold<double>(0, (s, i) => s + (i['price'] as double)),
    if (deadline != null) 'deadline': deadline,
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
}

class _FakeSources implements DashboardSources {
  _FakeSources(this.orders);

  final List<Order> orders;

  @override
  Stream<List<Order>> dayOrders(DateTime start, DateTime end) =>
      Stream.value(orders);
  @override
  Stream<List<Order>> workday() => Stream.value(orders);
  @override
  Stream<List<Expense>> expenses(DateTime start, DateTime end) => Stream.value([
        Expense.fromMap('x1', {
          'title': 'Kimyo',
          'amount': 180000,
          'spentAt': _t(10),
        }),
      ]);
  @override
  Stream<List<Employee>> employees() => Stream.value([
        Employee.fromMap('e1', {'firstName': 'Bobur', 'lastName': 'Qodirov'}),
        Employee.fromMap('e2', {'firstName': 'Aziza', 'lastName': 'Nazarova'}),
        Employee.fromMap('e4', {'firstName': 'Rustam', 'lastName': 'Ergashev'}),
      ]);
  @override
  Stream<Map<String, CashBalance>> balances() => Stream.value({
        'e4': CashBalance.fromMap('e4', {'cash': 640000, 'card': 215000}),
      });
  @override
  Stream<List<Handover>> pending() => Stream.value([
        Handover.fromMap('h1', {
          'employeeId': 'e4',
          'employeeName': 'Rustam Ergashev',
          'cash': 400000,
          'card': 0,
          'status': 'pending',
          'createdAt': _t(14, 20),
        }),
      ]);
  @override
  Stream<List<Order>> warehouse() => Stream.value([_order(90, 'omborxona')]);
  @override
  Stream<List<Order>> branchOrders(
          String branchId, DateTime start, DateTime end) =>
      Stream.value(_sampleOrders().take(4).toList());

  @override
  Stream<List<Order>> debts() => Stream.value([
        Order.fromMap('91', {'status': 'yetgazildi', 'debtAmount': 120000}),
        Order.fromMap('92', {'status': 'yetgazildi', 'debtAmount': 75000}),
      ]);

  @override
  Stream<KassaBalance> kassa() => Stream.value(
      KassaBalance.fromMap({'cash': 4250000, 'card': 1830000}));

  @override
  Stream<List<AdvanceRequest>> advanceRequests() => Stream.value([
        AdvanceRequest.fromMap('r1', {
          'employeeId': 'e2',
          'employeeName': 'Aziza Nazarova',
          'amount': 300000,
          'note': 'Oilaviy xarajat',
          'status': 'pending',
          'createdAt': _t(11, 5),
        }),
      ]);

  @override
  Stream<List<Expense>> pendingExpenses() => Stream.value([
        Expense.fromMap('x2', {
          'title': "Yoqilg'i",
          'amount': 150000,
          'spentAt': _t(12),
          'createdBy': 'e4',
          'createdByName': 'Rustam Ergashev',
          'status': 'pending',
          'source': 'hand',
        }),
      ]);
}

/// O'tgan kunlarda yuvilgan va to'langan buyurtmalar - haftalik grafik uchun.
List<Order> _history() {
  final result = <Order>[];
  const m2 = [22.0, 31.5, 18.0, 40.2, 27.0, 35.5];
  for (var d = 1; d <= 6; d++) {
    final at = _t(11) - d * 86400000;
    result.add(_order(100 + d, 'yetgazildi', deliveredAt: at, items: [
      _item('Gilam', 'tayyor', m2[d - 1], deliveredAt: at),
    ], history: [
      _move('1', 'qadoqlashda', 'e1', 'Bobur Qodirov', at - 3600000),
    ], payments: [
      {
        'amount': m2[d - 1] * 12000,
        'method': d.isEven ? 'Karta' : 'Naqd pul',
        'at': at,
        'byEmployeeId': 'e4',
        'byName': 'Rustam Ergashev',
        'kind': 'delivery',
      },
    ]));
  }
  return result;
}

List<Order> _sampleOrders() => [
      ..._history(),
      _order(41, 'olib_kelish'),
      _order(42, 'olib_kelish'),
      _order(43, 'yuvishda',
          items: [
            _item('Gilam', 'yuvilmoqda', 12.5),
            _item('Gilam', 'qadoqlashda', 8.2),
            _item('Yakandoz', 'tayyor', 2, unit: 'dona'),
          ],
          history: [
            _move('2', 'qadoqlashda', 'e1', 'Bobur Qodirov', _t(10)),
            _move('3', 'qadoqlashda', 'e1', 'Bobur Qodirov', _t(11)),
            _move('3', 'tayyor', 'e2', 'Aziza Nazarova', _t(12)),
          ],
          deadline: _t(9) - 2 * 86400000),
      _order(44, 'yuvishda', items: [
        _item('Gilam', 'yuvilmoqda', 18),
        _item('Palos', 'qayta_yuvildi', 6),
      ], history: [
        _move('2', 'qadoqlashda', 'e1', 'Bobur Qodirov', _t(9)),
        _move('2', 'qayta_yuvildi', 'e2', 'Aziza Nazarova', _t(13)),
      ]),
      _order(45, 'yetgazishga_tayyor', items: [
        _item('Gilam', 'tayyor', 24),
        _item('Ko\'rpa', 'tayyor', 3, unit: 'kg'),
      ], history: [
        _move('1', 'qadoqlashda', 'e1', 'Bobur Qodirov', _t(9, 30)),
        _move('2', 'qadoqlashda', 'e1', 'Bobur Qodirov', _t(9, 40)),
        _move('1', 'tayyor', 'e2', 'Aziza Nazarova', _t(12, 30)),
        _move('2', 'tayyor', 'e2', 'Aziza Nazarova', _t(12, 40)),
      ]),
      _order(46, 'yetgazildi', deliveredAt: _t(14), items: [
        _item('Gilam', 'tayyor', 15, deliveredAt: _t(14)),
      ], payments: [
        {
          'amount': 180000,
          'method': 'Naqd pul',
          'at': _t(14),
          'byEmployeeId': 'e4',
          'byName': 'Rustam Ergashev',
          'kind': 'delivery',
          'toCashbox': true,
        },
      ], history: [
        {
          'type': 'status_changed',
          'byEmployeeId': 'e4',
          'byName': 'Rustam Ergashev',
          'at': _t(14),
          'toStatus': 'yetgazildi',
        },
      ]),
      // Bugun mijoz o'zi keltirgan.
      _order(47, 'yuvishda', items: [
        _item('Gilam', 'yuvilmoqda', 9.5),
        _item('Gilam', 'yuvilmoqda', 6),
      ], history: [
        {
          'type': 'order_created',
          'byEmployeeId': 'e3',
          'byName': 'Kamola',
          'at': _t(8, 47),
          'toStatus': 'yuvishda',
        },
      ]),
      // Bugun olib kelingan, xizmat nomi juda uzun.
      _order(48, 'yuvishda', items: [
        _item(
            'Parda va tyul (maxsus yuvish, dazmollash bilan)', 'yuvilmoqda', 4,
            unit: 'kg'),
      ], history: [
        {
          'type': 'order_created',
          'byEmployeeId': 'e3',
          'byName': 'Kamola',
          'at': _t(8, 48),
          'toStatus': 'olib_kelish',
        },
        {
          'type': 'status_changed',
          'byEmployeeId': 'e4',
          'byName': 'Rustam Ergashev',
          'at': _t(13),
          'fromStatus': 'olib_kelish',
          'toStatus': 'yuvishda',
        },
      ]),
    ];

Future<void> _shoot(
  WidgetTester tester,
  ThemeData theme,
  String path, {
  double width = _width,
  double height = _height,
  double textScale = 1,
  bool desktop = false,
}) async {
  tester.view.physicalSize = Size(width, height);
  const owner = Object();
  if (desktop) {
    // Haqiqiy ilovada buni HomeShell qiladi.
    DesktopNav.instance.bind(
      owner,
      user: (id: 'admin', name: 'direktor'),
      branchName: "Marg'ilon",
      tabs: const [
        DesktopTab(label: 'Asosiy', icon: Icons.space_dashboard_rounded),
        DesktopTab(label: 'Yangi', icon: Icons.note_add_rounded),
        DesktopTab(
            label: 'Yuvish',
            icon: Icons.local_laundry_service_rounded,
            badge: 4),
        DesktopTab(
            label: 'Qadoqlash', icon: Icons.inventory_2_rounded, badge: 1),
        DesktopTab(
            label: 'Yetgazma', icon: Icons.local_shipping_rounded, badge: 2),
      ],
      tabIndex: 0,
      onSelectTab: (_) {},
      badges: const {'nazorat': 2},
    );
  }
  final key = GlobalKey();
  final orders = _sampleOrders();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        navigatorObservers: [DesktopNav.instance.observer],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: DesktopFrame(child: child!),
        ),
        home: DashboardScreen(
          orders: orders,
          branch: const Branch(id: 'b1', name: 'Marg\'ilon'),
          branches: const [
            Branch(id: 'b1', name: 'Marg\'ilon'),
            Branch(id: 'b2', name: 'Farg\'ona'),
            Branch(id: 'b3', name: 'Quvasoy', paused: true),
          ],
          onSelectBranch: (_) {},
          currentUserId: 'admin',
          currentUserName: 'direktor',
          sources: _FakeSources(orders),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  // Yon paneldagi logotip dekod qilinishini kutamiz.
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
  });
  await tester.pump();

  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
  DesktopNav.instance.unbind(owner);
  await tester.pump();
}

void main() {
  testWidgets('bosh sahifa ko\'rinishi', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(_width, _height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _shoot(
      tester,
      AppTheme.light(fontFamily: 'Roboto'),
      'build/preview/dashboard_light.png',
    );
    await _shoot(
      tester,
      AppTheme.dark(fontFamily: 'Roboto'),
      'build/preview/dashboard_dark.png',
    );
    // Tor telefon va kattalashtirilgan shrift - hech narsa sig'may
    // qolmasligi kerak (sig'masa test o'zi xato beradi).
    await _shoot(
      tester,
      AppTheme.light(fontFamily: 'Roboto'),
      'build/preview/dashboard_narrow.png',
      width: 320,
      textScale: 1.3,
    );
    // Boshqaruvchining kompyuterdagi ko'rinishi: yon panel + ikki ustun.
    await _shoot(
      tester,
      AppTheme.light(fontFamily: 'Roboto'),
      'build/preview/dashboard_desktop.png',
      width: 1440,
      height: 2300,
      desktop: true,
    );
    await _shoot(
      tester,
      AppTheme.dark(fontFamily: 'Roboto'),
      'build/preview/dashboard_desktop_dark.png',
      width: 1100,
      height: 2300,
      desktop: true,
    );
  });
}
