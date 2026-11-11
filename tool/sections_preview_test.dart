// Bo'lim sahifalarining ko'rinishini namuna ma'lumot bilan rasmga oladi.
//
// Ishga tushirish (loyiha ildizidan):
//   flutter test tool/sections_preview_test.dart
//
// Natija: build/preview/section_*.png

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/branch.dart';
import 'package:gilam_yuvish/models/employee.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/staff_access.dart';
import 'package:gilam_yuvish/screens/delivery/yetgazma_screen.dart';
import 'package:gilam_yuvish/screens/admin/admin_home_screen.dart';
import 'package:gilam_yuvish/screens/auth/login_screen.dart';
import 'package:gilam_yuvish/screens/dispatch/dispatch_screen.dart';
import 'package:gilam_yuvish/screens/wash/wash_screen.dart';
import 'package:gilam_yuvish/widgets/service_form_sheet.dart';
import 'package:gilam_yuvish/services/workspace.dart';
import 'package:gilam_yuvish/theme/app_theme.dart';

const _width = 412.0;
const _height = 900.0;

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

int _t(int hour) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour).millisecondsSinceEpoch;
}

Map<String, Object?> _item(String name, String status, double m2) => {
      'productName': name,
      'hajm': '${m2.toStringAsFixed(1)} m²',
      'price': m2 * 12000,
      'status': status,
      'unit': 'm2',
      'quantity': m2,
    };

Order _order(int id, String status, List<Map<String, Object?>> items,
        {int? deadline,
        double paid = 0,
        Map<String, Object?> extra = const {}}) =>
    Order.fromMap('$id', {
      'customerName': [
        'Dilshod Karimov',
        'Malika Yusupova',
        'Sardor Aliyev',
        'Nodira Rahimova',
      ][id % 4],
      'customerPhone': '99890123456${id % 10}',
      'address': 'Marg\'ilon sh., Mustaqillik ko\'chasi ${id * 3}-uy',
      'status': status,
      'deliveryType': 'olib_kelish',
      'createdAt': _t(9),
      'totalPrice': items.fold<double>(0, (s, i) => s + (i['price'] as double)),
      if (deadline != null) 'deadline': deadline,
      'items': {
        for (var i = 0; i < items.length; i++)
          '${i + 1}': {...items[i], 'itemId': '$id/${i + 1}'},
      },
      if (paid > 0)
        'payments': {
          'p': {'amount': paid, 'method': 'Naqd pul', 'at': _t(10)},
        },
      ...extra,
    });

final _orders = [
  _order(
      41,
      'yuvishda',
      [
        _item('Gilam', 'yuvilmoqda', 12.5),
        _item('Gilam', 'qadoqlashda', 8.2),
      ],
      deadline: _t(9) + 86400000 * 2),
  _order(42, 'yuvishda', [_item('Palos', 'qayta_yuvildi', 6)],
      deadline: _t(9) - 86400000),
  _order(
      43,
      'yuvishda',
      [
        _item('Gilam', 'yuvilmoqda', 18),
        _item('Yakandoz', 'yuvilmoqda', 4),
      ],
      paid: 100000),
  _order(44, 'yetgazishga_tayyor', [_item('Gilam', 'tayyor', 24)],
      deadline: _t(9)),
  _order(45, 'olib_kelish', const []),
  _order(46, 'olib_kelish', const [],
      extra: {'pickupDriverId': 'e1', 'pickupDriverName': 'Bobur Qodirov'}),
  _order(47, 'olib_kelish', const [], deadline: _t(9)),
  _order(48, 'yetgazishga_tayyor', [
    _item('Palos', 'tayyor', 9)
  ], extra: {
    'deliveryDriverId': 'e2',
    'deliveryDriverName': 'Jasur Tursunov'
  }),
  _order(49, 'yetgazishga_tayyor', [_item('Gilam', 'tayyor', 14)],
      extra: {'deliveryType': 'ozi_keldi'}),
];

final _employees = [
  for (final (id, first, last) in [
    ('e1', 'Bobur', 'Qodirov'),
    ('e2', 'Jasur', 'Tursunov'),
    ('e3', 'Akmal', 'Saidov'),
  ])
    Employee.fromMap(id, {
      'firstName': first,
      'lastName': last,
      'phone': '901234567',
      'active': true,
      'sections': {'yetgazma': true},
    }),
];

Future<void> _shoot(WidgetTester tester, Widget screen, String path,
    {bool dark = false}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark
            ? AppTheme.dark(fontFamily: 'Roboto')
            : AppTheme.light(fontFamily: 'Roboto'),
        home: screen,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  // Rasmlar (logotip) fonda dekod qilinadi - suratga olishdan oldin
  // kutiladi, aks holda ular bo'sh chiqardi.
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
}

void main() {
  testWidgets('bo\'limlar ko\'rinishi', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(_width, _height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Workspace.instance.select(const Branch(id: 'b1', name: 'Marg\'ilon'));

    final access = StaffAccess.fromKeys(
      ['yuvish', 'yetgazma'],
      permissionKeys: ['view_phone'],
    );

    await _shoot(
      tester,
      WashScreen(
        orders: _orders,
        currentUserId: 'e1',
        currentUserName: 'Bobur Qodirov',
        access: access,
      ),
      'build/preview/section_wash.png',
    );
    await _shoot(
      tester,
      YetgazmaScreen(
        orders: _orders,
        currentUserId: 'e1',
        currentUserName: 'Bobur Qodirov',
        access: access,
      ),
      'build/preview/section_yetgazma.png',
      dark: true,
    );
    await _shoot(
      tester,
      YetgazmaScreen(
        orders: _orders,
        currentUserId: 'e1',
        currentUserName: 'Bobur Qodirov',
        access: StaffAccess.fromKeys(['yetgazma']),
      ),
      'build/preview/section_yetgazma_driver.png',
    );
    await _shoot(
      tester,
      DispatchScreen(
        orders: _orders,
        currentUserId: 'n1',
        currentUserName: 'Ulug\'bek Nazarov',
        access: StaffAccess.fromKeys(['nazorat']),
        employeesStream: Stream.value(_employees),
      ),
      'build/preview/section_nazorat.png',
    );
    await _shoot(
      tester,
      Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            child: ServiceFormSheet(
              title: 'Ro\'yxatda yo\'q xizmat',
              submitLabel: 'Qo\'shish',
              canSaveToCatalog: true,
              onSubmit: (_) async => null,
            ),
          ),
        ),
      ),
      'build/preview/section_custom_service.png',
    );
    await _shoot(
      tester,
      const LoginScreen(),
      'build/preview/section_login.png',
    );
    await _shoot(
      tester,
      const AdminHomeScreen(currentUserId: 'a', currentUserName: 'direktor'),
      'build/preview/section_admin.png',
    );
  });
}
