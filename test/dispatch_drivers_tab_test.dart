import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/employee.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/staff_access.dart';
import 'package:gilam_yuvish/screens/dispatch/dispatch_screen.dart';
import 'package:gilam_yuvish/theme/app_theme.dart';

/// Nazorat bo'limining "Dastavchilar" tabi ochilganda ekran buzilmasligi
/// kerak (telefonda oqarib qotib qolardi).
List<Employee> _drivers() => [
      for (final (id, first, last) in [
        ('e1', 'Bobur', 'Qodirov'),
        ('e2', 'Rustam', 'Ergashev'),
        ('e3', 'Abdurahmonov', 'Abdulazizxon Muhammadqodirovich'),
      ])
        Employee.fromMap(id, {
          'firstName': first,
          'lastName': last,
          'phone': '90123456$id',
          'active': true,
          'sections': {'yetgazma': true},
        }),
    ];

List<Order> _orders() {
  final now = DateTime.now().millisecondsSinceEpoch;
  return [
    Order.fromMap('1', {
      'status': 'olib_kelish',
      'deliveryType': 'olib_kelish',
      'createdAt': now,
      'customerName': 'Dilshod',
      'customerPhone': '998901112233',
      'pickupDriverId': 'e1',
      'pickupDriverName': 'Bobur Qodirov',
    }),
    Order.fromMap('2', {
      'status': 'yetgazishga_tayyor',
      'deliveryType': 'olib_kelish',
      'createdAt': now,
      'customerName': 'Malika',
      'customerPhone': '998901112244',
      'deliveryDriverId': 'e2',
      'deliveryDriverName': 'Rustam Ergashev',
      'items': {
        '1': {'productName': 'Gilam', 'status': 'tayyor', 'price': 100000},
      },
    }),
  ];
}

Future<void> _openDriversTab(WidgetTester tester, StaffAccess access,
    {double width = 360, double scale = 1}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(fontFamily: 'Roboto'),
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: DispatchScreen(
      orders: _orders(),
      currentUserId: 'n1',
      currentUserName: 'Ulug\'bek Nazarov',
      access: access,
      employeesStream: Stream.value(_drivers()),
    ),
  ));
  await tester.pump();
  expect(tester.takeException(), isNull, reason: 'Nazorat ochilishi');

  // Tablar suriladigan - oxirgisi tor ekranda ko'rinmay turishi mumkin.
  await tester.ensureVisible(find.text('Dastavchilar'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Dastavchilar'));
  await tester.pumpAndSettle();
}

void main() {
  for (final (label, access) in [
    ('boshqaruvchi', const StaffAccess.admin()),
    ('nazorat xodimi', StaffAccess.fromKeys(['nazorat'])),
  ]) {
    testWidgets('dastavchilar tabi ochiladi ($label)', (tester) async {
      await _openDriversTab(tester, access);
      expect(tester.takeException(), isNull);
      expect(find.text('Bobur Qodirov'), findsOneWidget);
      expect(find.textContaining('Olib kelish 1'), findsWidgets);
    });
  }

  testWidgets('dastavchilar tabi tor ekranda ham ochiladi', (tester) async {
    await _openDriversTab(tester, const StaffAccess.admin(),
        width: 320, scale: 1.3);
    expect(tester.takeException(), isNull);
  });
}
