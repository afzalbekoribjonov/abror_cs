import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/staff_access.dart';
import 'package:gilam_yuvish/models/work_section.dart';
import 'package:gilam_yuvish/widgets/order_card.dart';

/// Kartaga sig'ishi eng qiyin bo'lgan buyurtmalar.
///
/// Uzun ism va manzil, izoh, muddati o'tgan, uchala bosqichda xizmat,
/// qisman to'langan, qaytarilgan, omborxonada - hammasi bir vaqtda.
List<Order> _worstCases() {
  final now = DateTime.now();
  final longAgo = now.subtract(const Duration(days: 40)).millisecondsSinceEpoch;

  Map<String, Object?> item(String status) => {
        'itemId': '1/x',
        'productName': 'Gilam juda uzun nomli maxsus xizmat turi',
        'hajm': '3.45×4.80 m (16.56 m²)',
        'price': 171248,
        'status': status,
        'washStartedAt': longAgo,
      };

  Map<String, Object?> base(String status) => {
        'customerName': 'Abdurahmonov Abdulazizxon Muhammadqodirovich Toshkent',
        'customerPhone': '998901234567',
        'address': 'Chilonzor tumani, 19-kvartal, 45-uy, 112-xonadon, '
            'eshik oldida qizil darvoza',
        'createdAt': longAgo,
        'deadline': longAgo,
        'status': status,
        'totalPrice': 1713480,
        'comments': {
          'c': {
            'text': 'Injiq mijoz, sifatli ish qilinsin, chekkalariga '
                'alohida e\'tibor bering, oldin shikoyat qilgan',
            'authorName': 'Admin',
            'createdAt': longAgo,
          },
          'd': {'text': 'Ikkinchi izoh', 'createdAt': longAgo},
        },
        'payments': {
          'p': {'amount': 500000, 'method': 'Naqd pul', 'at': longAgo},
        },
      };

  return [
    Order.fromMap('123456', {
      ...base('yuvishda'),
      'items': {
        '1': item('yuvilmoqda'),
        '2': item('qadoqlashda'),
        '3': item('tayyor'),
        '4': item('qayta_yuvildi'),
      },
    }),
    Order.fromMap('123457', {
      ...base('yetgazishga_tayyor'),
      'items': {'1': item('tayyor'), '2': item('tayyor')},
    }),
    Order.fromMap('123458', {
      ...base('omborxona'),
      'returnedAt': longAgo,
      'returnReason': 'Chekkasida dog\' qolgan, qaytadan yuvish so\'raldi',
      'returnCount': 2,
      'items': {'1': item('tayyor')},
    }),
    Order.fromMap('123459', {
      ...base('olib_kelish'),
      'items': {'1': item('yuvilmoqda')},
    }),
    Order.fromMap('123460', {
      ...base('bekor_qilindi'),
      'cancelReason': 'Mijoz fikridan qaytdi, boshqa joyga berib yubordi',
    }),
  ];
}

Future<void> _pumpCards(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 4000);
  tester.view.devicePixelRatio = 1;

  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(useMaterial3: true),
    home: Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final order in _worstCases())
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OrderCard(
                order: order,
                currentUserId: 'u',
                currentUserName: 'Admin',
                // Admin - barcha ikonkalar (nusxa, chek) chiqadi, ya'ni
                // sarlavha qatori eng to'la holatda.
                access: const StaffAccess.admin(),
                section: WorkSection.yetgazma,
                distanceKm: 12.4,
                accessory: const Text('41 kun kutmoqda'),
              ),
            ),
        ],
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  // Test shriftida har bir harf to'liq kvadrat - haqiqiy shriftdan
  // kengroq. Ya'ni bu yerda sig'sa, telefonda ham albatta sig'adi.
  for (final width in [320.0, 360.0, 411.0]) {
    testWidgets('kartalar ${width.toInt()} dp ekranda buzilmaydi',
        (tester) async {
      addTearDown(tester.view.reset);
      await _pumpCards(tester, width);
      expect(tester.takeException(), isNull,
          reason: 'kontent kartadan chiqib ketmasligi kerak');
      expect(find.byType(OrderCard), findsNWidgets(5));
    });
  }

  // Ko'p xodimlar telefonda shriftni kattalashtirib qo'yadi - bu eng
  // ko'p uchraydigan real xavf.
  for (final scale in [1.15, 1.3]) {
    testWidgets('katta shrift (x$scale) 360 dp ekranda buzilmaydi',
        (tester) async {
      addTearDown(tester.view.reset);
      tester.view.physicalSize = const Size(360, 5000);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(useMaterial3: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final order in _worstCases())
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: OrderCard(
                    order: order,
                    currentUserId: 'u',
                    currentUserName: 'Admin',
                    access: const StaffAccess.admin(),
                    section: WorkSection.yetgazma,
                  ),
                ),
            ],
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('qorong\'i rejimda ham buzilmaydi', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(360, 4000);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
      home: Scaffold(
        body: ListView(
          children: [
            for (final order in _worstCases())
              OrderCard(
                order: order,
                currentUserId: 'u',
                currentUserName: 'Admin',
                access: const StaffAccess.admin(),
              ),
          ],
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
