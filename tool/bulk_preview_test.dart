// Ommaviy belgilash va dastavchi tavsiyasi oynasini rasmga oladi.
//
// Ishga tushirish (loyiha ildizidan):
//   flutter test tool/bulk_preview_test.dart
//
// Natija: build/preview/bulk_*.png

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
import 'package:gilam_yuvish/screens/dispatch/driver_picker.dart';
import 'package:gilam_yuvish/screens/wash/wash_screen.dart';
import 'package:gilam_yuvish/services/workspace.dart';
import 'package:gilam_yuvish/theme/app_theme.dart';
import 'package:gilam_yuvish/utils/driver_assignment.dart';
import 'package:gilam_yuvish/utils/driver_suggestion.dart';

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

// O'lchanmagan xizmat hali "Yuvildi" deb belgilanmaydi - avval o'lchanadi.
Map<String, Object?> _item(String name, double m2, {bool measured = true}) => {
      'productName': name,
      'hajm': measured ? '${m2.toStringAsFixed(1)} m²' : '',
      'price': measured ? m2 * 12000 : 0,
      'status': 'yuvilmoqda',
      if (measured) 'unit': 'm2',
      if (measured) 'quantity': m2,
    };

Order _order(int id, List<Map<String, Object?>> items,
        {String status = 'yuvishda', Map<String, Object?> extra = const {}}) =>
    Order.fromMap('$id', {
      'customerName': [
        'Dilshod Karimov',
        'Malika Yusupova',
        'Sardor Aliyev'
      ][id % 3],
      'customerPhone': '99890123456${id % 10}',
      'address': 'Marg\'ilon sh., Mustaqillik ko\'chasi ${id * 3}-uy',
      'status': status,
      'deliveryType': 'olib_kelish',
      'createdAt': 0,
      'items': {
        for (var i = 0; i < items.length; i++)
          '${i + 1}': {...items[i], 'itemId': '$id/${i + 1}'},
      },
      ...extra,
    });

Future<void> _capture(GlobalKey key, String path) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 2);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(data!.buffer.asUint8List());
}

Widget _app(GlobalKey key, Widget home) => RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(fontFamily: 'Roboto'),
        home: home,
      ),
    );

void main() {
  testWidgets('ommaviy belgilash va tavsiya', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Workspace.instance.select(const Branch(id: 'b1', name: 'Marg\'ilon'));

    final orders = [
      _order(51, [_item('Gilam', 12.5), _item('Gilam', 8.2)]),
      _order(52, [_item('Palos', 6), _item('Yakandoz', 4, measured: false)]),
      _order(53, [_item('Gilam', 18)]),
    ];

    final key = GlobalKey();
    await tester.pumpWidget(_app(
      key,
      WashScreen(
        orders: orders,
        currentUserId: 'e1',
        currentUserName: 'Bobur Qodirov',
        access: StaffAccess.fromKeys(['yuvish']),
      ),
    ));
    await tester.tap(find.byIcon(Icons.checklist_rounded));
    await tester.pump();
    await tester.tap(find.text('Hammasi · 2 ta'));
    await tester.pump();
    await tester.tap(find.text('Palos'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => _capture(key, 'build/preview/bulk_wash.png'));

    final employees = [
      for (final (id, first, last) in [
        ('d1', 'Bobur', 'Qodirov'),
        ('d2', 'Jasur', 'Tursunov'),
        ('d3', 'Akmal', 'Saidov'),
      ])
        Employee.fromMap(id, {
          'firstName': first,
          'lastName': last,
          'phone': '901234567',
          'active': true,
          'sections': {'yetgazma': true},
        }),
    ];
    final active = [
      _order(61, const [],
          status: 'olib_kelish',
          extra: {'pickupDriverId': 'd1', 'pickupDriverName': 'Bobur Qodirov'}),
      _order(62, const [],
          status: 'olib_kelish',
          extra: {
            'pickupDriverId': 'd3',
            'pickupDriverName': 'Akmal Saidov',
            'pickupLat': 40.471,
            'pickupLng': 71.72,
          }),
    ];
    final picker = GlobalKey();
    await tester.pumpWidget(_app(
      picker,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showDriverPicker(
                context,
                drivers: employees,
                orders: active,
                stage: DriverStage.pickup,
                count: 1,
                suggestion: suggestDriver(
                  driverIds: [for (final e in employees) e.id],
                  stage: DriverStage.pickup,
                  activeOrders: active,
                  location: (lat: 40.4705, lng: 71.7205),
                ),
              ),
              child: const Text('ochish'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ochish'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(
        () => _capture(picker, 'build/preview/bulk_driver_picker.png'));
  });
}
